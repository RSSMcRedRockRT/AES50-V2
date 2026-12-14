# 上板验证

目标链路：信号源 → TX ADC / Codec → TX PCM → AES50 发送 → 线缆 → AES50 接收 → RX PCM → RX DAC / Codec → 仪器或音箱。

## 板级输入

- 确认 FPGA 完整料号、引脚电压和原理图，PHY 型号及 FPGA 侧接口，Codec 型号、配置接口和数字音频接口。按原理图和数据手册编写板级顶层、XDC 与复位时序。
- 确认公司采用的 AES50 标准版本、采样率、位宽、通道映射、参考设备和双方时钟角色。用标准全文核对物理连接、同步与帧格式。AES50 是点对点互连，音频同步时钟与数据并行传输。参考 [AES50-2020 官方预览](https://www.aes.org/publications/standards/preview.cfm?ID=45)。
- 核对 RJ45 到 100BASE-TX PHY 的数据路径，以及独立音频同步线对到时钟电路的路径。普通以太网口的链路灯只反映 PHY 状态。初次调试使用已知良好的线缆，两端直连并分别观察 PHY 链路和音频同步锁定。
- PCM 模块使用单时钟域 ready/valid。若 Codec、发送或接收有独立时钟，需要按实际时钟关系处理 CDC、FIFO 溢出及欠载。连续音频链路不能靠仿真中的 ready/valid 回压消除采样时钟偏差。

## VCU108 与 UltraZed-EV 台架准备

暂定 VCU108 为发送板（主端，`xcvu095-ffva2104-2-e`），Avnet UltraZed-EV 为接收板（从端，`xczu7ev-fbvb900-1-i`）。两端均双向收发。用户提供的套件标识为 `AES-ZU7EV-1-SK-G Rev 1.0`。接收工程采用 Avnet 板卡定义的器件，核心板与底板各自的版本待核实。

正弦演示计划用信号源向 PCM1808 输入 1 kHz 正弦，VCU108 采集并发送，UltraZed-EV 接收后通过 PL 输出 I²S 给 PCM5102A。示波器 CH1 观察输入，CH2 观察 DAC 对应声道的模拟输出。先确认两测点可共地，探头地夹接信号地。两端外接 PL RMII PHY，短台架另接同步收发和恢复电路。UltraZed-EV 板载 88E1512/RGMII 路径终止于 PS MIO，不属于当前 PL RMII 工程。

已购模块为带晶振 PCM1808 两块、PCM5102A 两块和 LAN8720 两块。模块到手后先拍清 PCB 正反面、排针标注与时钟跳线，再按模块版本制作线束。首轮用主端一块 PCM1808 作输入和音频时基，两板各用一块 PCM5102A 观测输出；第二块 ADC 暂作备件。两块 LAN8720 分别接两板 PL。每端 PHY 与本地 FPGA RMII MAC 按模块时钟模式配置有效的 50 MHz REF_CLK，两端以太网链路时钟可以独立。先分别验证本地 RMII 收发，再连接双板。

VCU108 套件照片显示原配 12 V 电源、USB 线、以太网线和 SMA 线都已随板提供。FMC、PCIe 和 QSFP 回环附件可用于先验证开发板本身。当前只需准备模块对应的排针跳线和模拟音频转接线。AES50 同步线收发前端暂缓购买，等 PL 引脚和电平约束冻结后再定型号。

AES50 端点的数据面由 XCVU095 的 FPGA 可编程逻辑实现，不需要 ARM 核心。VCU108 板上的 Zynq-7000 器件属于板载系统控制器，本项目不依赖它来收发 AES50。[VCU108 用户指南](https://docs.amd.com/r/en-US/ug1066-vcu108-evaluation-board)

- VCU108 板载 RJ45 PHY 为 Marvell M88E1111，板级连接使用 SGMII。当前 AES50 RTL 端点端口为 RMII，因此现有 RTL 不能直接连接板载 RJ45。需要先选定 FMC/扩展口外接 RMII PHY，或者实现并验证 SGMII MAC/PHY 适配。[VCU108 用户指南，板载以太网](https://docs.amd.com/r/en-US/ug1066-vcu108-evaluation-board)
- VCU108 FMC 电压配置和 FPGA Bank VCCO 决定外接模块的电平兼容性。先依据 VCU108 用户指南、原理图和外接模块原理图核对 VADJ、时钟输入脚、空闲 I/O、连接器朝向与回流地，再定线束和电平转换。不要先把 3.3 V RMII 模块直接连到 FMC。
- VCU108 不提供本项目所需的 AES50 独立同步线收发和恢复时钟功能。该路径仍需 FMC/扩展口上的差分收发与时钟恢复前端，或外置模块。Codec 可先用扩展 I²S 模块或外部 PCM 测试源，具体型号和电平待确认。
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
| 3. 双板互通 | 主从 FPGA 板直连，分别验证两个方向，再同时双向传输。先用不同声道的测试音核对路由。记录时钟锁定、帧错误、FIFO 溢出和欠载，覆盖掉线重连与复位。板 A 提供 48 kHz 时基，板 B 恢复时钟，验证两路立体声。 |
| 4. 端到端音频 | 测量正弦波并进行 MP3 播放听测。两端均可抓取 PCM 时，用已知序列对齐通道与端到端延迟后逐样本比对。参见 [音频验收](audio-acceptance.md)。 |

硬件调试建议在各自时钟域探测锁定或有效状态、帧错误计数、FIFO 水位与异常计数，以及 ADC 和 DAC 侧样本。ILA 可在失锁、错误计数变化或 FIFO 异常时触发，按故障所在阶段缩小排查范围。
