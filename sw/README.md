# AES50 软件模拟

## 当前 DDR4 与 FIFO 实板模式

软件模型与当前硬件保持同一条主路径：48 kHz s32le 文件 -> 24 位采样对 -> 每 6 对一个端点块 -> 候选 AES50 线帧 -> 包头 CRC-8、FEC 和 MAC FCS -> 接收 FIFO -> I²S 右移四位。`sw.bench` 默认仍提供快速采样块模式，`--wire` 会实际调用 `sw.wire.encode_frame()` 和 `decode_frame()`。

在仓库根目录执行，输入与 [上板加载](../docs/howtouse.md) 共用同一份 PCM。

```bash
python3 -B -m sw.bench build/full/song.pcm build/full/received.wav
python3 -B -m sw.bench build/full/song.pcm build/full/drop.wav --samples 48000 --drop-block 10
python3 -B -m sw.bench build/full/song.pcm build/full/wire.wav --samples 600 --wire
python3 -B -m sw.bench build/full/song.pcm build/full/fec.wav --samples 600 --wire --flip-payload-bit 2 17
python3 -B -m sw.bench build/full/song.pcm build/full/no-fec.wav --samples 600 --wire --no-fec --flip-payload-bit 2 17
```

默认输出一整轮 48 kHz 双声道 24 位 WAV。`--samples` 按采样对计，超过曲长自动回绕。每六对一块，曲末连续填入下一轮。`--drop-block` 模拟丢包，`--reject-block` 模拟拒收，块号从 0 开始。空队列输出静音，连续缺块只在从播放进入静音时记一次。下个有效块到达即恢复。输出采用冻结接收端的有符号算术右移四位。

[实板模型](bench.py) 从 DDR 校准成功、链路锁定开始，时间原点为首块预定可见时刻。播放器预取 64 对，达到 32 对启动。可用 `Player.refill(count)` 控制内存供数，`tick()` 消耗一对，`status` 读取位置和欠载位。接收端 `receive()` 和 `tick()` 可独立调用以模拟突发到达，`reset()` 清除排队及播放中的块。计数使用软件累计值。

整曲快跑假定 DDR 正常服务、组帧传输成功，直接传递采样块。AXI 事务、电气时序、PHY 协商和 CDC 延迟不在此模式内。逐位协议和严格时隙回归使用下方入口。

## 协议参考模型与 RTL 回归

从仓库根目录运行。需要 Python 3.12 或更新版本。软件参考模型使用标准库，歌曲转换与歌曲转换测试另需 ffmpeg。

~~~bash
python3 -B -m unittest discover -s sw/tests -v
python3 -B -m sw --samples 36
python3 -B -m sw --samples 36 --drop-block 1
python3 -B -m sw --samples 36 --reject-block 1
python3 -B -m sw --samples 600 --rx-period-ppm -1000
~~~

CLI 输出 CSV。输入为左声道 1 kHz、右声道 1.5 kHz 的测试 PCM。将标准输出重定向可形成供比较的样本记录。

双板 WAV 与同步轨迹可用以下命令生成。WAV 保留源位宽与前置 12 个静音样本。CSV 也包含建立同步前的样本点。

~~~bash
python3 -B -m sw.system input.wav output.wav --csv trace.csv
python3 -B -m sw.system a.wav b-out.wav --reverse-input b.wav --reverse-output a-out.wav
~~~

WAV 为 48 kHz、立体声、16 或 24 bit PCM。两路分别通过组帧、RMII dibit、接收重组和解帧。数据传播延迟可用 --data-delay 指定，同步线传播延迟可用 --sync-delay-ticks 指定。


| 字段 | 含义 |
| --- | --- |
| tick、epoch_tick、state | 从 0 开始的绝对采样序号、当前同步会话内的采样序号、播放状态。失锁时会话序号为空。 |
| in_l/in_r、out_l/out_r | 输入与输出的有符号 PCM。正常播放时，输出应等于同会话内 12 个节拍前的输入。 |
| tx_block、rx_block、rx_fault | 当拍提交或播放的块号，仅在对应边界有值。拒收和丢失在播放边界登记。 |
| missing_blocks、rejected_blocks、sync_losses | 实例生命周期累计计数。失锁清空在途块，保留计数，恢复时块号从 0 开始。 |
| arrival_time、rx_time | 1/3 ns 为单位的候选块可见时刻和本地播放边沿。丢弃的帧没有到达时刻。 |
| late_blocks、overflow_blocks | 各记录迟到和 RX 容量不足。前者错过截止已记缺块，之后的迟到记录用于诊断。 |
| parity_error_frames | FCS 和帧头有效且已交付的帧中，存在行校验差异的帧数。 |

## 模型接口

- **master_sync_pulse(index)** 返回主端同步线一周期的上升和下降沿，以 49.152 MHz 整数拍表示。每 16 拍一个同步线周期，每 1024 拍一个音频样本。索引从复位后的首个采样边界开始，第一组 ASSM 短、长脉冲从样本 2048 开始。
- **DuplexLink(master_timed=True)** 从主端实际生成的候选 ASSM 周期选择双板首块锚点。每次 step 推进一个主端样本，从端跟随理想同频时钟。sync_ok 由测试注入，失锁后链路相位重建而主端脉冲计数连续。
- **AudioPath.step** 默认以名义同相采样节拍推进 CSV 仿真。负的 RX 周期偏差使 RX 加快，用于试验未恢复时钟的后果。两个 ASSM 锚点可独立设置。receive_frame 可接入捕获的帧以及 RX 前导观测和到达时刻。**DuplexLink** 让两个方向共享失锁与恢复事件。
- **encode_frame / decode_frame** 读写候选全长 AES50 帧，包含帧头、六个采样时刻的 48 路 PCM、AUX 空闲、ASSM、行校验和 MAC FCS。帧头和 FCS 有效时，行校验差异通过解码结果报告。
- **i2s_encode / i2s_decode** 用 64 个 BCLK 上升沿的 WS、SD 记录表示立体声 PCM，入口按 WS 下降沿对齐。
- **mac_wire_bytes / decode_mac_wire** 处理不含 VLAN 的普通 MAC 帧包络。输入者提供 60–1514 字节的已填充帧体。**rmii_tx_cycles / rmii_frame_bytes** 生成 50 MHz TX 引脚有效与数据值，并还原一段已对齐的有效 dibit。周期 0 从前导码开始，帧间使用最短 48 个空闲周期。生成器的轨迹用于帧内和最小间隔检查，启动握手和真实 PHY 接收时序另行定义。

## 外部协议对照

使用仓库外的 AES50v2 固定提交和 GHDL 复现差分验证。脚本运行三项上游测试，并比较两帧完整 RMII 字节和一个完整 ASSM 周期的输出。时钟以短脉冲对齐，另核验 v2 默认复位偏移。

~~~bash
git clone https://github.com/YetAnotherElectronicsChannel/AES50v2.git /tmp/aes50-v2-reference
git -C /tmp/aes50-v2-reference checkout --detach 69e6cedfb2ee42e9acc48cd9a88fe3fa1bad5303
make compare-v2 V2_SRC=/tmp/aes50-v2-reference
~~~

可用 GHDL=/path/to/ghdl 指定可执行文件。上游测试的编译目录、日志和导出波形都在 /tmp 下的当次临时目录中。

PCM 调度通过完整候选帧验证传输和播放截止，I²S 与逐拍 RMII 接口可独立比对。换用独立设备抓包与同步波形后，还需验证 ASSM 实际捕获、PHY 接收和纠错行为。具体条件见 [验证规格](../docs/SPEC/README.md)。
## 歌曲准备

`python3 -B -m sw.music '歌曲.mp3' --start 30 --seconds 10 --output build/music` 使用 ffmpeg 转换歌曲，生成片上 ROM 初始化文件、24 位参考 WAV 和转换记录。命令需在仓库根目录运行，完整构建、接线和试听步骤见[歌曲演示](../docs/music-demo.md)。
