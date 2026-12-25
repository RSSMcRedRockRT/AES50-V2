# 双板音频系统架构与时序

在当前实板上，电脑把一首歌写进 VCU108 的 DDR4，VCU108 按每秒 48,000 对左右声道采样的速度发送。UltraZed-EV 收到一帧就能取得连续六个时刻的声音，再按本地时钟把它们逐对送入 PCM5102A。电脑完成加载后即可退出 Vivado，歌曲继续循环。断电会清空 DDR4。

要直接上板可从[操作手册](howtouse.md)开始。查排针用[逐线接线表](board-pinout.md)，查封装脚、电平和时钟约束用[XDC 对照表](xdc-pinout.md)。本文沿数据路径介绍实现，数值以两端本地 49.152 MHz 时钟和 48 kHz 双声道配置为准。

## 1. 实板运行的是哪两套逻辑

| 位置 | 实际入口 | 对阅读源码的影响 |
| --- | --- | --- |
| VCU108 主端 | V2 第一阶段，`tx … build 12.288 --ddr` | 从 SYSCLK2 合成 MCK，定义 `AES50_DDR_SONG` 启用 DDR4、JTAG AXI 和 `ddr_song_player` |
| UltraZed-EV 从端 | `build/timing-opt/rx_guard_rebuild/rx.bit` 和 `rx.ltx` | `demo.sh` 默认使用优化版接收镜像，按 FIFO 顺序播出。稳定归档仍可用 `AES50_DEMO_PROFILE=stable` 回退 |
| 通用接收工程 | `create_board_project.tcl` 的 `rx` 分支 | 使用 `rtl/` 下的顶层和 `aes50_playback`，适合研究严格时隙与参考向量 |
| 片段演示 | `tx` 构建时提供歌曲目录 | 用 `pcm_song_player` 从片上 ROM 读取 `song.hex`，歌曲内容参与构建 |

冻结接收源码和通用 RTL 有同名模块。追踪耳机里的声音时，从冻结的 `endpoint.sv` 查 `played` 和 `pcm_out`。追踪 VCU108 的歌曲位置时，从 `rtl/` 下的 `aes50_endpoint.sv` 查 `pcm_tx_tick`。把两套同名定义同时加入工程会造成冲突。[构建入口](../vivado/create_board_project.tcl) · [冻结接收端说明](../bench/v2-stage1-stable-20261221/README.md)

```mermaid
flowchart TD
  PC[电脑解码歌曲] -->|USB JTAG 分块写入和回读| AXI[JTAG AXI 与 SmartConnect]
  AXI --> RAM[VCU108 DDR4]
  AXI -->|长度与状态| REG[AXI GPIO]
  RAM -->|左右各读一个字| PLAY[预取队列与循环播放器]
  REG <--> PLAY
  PLAY -->|48 位采样对| PACK[每六对采样组块]
  PACK -->|跨时钟 FIFO| FRAME[帧编码与 RMII 发送]
  FRAME --> BRIDGE[RMII 与 GMII 桥]
  BRIDGE --> PCS[SGMII PCS/PMA]
  PCS --> PHY[板载 M88E1111]
  PHY -->|Cat5e| LAN[外置 LAN8720]
  LAN -->|RMII| CHECK[UltraZed 收帧与校验]
  CHECK -->|有效块| FIFO[跨时钟 FIFO 与顺序播放]
  FIFO -->|I²S| DAC[PCM5102A 模拟输出]
  REF[VCU108 SYSCLK2] -->|300 MHz| PLL[两级 MMCM]
  PLL -->|49.152 MHz| TXCLK[主端音频时钟]
  RXREF[UltraZed 板内 300 MHz] -->|两级 MMCM| RXCLK[从端音频时钟]
  TXCLK --> PACK
  RXCLK --> FIFO
  TXCLK -->|正向同步| RXCLK
  RXCLK -->|同步回送| TXCLK
```

两个端点都有收发逻辑，网线可以双向传帧。正向同步和回送各走一根独立导线，另用一根线共地。歌曲从内存取得。UltraZed 的 PL 直接连接外置 PHY，播放路径无需运行 PS 端应用、配置 IP 地址或由电脑实时送包。

## 2. 先分清采样、块和线帧

| 单位 | 表示的内容 | 数据量或周期 |
| --- | --- | --- |
| 声道样本 | 某时刻左或右的一个有符号数 | 文件 32 位，硬件取高 24 位 |
| 采样对 | 同一时刻的左、右样本，加载器输出的 `frames` 以此计数 | DDR 8 字节，内部 48 位，每 20.833 µs 一对 |
| 音频块 | 连续 6 对采样，按时间从早到晚排列 | 288 位有效立体声数据，125 µs 一块 |
| 端点块 | 音频块附带 ASSM 标记 | 289 位，接收 FIFO 另加 10 位时隙编号，共 299 位 |
| 网络线帧 | 包含候选协议头、所有声道位置、辅助与校验数据 | 含前导和 FCS 共 1,442 字节，每秒 8,000 帧 |

例如一对样本在内存中为 `00 56 34 12 00 FF FF FF`。按小端读取，左字是 `0x12345600`，右字是 `0xFFFFFF00`。取各自 `[31:8]` 后，端点看到 `0x123456_FFFFFF`，右声道代表 −1。接收侧按有符号数分别右移四位，送给 DAC 的左声道为 `0x012345`，右声道仍为 −1。这个例子可用于定位高低字节、声道交换和符号扩展错误。

## 3. 从文件到 DDR4，再到第一对样本

### 装载与控制

[加载脚本](../vivado/load_song.tcl) 接收无文件头的 `s32le`。FFmpeg 已完成解码、重采样和声道转换。每秒占用 `48000 × 2 × 4 = 384000` 字节，1 GiB 映射能放 134,217,728 对，约 46 分 36 秒。

1. 主机检查文件长度为 8 的正整数倍且不超过映射范围，选择 VCU108 的 JTAG 目标，下载同一构建生成的 `.bit` 与 `.ltx`。
2. 脚本复位 JTAG AXI 主机，向长度寄存器写零。每隔约 100 ms 查看一次校准位，最多等待 100 轮。此时播放器停止消费。
3. 每次写入最多 1,024 字节，即 128 对采样。立即从同一地址读回并逐字比较，尾块按实际字节数处理。日志的 `Verified` 只显示部分进度点。若校验失败，报错地址指向该块起点。
4. 全部通过后，主机提交 `文件字节数 / 8`。约 0.5 秒后读一次位置，约 1 秒后再读一次。脚本检查第二次状态高位，对超过两秒的歌曲还检查位置变化。此时接收端和模拟输出仍需另外验收。

[存储子系统](../vivado/song_memory.tcl) 把 JTAG AXI 和播放器连接到 SmartConnect。主机可以写 DDR、写长度、读状态。播放器通过 32 位只读 AXI4-Lite 端口取得样本。DDR4 IP 配置 64 位存储数据总线和 512 位 AXI 数据宽度，SmartConnect 负责不同端口的数据宽度及跨时钟传输。DDR UI 时钟服务主机侧，音频时钟服务播放器和 AXI GPIO，两个域各自有复位控制。

| 字节地址 | 字段 | 如何解释 |
| --- | --- | --- |
| `0x00000000…0x3FFFFFFF` | PCM 数据 | 第 n 对左字位于 `8n`，右字位于 `8n+4`，n 从零起算 |
| `0x80000000` | `length` | 32 位采样对总数。写 0 停止，稳定非零值用于启动 |
| `0x80000008` | `position` | 位 31 校准、30 AXI 错误、29 欠载、28 运行、27 保留为零、26 至 0 为 `index` |

### 为什么有两个位置指针

[ddr_song_player](../rtl/ddr_song_player.sv) 先让校准标志经过两级同步，再检查长度连续稳定且有效。地址通道用 `pcm_arvalid && pcm_arready` 提交请求，数据通道用 `pcm_rvalid && pcm_rready` 接收返回值。前一个请求完成后再推进到下一次读。左字先暂存，右字到达才把完整的一对写入队尾。这样端点不会拿到一半旧样本、一半新样本。

| 信号 | 推进条件 | 曲末或异常时的行为 |
| --- | --- | --- |
| `fetch` | 收齐一对左右字 | 从 `N−1` 回到 0，可以提前预取下一轮开头 |
| `head`、`tail` | 分别随成功消费、完整入队递增 | 低六位寻址，七位指针差 `level` 区分空与满 |
| `index` | 运行中发生 `sample_tick` 且队列非空 | 按 N 回绕。读回值表示发送端消费进度，接收和 DAC 还会产生延迟 |
| `running` | 预填达到 32 对 | 遇到空队列消费请求时清零，重新积累到阈值再运行 |

队列容量 64 对，相当于约 1.333 ms 的音频，启动水位 32 对相当于约 0.667 ms。它们衡量可覆盖的断供时间，实际填满要多久取决于 AXI 服务速度。播放器未就绪或读空时输出零。欠载后即使恢复，`underrun` 仍可保留到退出活动状态。AXI 返回错误会置 `fault` 并停播，清零长度再加载可重新初始化。

## 4. 时钟与同步如何配合

| 时钟或事件 | 来源与周期 | 消费者 |
| --- | --- | --- |
| MCK | VCU108 J52-8 输出 12.288 MHz，约 81.38 ns | J52-8 和 JB9 均留空 |
| `audio_clk` | 两板各自产生 49.152 MHz，约 20.345 ns | 同步、采样、组块、播放。从端 MMCM 倍频 80 再除 20 |
| BCK | 音频时钟除 16，3.072 MHz | I²S 位时钟，每对采样 64 个周期 |
| `sample_ce`、LRCK | 每 1,024 个音频周期一个采样时刻，48 kHz | 前者为内部使能，后者为 DAC 声道选择波形 |
| 主端网络时钟 | 板载 625 MHz 差分输入，产生 625、312.5、125 MHz 相关时钟 | SGMII 串行收发、延迟校准与 GMII 接口 |
| `rmii_clk` | 主端从 125 MHz 经 MMCM ×8 ÷20，从端由 LAN8720 JB1 提供。均为 50 MHz，每拍 20 ns | 两端各自的 RMII 数据路径，每拍两位 |
| DDR 参考时钟 | VCU108 板内 300 MHz，约 3.333 ns | DDR4 IP 产生独立 UI 时钟 |
| `user_sys_clk_p/n` | UltraZed 板内 300 MHz | 接收端音频和调试时钟源 |

两板本地振荡器有频差。从端进入 armed 状态后，在同步上升沿检查 `phase[3:0]`。值为 1 时递增两拍，值为 5 时保持一拍，其余正常递增，微调 BCLK 高电平长度。主端从 J52-2 向 JA7 发同步脉冲，从端用 JA4 回送到 J52-4。主端也检查回送，所以即便能读写 DDR，只要同步链没有建立，采样位置仍可能停住。两板的 BCK 和 LRCK 分别驱动本地外设，板间以三根杜邦线传递同步、回送并共地。

接收端[同步检测器](../bench/v2-stage1-stable-20261221/sync.sv)将超时阈值设为 128 拍（约 2.60 µs）。启动时回送经过同步器的输入电平。`armed && locked` 成立后，根据跟踪的本地相位再生回送信号，短时输入缺口期间继续播放。持续超时则解除锁定，重新等待同步。

### 发送端时钟树

DDR4 使用 SYSCLK1。音频端独立使用 SYSCLK2（G22/G21），因此 PHY 尚未建立链路时也能提供调试用 MCK。`ref_mmcm` 将 300 MHz × 16 ÷ 5 ÷ 5 变为 192 MHz。第一级锁定后释放 `audio_mmcm`，其 VCO 为 192 MHz × 32 ÷ 5 = 1228.8 MHz。输出 0 除 25 供本地播放器，输出 1 除 100，经 BUFG、ODDRE1 和 U41 到达 J52-8。24.576 MHz 选项将输出 1 改为除 50。

UltraZed 使用 AC8/AC7 上的 300 MHz 参考，经两级 MMCME4 产生 192 MHz 和 49.152 MHz。JB9 仅进入 ILA 观测路径。JB1 提供 LAN8720 的 50 MHz RMII 时钟。下列仿真覆盖原共享 MCK 方案，当前本地时钟镜像以实板采集和试听验证。

```bash
vivado -mode batch -source vivado/create_board_project.tcl -tclargs tx xcvu095-ffva2104-2-e
vivado -mode batch -source sim/simulate_board_clocks.tcl -tclargs 12.288
```

### 从链路就绪到首个有效节拍

[主端顶层](../rtl/vcu108_sgmii_aes50_top.sv) 要求 `sgmii_status[0]` 和 `[7]` 有效、`[11:10]` 为 `01` 且 `[12]` 有效，才认定 100 Mb/s 全双工链路。四个 LED 分别显示时钟锁定和状态向量的位 0、1、7。速率与双工条件需另查。冻结接收端由 [stable.sv](../bench/bench-audio-20261219-v1/stable.sv) 经 MDC/MDIO 识别并配置 LAN8720，随后轮询状态。

[主端核心](../rtl/aes50_bench_core.sv) 先在 RMII 域完成复位释放和 16 位上电计数。50 MHz 下计满约需 1.31 ms。音频或 RMII 时钟失锁会触发复位请求，PHY 状态通过后，音频域经三级移位释放复位。这个时间仅对应本地计数，实际开机还要等待 PHY 协商和同步锁定。

[同步模块](../rtl/aes50_sync.sv) 用 10 位相位计数产生每 1,024 拍一次的采样使能，并在同步脉冲中编码周期性标记 ASSM。正常脉冲每 16 拍中高电平占 8 拍。标记时，前两个脉冲的高电平依次占 6 拍和 10 拍，接收逻辑据此识别边界。每 2,048 个采样时刻出现一次标记，约 42.667 ms。主端核心设置 `LOCK_TICKS=491520`，按 49.152 MHz 折合约 10 ms 的资格时间。从端检测标记后修正相位，启动计数对应 `2048−6`，主端则在距离下个标记六对采样时产生 `prepare`。

端点用 `locked`、`armed` 和主从各自的启动条件建立 `started`。真正驱动播放器的是 `run_sample = sample_ce && (started || start_now)`。它通过 `pcm_tx_tick` 和 `ddr_tick` 返回播放器。失锁使端点重新同步并清空旧块。DDR 的预取和当前歌曲位置另受内存复位、长度及校准控制，单纯暂停消费可以保留歌曲位置。

```mermaid
sequenceDiagram
    participant H as 主机
    participant P as DDR播放器
    participant T as 发送端点
    participant R as 接收端点
    participant D as DAC
    H->>P: 长度清零，写入并回读，再提交 N
    P->>P: 预取至少 32 对
    T->>R: 正向同步与周期标记
    R->>T: 同步回送
    loop 每 6 个有效采样节拍
        T->>P: 逐拍请求一对
        P->>T: 依次提供 L 和 R 组成的 48 位字
        T->>R: 发送完整线帧
        R->>R: 校验通过后入队
        R->>D: 每个采样时刻输出一对，共六对
    end
```

图中按数据依赖展开一块。硬件中链路协商、同步和 DDR 加载可以并行推进，稳定播放后，上一块输出、当前块传输、下一块收集也会重叠。

## 5. 一块音频如何通过网线

### 从采样节拍到字节握手

[端点](../rtl/aes50_endpoint.sv) 的 `PCM_TEST_PORT` 选择并行 PCM 输入，DDR 和 ROM 都会走这条路径。选择 ADC 路径时由 `aes50_i2s_rx` 还原采样。`aes50_collect` 只在 `run_sample` 上收集数据。第六对到达后，`collect_valid` 交给 `tx_fifo`。遇到写端未就绪，`tx_overflow` 指示该块无法入队。外部的音频时钟仍在运行。

在 50 MHz 域，`aes50_frame_tx` 用 `block_valid` 和 `block_ready` 取得整块，随后只在 `body_valid && body_ready` 时推进一个字节，`body_last` 标出末字节。`rmii_tx` 添加前导、帧起始分隔符和 FCS，按每拍两位、低位先行的顺序送出。以 `0xD5` 为例，四个连续的二位值是 `01、01、01、11`。接收端按相同顺序拼回字节。

| 线帧部分 | 字节 | 内容 |
| --- | ---: | --- |
| 前导与 SFD | 8 | 帮助接收侧识别帧起点 |
| 候选帧头 | 22 | 地址、协议字段以及普通帧或 ASSM 标记 |
| 载荷 | 1,408 | 11 行 × 32 列 × 4 字节，音频、AUX 与行校验共用 |
| FCS | 4 | 检查收到的帧体是否完整 |

线帧有 24 个双声道逻辑位置。每个音频位置容纳同一对声道连续六个时刻的值。左右声道按位交织并与元数据、填充位一起编码，再分布到各行。当前演示只需要一对声道，网络仍传完整长度。行校验诊断与帧尾 FCS 分开处理。字段、位序、短帧兼容范围和纠错限制见[候选线帧规格](SPEC/wire-profile.md)。

### 125 微秒内能否发完

在 100 Mb/s 下，每帧占 `1442 × 4 = 5768` 个 RMII 周期，即 115.36 µs。最小帧间隔再占 48 拍，即 0.96 µs。按相邻两块相差 125 µs 计算，每块还剩 `125 − 115.36 − 0.96 = 8.68 µs`。这是单方向的链路时间预算。它解释了速率协商为何重要，也说明即使只播放两声道，线上的负载仍接近 100 Mb/s。

[桥接模块](../rtl/rmii_gmii_bridge.sv) 在发送侧把四拍 RMII 数据合成一个字节，跨到 GMII 时钟域，接收侧把字节与有效、错误信息一起缓存，再拆成四拍。125 MHz 域用 `sgmii_clk_en` 控制有效传输节奏。板载 PCS/PMA 处理 SGMII，M88E1111 经网线发送到 LAN8720。后者在 JB1 的 50 MHz 参考时钟下送出 RX0、RX1 和 CRS。管理用的 MDC/MDIO 另走 JA8、JA9，音频数据通过 RMII 传输。

## 6. 跨时钟域与接收播放

### 数据由谁持有

| 交接位置 | 实现 | 边界行为 |
| --- | --- | --- |
| DDR UI → 音频 | SmartConnect 和播放器预取队列 | 将突发的内存响应转换为均匀的采样输出 |
| 音频 → RMII | `aes50_block_fifo`，两槽 | 一次交接整个 289 位块，写满报告 `tx_overflow` |
| RMII ↔ GMII | `aes50_async_fifo` | 保留数据与控制位的对应关系，两个方向各有自己的读写节拍 |
| 接收 RMII → 音频 | `aes50_block_fifo`，两槽，读端寄存 | `accepted` 且 `rx_write_ready` 时写入，满时报告 `rx_overflow` |

[跨域逻辑](../rtl/aes50_cdc.sv) 让写端把完整数据放入已获得的槽位，再同步格雷码指针通知读端。读端看到指针变化后才能使用数据。接收 FIFO 的 `REGISTER_OUTPUT` 先将稳定槽位锁存起来，直到读握手才释放。指针同步需要时间，因此网线上最后一位到达、帧校验通过、音频域看到 `rx_read_valid` 是三个不同事件。

### 为什么实板接收端可以连续播放

`rmii_rx` 从 PHY 引脚产生 `valid`、`error` 和 `dibit`。`aes50_frame_rx` 先检查前导、包头字段和包头 CRC-8，再验证 MAC FCS。`ENABLE_FEC=1` 时，它用行校验定位并修复可纠正的数据位，重新核对 FCS 后才交付音频块。模块给出 `accepted`、`rejected`、`parity_rows` 和纠错计数。端点在收帧起始附近获取本地窗口编号 `frame_slot`，将其与收到的块一起入队。接下来由所选接收端决定何时消费。

| 场景 | 通用 `aes50_playback` | 冻结 `endpoint.sv` |
| --- | --- | --- |
| 选择块 | 用时隙距离、截止时间和标记检查决定播放或丢弃 | 在块边界取队首有效块，按到达顺序播 |
| 数据暂缺 | 保持预定时隙，缺块按严格模型处理 | 在空队列上输出零，每个采样节拍都可重新尝试 |
| 输出幅度 | `locked` 时输出 `played` | 两声道各自有符号右移四位，约衰减 24.1 dB |
| 验证用途 | 双向固定延迟与故障向量 | 当前实板的连续播放与间断恢复 |

[冻结端点](../bench/v2-stage1-stable-20261221/endpoint.sv) 在 `sample_index=0` 且 `run_sample`、`rx_read_valid` 同时为真时取出一块。最高的 48 位音频 `[287:240]` 交给 `played`，余下五对存进 `pending_audio`。之后五拍依次移出这五对。第六对播完，索引归零，才需要下一块。这样即便 FIFO 此时已空，手里的五对仍可正常播完。

假设 A 块刚播完，B 块校验失败，C 块在三个采样节拍后才可见。此时输出可能是 `A4、A5、0、0、0、C0、C1…`。第一次空读将 `streaming` 清零并产生一次 `missing`，后续连续空读继续静音。C 到达即可从 C0 恢复。若 C 已经排在队首，则直接接上 C0。由此可见，拒收计数和听到的静音长度并非一一对应。同步失锁时清空当前块和播放状态，重新建立同步后从新队首开始。

## 7. 从 PCM 到耳机，以及曲末回绕

[I²S 发送器](../rtl/aes50_i2s.sv) 在 BCK 下降沿更新串行信号，接收模型在上升沿读取。LRCK 低对应左声道，高对应右声道。每个声道占 32 个 BCK，数据最高位在声道切换后延迟一位开始，依次传 24 个有效位，其余位置填零。JA1、JA2、JA3 分别连到 PCM5102A 的 BCK、LCK、DIN。DAC 将串行样本转换成模拟电压。

| 相对时刻 | 稳态中的一块数据 |
| --- | --- |
| 0 µs | 收集第 0 对 |
| 20.833 至 104.167 µs | 依次收集第 1 至 5 对，块完成后进入跨域队列 |
| 125 µs | 开始收集下一块，上一块可同时在网络上传输 |
| 接收侧首次取块后 | 每 20.833 µs 输出下一对，125 µs 后尝试取下一块 |

以《My Sunset》的 `N=15,653,824` 为例，`N % 6 = 4`。若从歌曲位置 0 对齐某块开头，曲末块的六个位置依次为 `N−4、N−3、N−2、N−1、0、1`。下一块从 2 起步。回绕由播放器完成，网络和 I²S 均维持原节拍。若加载期间端点已经在传静音，歌曲第 0 对也可能落在块中间。

发送队列预填时间、六对采样的收集时间、网络串行时间、CDC 延迟、接收端等待下一拍和 DAC 的模拟延迟共同影响首次出声。严格模型里的 12 对延迟等于 250 µs，适用于该模型的约定。实板 FIFO 在首个可用块处启动，实际端到端延迟需要在发送和接收两侧用同一标记测量。

## 8. 模块与源码索引

### 主工程 RTL

| 文件 | 模块及职责 |
| --- | --- |
| [vcu108_sgmii_aes50_top.sv](../rtl/vcu108_sgmii_aes50_top.sv) | 发送板顶层，选择音源，实例化时钟、网络 IP、桥、存储器和端点，连接状态灯 |
| [vcu108_sgmii_clocking.sv](../rtl/vcu108_sgmii_clocking.sv) | 产生网络接口相关时钟和锁定、延迟就绪信号 |
| [ultrazed_aes50_top.sv](../rtl/ultrazed_aes50_top.sv) | 通用接收板顶层，连接 Pmod、音频时钟、RMII 和 PHY 管理 |
| [aes50_bench_core.sv](../rtl/aes50_bench_core.sv) | 综合链路状态与复位、选择并行音源、向端点分发时钟和采样数据 |
| [ddr_song_player.sv](../rtl/ddr_song_player.sv) | AXI 左右字读取、预取、循环、状态与异常标志 |
| [pcm_song_player.sv](../rtl/pcm_song_player.sv) | 片上 ROM 读取、采样步进、循环或单次结束 |
| [aes50_endpoint.sv](../rtl/aes50_endpoint.sv) | 协调主从启动、编解码器、组块、帧收发与严格时隙播放 |
| [aes50_sync.sv](../rtl/aes50_sync.sv) | `aes50_sync_tx` 产生脉冲、标记和准备信号，`aes50_sync_rx` 识别脉宽、判断锁定与超时 |
| [aes50_cdc.sv](../rtl/aes50_cdc.sv) | `aes50_collect` 收集六对，`aes50_block_fifo` 交接整块，`aes50_async_fifo` 供异步桥接，`aes50_playback` 执行严格播放策略 |
| [aes50_frame.sv](../rtl/aes50_frame.sv) | `aes50_frame_tx` 编码帧体，`aes50_frame_rx` 从二位数据流还原并校验音频块 |
| [rmii_tx.sv](../rtl/rmii_tx.sv) | 生成前导和 FCS、串行拆分、控制帧间隔与供数不足处理 |
| [rmii_rx.sv](../rtl/rmii_rx.sv) | 整理 CRS_DV、RXD 和错误信号，提供对齐的二位数据流 |
| [rmii_gmii_bridge.sv](../rtl/rmii_gmii_bridge.sv) | 在 RMII 与 GMII 之间转换位宽、有效节拍和时钟域 |
| [lan8720_mdio.sv](../rtl/lan8720_mdio.sv) | 通用 LAN8720 寄存器管理、PHY 识别和链路状态 |
| [aes50_i2s.sv](../rtl/aes50_i2s.sv) | `aes50_i2s_tx` 串行输出 DAC 数据，`aes50_i2s_rx` 从 ADC 位流拼回左右样本 |

### 冻结镜像和调试路径

[diag.sv](../bench/v2-stage1-stable-20261221/diag.sv) 是实板接收顶层，接入独立调试时钟，采集时钟、同步、RMII 和 DAC 引脚状态。[core.sv](../bench/bench-audio-20261219-v1/core.sv) 连接从端和调试计数。[stable.sv](../bench/bench-audio-20261219-v1/stable.sv) 的 MDC 半周期默认 50 个 RMII 拍，折合约 500 kHz，轮询计数 500,000 拍约 10 ms，实际还要加寄存器事务时间。[endpoint.sv](../bench/v2-stage1-stable-20261221/endpoint.sv) 实现 FIFO 播放。[pcm_test_tone.sv](../bench/bench-audio-20261219-v1/pcm_test_tone.sv) 保留冻结核心的本地测试信号依赖。

[demo.sh](../demo.sh) 默认从 `build/timing-opt` 选择优化后的两板镜像，执行 `start-pick`、`pick` 和 `change` 时自动启动本机 `hw_server` 并复用同一套加载流程。设置 `AES50_DEMO_PROFILE=stable` 时，[restore.sh](../bench/v2-stage1-stable-20261221/restore.sh) 会解压并校验稳定归档，再使用归档中的镜像。`rx.bit` 用于接收板，[phy_diag.sv](../bench/bench-audio-20261219-v1/phy_diag.sv) 对应的临时诊断镜像由 [probe.tcl](../bench/bench-audio-20261219-v1/probe.tcl) 在发送板上复位、检查 PHY，随后装回指定镜像。主工程的 [program_board.tcl](../vivado/program_board.tcl) 服务常规板卡与片段模式，整曲演示使用 `load_song.tcl`。冻结接收工程重建步骤见[恢复说明](../bench/v2-stage1-stable-20261221/README.md)。

## 9. 软件、仿真与上板如何互相核对

| 要核实的行为 | 入口 | 能观测到的范围 |
| --- | --- | --- |
| 整曲跨块回绕、饥饿恢复和幅值 | [sw/bench.py](../sw/bench.py) | `Player` 模拟 DDR 预取与消费，`Receiver` 模拟队列和静音。默认快跑传递块，`--wire` 经过包头 CRC-8、FEC、MAC FCS 和接收 FIFO，再从首块时刻输出 WAV |
| 严格时隙和同步 | [model.py](../sw/model.py)、[clock.py](../sw/clock.py)、[system.py](../sw/system.py) | 参考时钟、链路延迟、双向调度、故障及 WAV 轨迹 |
| 数据编码与外部对照 | [wire.py](../sw/wire.py)、[interfaces.py](../sw/interfaces.py)、[compare_v2.py](../sw/compare_v2.py) | 帧布局、I²S、MAC、RMII 位序及外部参考实现差分 |
| RTL 与向量 | [vectors.py](../sw/vectors.py)、[top_vectors.py](../sw/top_vectors.py)、[测试台](../sim/testbench/)、[Makefile](../Makefile) | `make check-vectors` 核对参考数据，`make sim-top-sgmii` 检查双向桥接，`make sim-rmii` 检查帧与接口 |
| 片段音频 | [music.py](../sw/music.py)、[music_regression.py](../sim/music_regression.py) | `make sim-music` 检查 ROM 播放到接收 I²S 的逐位一致性 |
| 实板整曲 | [验收规格](SPEC/README.md) | 校准、全量回读、位置推进与回绕、链路稳定性及模拟试听 |

软件快跑跳过逐位传输，片段回归使用 ROM 路径。两者分别定位样本处理与协议问题。DDR 服务延迟、板间信号质量、DAC 模拟输出仍需实板测量。当前验收范围为自有双板台架，第三方 AES50 设备互通尚待验证。

## 10. 从症状定位到信号

| 现象 | 优先检查 | 下一步 |
| --- | --- | --- |
| DDR 校准超时、回读失败 | `calibrated`、`ready_n`、参考时钟、镜像与探针 | 检查加载日志中的首次失败地址和板卡 DDR 配置 |
| LED0 单独亮 | SGMII 时钟已锁，进一步核对速率和双工 | 查接收镜像、LAN8720 REFCLK、MDIO 与 Cat5e，必要时按手册复位 PHY |
| 播放器已预填但位置不动 | `locked → armed → started → run_sample → ddr_tick` | 依次核实本地时钟锁定、正向同步、回送和共地 |
| 位置推进，耳机静音 | 收帧、通过、拒收计数和 `rx_read_valid` | 若 `played` 有变化，查 JA1/2/3、DAC 模式、静音脚和模拟输出 |
| 偶发咔嗒、断续 | 发送状态位 29、接收溢出、缺块、复位和失锁计数 | 先确定事件在哪一侧增加，再看预取水位、PHY 状态与时钟接触 |

冻结 `metrics` 从高到低共 11 个 16 位计数，依次是收帧、通过、拒收、溢出、采样、静音、缺块、复位、失锁、启动和短帧。连续读两次观察增量，单次回绕按模 65,536 处理。调试探针可见范围取决于镜像。主机 `position` 的低 27 位按曲长回绕，跨曲末时用 `(新位置 − 旧位置 + N) % N` 计算前进量。例如实板记录 `15,637,069 → 31,379`，代入曲长得到前进 48,134 对，约 1.003 秒。这个读数确认发送端跨过曲末，接收端是否连续要结合缺块计数和试听判断。
