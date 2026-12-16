# 上板验证

## 当前可执行的双板分线演示接线

软件比特流目前按 VCU108 SGMII 主端、UltraZed RMII 从端构建。先按模块丝印和商品图核对针脚，所有信号共地。断电接线，上电前检查 VCC 未误接到信号针。

1. **数据网口**。VCU108 板载 RJ45 用 Cat5e 直连 UltraZed 上 LAN8720 模块的 RJ45。VCU108 不接 LAN8720。UltraZed LAN8720 的 RMII `RXD0/RXD1/CRS_DV/TXD0/TXD1/TX_EN` 依次接 PL Pmod JB 的 2/3/4/7/8/10 针，模块 `REFCLK` 接 JB1，模块 `MDC/MDIO` 在当前从端接 JA8/JA9。模块针脚以 V1142 实物标记为准。该模块的 `nINT/REFCLK` 功能和 50 MHz 时钟跳线需要收货后确认，`REFCLK` 必须配置成向 FPGA 输出。
2. **时钟和同步**。PCM1808 模块的 12.288 MHz MCK 输出分接 VCU108 J52 针8 和 UltraZed JB针9。VCU108 J52针2 `sync_out` 接 UltraZed JA针7 `sync_in`。UltraZed JA针4 `sync_out` 接 VCU108 J52针4 `sync_in`。两板 GND 相连，短线优先。
3. **音频输入**。PCM1808 的 BCK/LRCK 接 VCU108 J52 针1/针3，DOUT 接 J52针7。PCM1808 配置为从模式，板上晶振输出 MCK。先不把第二块 PCM1808 接进系统。
4. **音频输出**。两块 PCM5102A 的 BCK、LCK、DIN 分别接所在 FPGA 的 BCK、LRCK、DAC 数据输出。VCU108 信号来自 J52针1、针3、针5。UltraZed 信号来自 JA针1、针2、针3。DAC 模块供电、FMT/XSMT/SCK 按模块说明和丝印连接。3.5 mm 输出接示波器或音箱。

VCU108 J52针9/10和 UltraZed 两组 Pmod 的针5/11为地。不要用 J52 的 3.3 V 针给模块供电，除非确认该模块 VCC 输入额定值和接线。先测 MCK 频率，再连到两块 FPGA。此方案中的同步仍走独立杜邦线，网线只承载以太网数据，不是最终 AES50 单线方案。

### Bitstream

| 板卡 | 工程 | Bitstream |
| --- | --- | --- |
| VCU108 主端，SGMII | [发送板.xpr](../build/vivado/发送板/发送板.xpr) | [vcu108_sgmii_aes50_top.bit](../build/artifacts/vcu108-aes50/vcu108_sgmii_aes50_top.bit) |
| UltraZed-EV 从端，RMII | [接收板.xpr](../build/vivado/接收板/接收板.xpr) | [ultrazed_aes50_top.bit](../build/artifacts/ultrazed-aes50/ultrazed_aes50_top.bit) |

两个 bitstream 均为 12.288 MHz MCK 配置。时钟、链路协商、桥接整帧处理和跨域复位已有仿真覆盖，布局布线结果及保留警告见[软件结果与时序审核](board-readiness.md#本轮软件结果)。当前主机 JTAG 扫描返回 `No JTAG cable found`，完整端点的下载和音频联调需要两板连接后执行。

完整演示链路为信号源 → VCU108 PCM1808 → FPGA → 板载 RJ45 → Cat5e → UltraZed LAN8720 → FPGA → PCM5102A → 示波器。

下载前连接原配电源和 USB JTAG。默认只连接要下载的板子，执行下列对应命令。脚本自动选择唯一匹配器件，下载后刷新 DONE 状态并核验，只写 FPGA 易失配置。

```sh
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal -source vivado/program_board.tcl -tclargs tx
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal -source vivado/program_board.tcl -tclargs rx
```

若需保持两板同时连电脑，脚本会逐条 JTAG 链查找目标 FPGA。识别到同型号多个目标时会打印歧义错误，断开多余的同型号板卡后重试。[AMD 下载与 DONE 状态说明](https://docs.amd.com/r/2025.2-English/ug908-vivado-programming-debugging/Programming-the-Hardware-Device)

## 板级输入

- 确认 FPGA 完整料号、引脚电压和原理图，PHY 型号及 FPGA 侧接口，Codec 型号、配置接口和数字音频接口。按原理图和数据手册编写板级顶层、XDC 与复位时序。
- 确认公司采用的 AES50 标准版本、采样率、位宽、通道映射、参考设备和双方时钟角色。用标准全文核对物理连接、同步与帧格式。AES50 是点对点互连，音频同步时钟与数据并行传输。参考 [AES50-2020 官方预览](https://www.aes.org/publications/standards/preview.cfm?ID=45)。
- 核对 RJ45 到 100BASE-TX PHY 的数据路径，以及独立音频同步线对到时钟电路的路径。普通以太网口的链路灯只反映 PHY 状态。初次调试使用已知良好的线缆，两端直连并分别观察 PHY 链路和音频同步锁定。
- PCM 模块使用单时钟域 ready/valid。若 Codec、发送或接收有独立时钟，需要按实际时钟关系处理 CDC、FIFO 溢出及欠载。连续音频链路不能靠仿真中的 ready/valid 回压消除采样时钟偏差。

## VCU108 与 UltraZed-EV 台架准备

暂定 VCU108 为发送板（主端，`xcvu095-ffva2104-2-e`），Avnet UltraZed-EV 为接收板（从端，`xczu7ev-fbvb900-1-e`）。两端均双向收发。套件标识为 `AES-ZU7EV-1-SK-G Rev 1.0`，按 Avnet 商用 SOM 配置使用 `-1-e` 器件等级。

### UltraZed-EV 单板 I/O 自检

2026-12-15，Vivado 通过绿色 JTAG 模块识别出 `xczu7` 和 `arm_dap`。已构建并临时下载 [Pmod GPIO 自检](../rtl/ultrazed_pmod_smoke.sv)，该 bitstream 只配置易失 PL，没有写入 QSPI 或 eMMC。实现 DRC 为零错误。设计使用 SOM 的 300 MHz 差分时钟输出，在 JA Pmod 的 1-4 脚输出同相、约 1.12 Hz 方波。

测量时不连接音频或 LAN8720 模块。示波器设为 DC 耦合、10×探头，地夹接 JA 的 5 脚或 11 脚，探头尖端接 JA 的 1 脚。预期看到约 0-3.3 V 方波，周期约 0.895 s。工程、约束与复现脚本位于 `rtl/ultrazed_pmod_smoke.sv`、`vivado/ultrazed_smoke.xdc`、`vivado/create_ultrazed_smoke.tcl` 和 `vivado/program_ultrazed_smoke.tcl`。示波器读数确认后再推进 LAN8720/音频模块接线。

Pmod 插座是 2.54 mm 间距，普通 2.54 mm 杜邦线可以连接。JA 的 5、11 脚是地，6、12 脚是 3.3 V，插线时以连接器上的 1 脚标记为准，不把 3.3 V 接到信号脚。当前自检的 JA1-4 对应 FPGA 封装脚 B15、A15、A17、A16，四个输出同相。

无需外接线也可用 JTAG 观察内部波形。`ultrazed-ila` 工程在 300 MHz 时钟域采集 28 位计数器和 JA 输出，Vivado Hardware Manager 已成功触发并导出 1024 个样本到 `build/artifacts/ultrazed-ila/ila_capture.csv`。UART 由载板 CP2105 连接 Zynq PS MIO，Port 0 对应 MIO34/35，Port 1 对应 MIO32/33，需要 ARM/PS 软件初始化后才有串口数据。UART 适合输出状态和计数值，PL 内部时序波形使用 ILA。

### VCU108 单板 LED 自检

Vivado 通过板载 Digilent JTAG 识别到 `xcvu095_0`，已临时下载独立 LED 自检 bitstream。启动状态为 HIGH，bitstream DRC 零错误，布线后建立和保持时序余量分别为 +2.204 ns 和 +0.079 ns。自检用板载 300 MHz 时钟驱动用户 LED DS7，用户已现场确认 LED 闪烁。

Vivado 工程位于 `build/vivado/vcu108-smoke/vcu108-smoke.xpr`，构建和下载脚本分别为 `vivado/create_vcu108_smoke.tcl` 和 `vivado/program_vcu108_smoke.tcl`。引脚和电平取自 VCU108 Rev. 1.0 Master XDC。

### UltraZed-EV 1 kHz 音频自检

独立工程 `build/vivado/ultrazed-audio-demo/ultrazed-audio-demo.xpr` 复用项目正弦发生器和 I²S 发送器。用板载时钟生成标称 3.072 MHz BCK 和 48 kHz LRCK，两路发送相同的 24 位 1 kHz 正弦。Vivado XSim 从顶层 I²S 输出逐位解码 96 个立体声帧并验证幅值、声道顺序及帧周期。实现 DRC 零错误，建立和保持时序余量分别为 +14.503 ns 和 +0.010 ns。

通过板载 JTAG 下载 `build/artifacts/ultrazed-audio-demo/ultrazed_audio_demo.bit`，同时关联同目录同名 `.ltx`。在 Hardware Manager 中把 JTAG 频率设置为 3 MHz，打开 ILA 并触发采集。探针 `debug_capture.pins_1[2:2]`、`debug_capture.pins_2[1:1]`、`debug_capture.pins[0:0]` 依次对应内部 BCK、LRCK、DIN。ILA 以标称 12.288 MHz 采样，16,384 点覆盖约 1.33 ms。[AMD 调试核时钟设置](https://docs.amd.com/r/2025.2-English/ug908-vivado-programming-debugging/Debug-Cores-Clocking-Guidelines)

实板 JTAG 下载和 ILA 采集已通过。BCK 为每 4 个 ILA 样本一周期，LRCK 为每 256 个样本一周期。按 BCK 上升沿解码 63 个完整立体声帧，左右声道一致，与预期正弦 PCM 对齐后的最大误差为 0 LSB。`build/artifacts/ultrazed-audio-demo/` 下的 `audio_capture.ila`、`audio_capture.csv`、`audio_pcm.csv` 和 `audio_pcm.png` 保存原始采样和解码结果。实体引脚电气特性及 DAC 模拟输出还需现场测量。

I²S 信号从载板丝印 `JX2 JA PL PMOD` 引出，1 脚 BCK、2 脚 LRCK、3 脚 DIN、5 或 11 脚 GND。按收货模块核对 VIN、FMT、XSMT 和 SCK 配置后，再接 PCM5102A。模拟输出幅度和毛刺留到实验室用示波器测量。[TI PCM5102A 数据手册](https://www.ti.com/lit/ds/symlink/pcm5102a.pdf#page=15)

### 音频与网口台架

正弦演示计划用信号源向 PCM1808 输入 1 kHz 正弦，VCU108 采集并发送，UltraZed-EV 接收后通过 PL 输出 I²S 给 PCM5102A。示波器 CH1 观察输入，CH2 观察 DAC 对应声道的模拟输出。先确认两测点可共地，探头地夹接信号地。当前分线台架使用 VCU108 板载 SGMII RJ45 和 UltraZed PL Pmod 上的 LAN8720，另外用短线分发共用 MCK、双向同步和地。UltraZed-EV 板载 88E1512/RGMII 路径终止于 PS MIO，不属于当前 PL 工程。

已购模块为带晶振 PCM1808 两块、PCM5102A 两块和 LAN8720 两块。模块到手后先拍清 PCB 正反面、排针标注与时钟跳线，再按模块版本制作线束。首轮用主端一块 PCM1808 作输入和音频时基，两板各用一块 PCM5102A 观测输出；第二块 ADC 暂作备件。一块 LAN8720 接 UltraZed PL Pmod，VCU108 使用板载 PHY。LAN8720 模块向 UltraZed 提供有效的 50 MHz REF_CLK。先验证模块的 REFCLK 和 MDIO，再连接双板数据口。

VCU108 快速入门手册列出了原配 12 V 电源、USB 线、以太网线、SMA 线和接口回环附件。借板时核对实物，优先找齐原配电源和 USB 数据线。首轮模块测试按接口准备排针线和模拟音频转接线。最终单线台架还需要两端同步收发和从端时钟恢复，待选定接口与电平后确定物料。

AES50 端点的数据面由 XCVU095 的 FPGA 可编程逻辑实现，不需要 ARM 核心。VCU108 板上的 Zynq-7000 器件属于板载系统控制器，本项目不依赖它来收发 AES50。[VCU108 用户指南](https://docs.amd.com/r/en-US/ug1066-vcu108-evaluation-board)

- VCU108 板载 RJ45 PHY 为 Marvell M88E1111，FPGA 侧 SGMII PCS/PMA bitstream 已生成。UltraZed LAN8720 使用 RMII 接 PL Pmod。两 PHY 通过 Cat5e 互通，实际链路仍需上板检查。[VCU108 用户指南，板载以太网](https://docs.amd.com/r/en-US/ug1066-vcu108-evaluation-board)
- VCU108 发送端用其 PHY 的 `SGMIICLK_P/N` 625 MHz 接收参考时钟。PCM1808 MCK 经 J52 针8输入，当前 DRC 报告该 I/O 非 GCIO 脚并记录了非专用时钟路径。首次下载后应先在 J52 针8确认 MCK 为 12.288 MHz，再确认音频 MMCM 锁定和链路状态。
- VCU108 板载铜口的四对双绞线都用于以太网，AES50 同步仍需要两根额外逻辑同步线和共地。当前硬件尚无单网线同步差分收发和从端时钟恢复前端。
- 逐板核实完整 FPGA 料号和板卡版本，取原配 12 V 电源及 USB JTAG 线。VCU108 使用板载 Digilent JTAG，接口为 Micro-B。下载前按板卡快速入门指南接电，勿将外形相似的 ATX 6-pin 电源线插入板上电源接口。[VCU108 快速入门](https://www.amd.com/content/dam/amd/en/documents/products/adaptive-socs-and-fpgas/boards-kits/quickstart-guides/xtp400-vcu108-quickstart.pdf)

### 接口核对

下表信号方向以 [RTL 端点](../rtl/aes50_endpoint.sv) 为基准。

| 通路 | RTL 与项目目标 | 按板图和实物确认 |
| --- | --- | --- |
| 100BASE-TX 数据 | `rmii_clk` 输入为 50 MHz。`tx_en`、`txd[1:0]` 为端点的发送输出，`crs_dv`、`rxd[1:0]`、`rx_er` 为接收输入。 | 从 RJ45 经磁性器件追到 PHY，再追到 FPGA。核对 PHY 型号、100 Mb/s 全双工配置、管理与复位、FPGA 侧接口模式、参考时钟来源和方向。若板上只引出 RGMII 等其他接口，先确定适配或外接 RMII PHY 的方案，分别核对 PHY 侧时钟、RTL 侧 50 MHz 时钟及接收错误信号。 |
| 独立同步及恢复时钟 | `sync_in`、`sync_out` 是 FPGA 逻辑侧信号。`audio_clk` 输入为 49.152 MHz，`sample_ce` 输出为 48 kHz。主端用本地时钟产生标称 3.072 MHz 同步和 ASSM，接收回送用于监测。从端用收到的同步恢复 `audio_clk`，首轮直接回送所选同步。`locked` 是 RTL 的同步活动判据，PLL 锁定需另测。 | 追踪 RJ45 独立线对、差分收发、A/B 选择和发送使能。核对极性、终端、时钟输入以及恢复 PLL 的参考、输出、锁定信号和失锁静音路径。A/B 路由、恢复 PLL 和板级复位由外部电路及顶层接入。 |
| I²S 模拟录放 | `codec_bclk` 输出 3.072 MHz，ADC 的 `codec_adc_ws`、`codec_adc_sd` 为输入，DAC 的 `codec_dac_ws`、`codec_dac_sd` 为输出。WS 为 48 kHz，每声道 32 个 BCLK，24 bit MSB 在 WS 翻转后一拍。`PCM_TEST_PORT=1` 选择 `pcm_in` 注入，实录用 `PCM_TEST_PORT=0`，在 `pcm_out` 可抓取播放数据。 | 核对板载或外接 Codec 的模拟输入与输出、配置总线、复位与静音，以及共享 BCLK 下 ADC 能否提供 WS、DAC 能否接收 WS。按器件手册核对 MCLK，项目参考值为 12.288 MHz，由板级提供。 |

规格和边界见 [BOARD-01、DEMO-01/02 和 CLK-01/02](SPEC/requirements.md)、[板级时钟与复位架构](SPEC/architecture.md)及[时序规格](SPEC/timing.md)。

VCU108 和其他借用板的官方资料入口、已核实的信号和仍缺的图纸见 [006 板卡证据](../AI_cooperation/006-board-readiness.md)。拿板、识别 JTAG 和分批备料的步骤见 [上板与采购准备](board-readiness.md)。

### 首次测试顺序

有接口适配时，分别测量适配器的 PHY 侧时钟和端点的 `rmii_clk`。做失锁测试时也要覆盖从端恢复时钟停振或不可靠的情况，确认仍有时钟的板级控制路径或 Codec 硬件静音能维持 DAC 静音，并观测 PLL 重新锁定、识别 ASSM 后才恢复输出。

1. **认板并对图。** 拍下两块板的底板和核心板丝印、版本、芯片顶标及连接器标识。记录对应原理图文件、版次与页码，把三条通路追到 FPGA 封装脚和 Bank，核对供电、I/O 电平及信号方向。对应关系明确后再确定接线、顶层约束和角色。
2. **上电并分项测量。** 用 JTAG 识别器件，核对电源、参考时钟和复位。读出 PHY 的 100 Mb/s 全双工链路状态并测 50 MHz RMII 时钟。同步通路用示波器确认标称 3.072 MHz、约 163 ns 的普通脉冲，以及约每 42.67 ms 一组约 122 ns／203 ns 的 ASSM 短、长脉冲。另测从端恢复的 49.152 MHz、PLL 锁定和回送。Codec 先用已知 PCM 测 DAC，再用信号源测 ADC，最后做本地模拟回环，核对 BCLK、WS、数据对齐及左右声道。
3. **分线双板验证。** 如需临时分线，用 100BASE-TX 数据线和独立同步/回送连线。端点取得同步并识别 ASSM 后，用逻辑分析仪或 ILA 检查收发 dibit 和候选全长帧。注入左右不同的数字序列，验证两个单向及同时双向，在 `pcm_out` 对齐后逐样本无错、无串道，并记录与 12 样本数字播放目标的差异。稳态记录 `rejected`、`missing`、`tx_overflow`、`rx_overflow` 和 `parity_rows`，确认无新增异常。断开同步并复接，观察失锁静音、重新识别 ASSM 后恢复。分线结果记为台架通过。
4. **同一根线整机验收。** 用最终前端与同一根点对点线缆承载数据和独立同步线对，重跑双向数字比对和掉线恢复，再用模拟录放验证左右声道、正弦波及 MP3 听测。分别保存 PHY 状态、PLL/ASSM 波形、错误计数和音频结果。链路灯仅用于观察 PHY，整机验收需同步与音频判据同时通过。模拟门限按[音频验收](audio-acceptance.md)记录。

## 调试顺序

| 阶段 | 操作与判据 |
| --- | --- |
| 1. 配置与时钟 | JTAG 下载并记录版本。测参考时钟和 Codec 所需时钟，确认复位释放与时钟锁定。检查实现时序和跨时钟域报告。 |
| 2. 本地 Codec | 先用 FPGA 内部已知 PCM 测 DAC，再用模拟信号测 ADC，并完成 ADC 到 DAC 本地回环。分别验证左右声道、电平与持续输出。Codec 接口为 I²S/TDM 时检查帧同步、位时钟和数据对齐。 |
| 3. 双板互通 | 按接线表连接板载 RJ45 与 LAN8720 RJ45、共用 MCK 和同步线。先验证主端 ADC 到接收板 DAC。UltraZed 当前以内部测试音作为反向发送源。记录时钟锁定、帧错误、FIFO 溢出和欠载，覆盖掉线重连与复位。两板当前共用 PCM1808 MCK 作为音频参考，验证立体声。 |
| 4. 端到端音频 | 测量正弦波并进行 MP3 播放听测。两端均可抓取 PCM 时，用已知序列对齐通道与端到端延迟后逐样本比对。参见 [音频验收](audio-acceptance.md)。 |

硬件调试建议在各自时钟域探测锁定或有效状态、帧错误计数、FIFO 水位与异常计数，以及 ADC 和 DAC 侧样本。ILA 可在失锁、错误计数变化或 FIFO 异常时触发，按故障所在阶段缩小排查范围。
