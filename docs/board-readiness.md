# AES50 上板与采购准备

暂定 VCU108 为发送板（主端，`xcvu095-ffva2104-2-e`），Avnet UltraZed-EV 为接收板（从端，`xczu7ev-fbvb900-1-i`）。两端均双向收发。用户提供的套件标识为 `AES-ZU7EV-1-SK-G Rev 1.0`。接收工程采用 Avnet 板卡定义的器件，核心板与底板各自的版本待核实。最终验收要求同一根网线传输数据和同步。

VCU108 的 RJ45 板载 PHY 为 Marvell M88E1111，FPGA 侧使用 SGMII。UltraZed-EV 的 RJ45 使用 SOM 上的 Marvell 88E1512 PHY，通过 RGMII 连接 PS MIO Bank 502，1.8 V 电平。当前 `aes50_endpoint` 的以太网接口是 RMII，两块板的板载 RJ45 均不能直接接入该 RTL。UltraZed-EV 的照片确认载板有 PL Pmod 与 FMC HPC，可供外接 PL RMII PHY，具体针脚、电压及参考时钟须依 Rev 1.0 对应资料核对。[UltraZed-EV 设计指南](https://d7rh5s3nxmpy4.cloudfront.net/CMP7377/files/UltraZed-EV-CC-Designers-Guide-rev-1.3.pdf#page=13)

## 第一次到实验室

1. 取出两块开发板、各自原配电源和下载线。拍下每块板的底板 `REV`、核心板型号、FPGA 顶标，以及 RJ45 附近的芯片丝印。优先从这些信息匹配 [官方资料包](../AI_cooperation/006-board-readiness.md)。
2. 每次只把一块板接到主机。使用对应的原配电源和标有 JTAG 的接口或厂商下载器。在 Vivado Hardware Manager 中打开目标，记录识别到的 FPGA 型号。首次下载使用匹配板卡版本的原厂 LED 示例，通过 JTAG 下载到 FPGA。观察 LED 心跳或按键响应，记录比特流及板卡版本。此时无需连接网线或音频模块。 [AMD 硬件目标说明](https://docs.amd.com/r/2025.2-English/ug908-vivado-programming-debugging/Opening-a-Hardware-Target-Using-Tcl-Commands)
3. 从对应的原理图和 XDC 核对电源、JTAG、时钟、LAN 和扩展接口。登记连接器方向、管脚、Bank 的实物 VCCO 及两个可用时钟输入。用板厂示例或 MDIO 查板载 PHY 型号和百兆全双工。此后才能固定板级顶层、XDC 和线束。

## VCU108 套件配件确认

用户提供的 VCU108 Quick Start Guide 照片显示套件包含原配电源、USB 线、以太网线、SMA 线、两块 FMC 回环板、PCIe 回环板和 QSFP 回环模块。它们可以用于 VCU108 上电、自检、JTAG 下载和接口回环。已购 Cat5 线可作为 AES50 台架线缆备用。照片中的 Vivado voucher 属于随套件提供的历史授权凭证，当前机器已有 Vivado 和许可证服务，不需要为本项目再次购买 Vivado。

## 采购清单

| 用途 | 数量与型号 | 下单或借用条件 |
| --- | --- | --- |
| 线材和现有仪器 | **已具备或随板提供**：Cat5 网线、VCU108 原配电源、USB 线、SMA 线、示波器。**可能需要补**：2–4 根 3.5 mm 音频线或信号源到模块的转接线、两端各一套杜邦/排针跳线。 | 先根据 PCM1808、PCM5102A、LAN8720 实物排针购买对应母对母或母对公线。VCU108 套件的电源、JTAG USB、以太网线和 SMA 线不需要重复购买。单线验收使用四对全通网线。 [AES50 物理层](https://aes.org/project-status/aes50-r/) |
| 立体声 ADC/DAC | 已购 PCM1808 带晶振模块 2 块、PCM5102A 模块 2 块。首轮每板先接 1 块 DAC，PCM1808 主端接 1 块作为时钟源和模拟输入，另一块 ADC 预留。 | 到货后逐块确认模块针脚、供电、逻辑电平、PCM1808 晶振频率及 MCK 方向、MD0/MD1 模式和 PCM5102A 的 FMT/XSMT/SCK 配置。首轮不把两个独立 ADC 晶振同时当作同步采样时钟。PCM5102A 可由 BCLK+LRCK 三线模式工作，板级验证其实际模块的 SCK 配置。 [PCM1808 数据手册](https://www.ti.com/lit/ds/symlink/pcm1808.pdf) · [PCM5102A 数据手册](https://www.ti.com/lit/ds/symlink/pcm5102a.pdf#page=25) |
| 双板 RMII 数据口 | 已购 LAN8720 模块 2 块，计划每块 FPGA 的 PL 接 1 块。 | 模块版本、针脚、供电和时钟跳线需实物核对。每端 LAN8720 与本地 FPGA RMII MAC 按模块配置共享或正确分配 50 MHz REF_CLK。以太网链路两端不需要共用同一个 50 MHz 时钟。核对 VCU108 Pmod 的电平转换、UltraZed PL Pmod 的 Bank 电压和模块 I/O 电平后再制作线束。先各自完成 MDIO 读 PHY ID、RMII loopback 和以太网收发，再接双板。PHY 的 RJ45 数据口只用于分线台架，AES50 同步前端仍另行连接。 [LAN8720A 产品资料](https://www.microchip.com/en-us/product/LAN8720A) |
| AES50 同步线前端 | **暂缓采购**。每端需要同步线收发、方向控制、终端和恢复时钟电路。 | 当前 LAN8720 只解决 100BASE-TX 数据口，不能承载 AES50 独立同步线。等两块板的 PL 引脚和电平确定后，再按原理图采购差分收发器、终端、RJ45/磁性器件或采用可测的短线分立前端。 [参考前端设计](https://github.com/YetAnotherElectronicsChannel/AES50/tree/60e772eda29255a76d9534b8647d04de1b76c80c/Hardware%20Design) |
| 音频时钟 | 主端 1 路 49.152 MHz 本地参考，从端 1 套恢复电路。候选分别为 ECS `ECS-3225MV-491.52-CN-TR` 和 Cirrus `CS2600-CN`。 | 可先借用信号源提供共同的参考验证数字通路。独立恢复方案需验证从端以 3.072 MHz 同步为频率参考乘 16、短长脉冲通过、失锁静音和重锁。旧参考板的 CS2100 已停产。CS2600 评估子卡依赖配套母板，采购评估套件前先核对整套物料。 [ECS 振荡器](https://ecsxtal.com/products/oscillators/surface-mount-oscillators/ecs-3225mv-491-52-cn-tr/) · [Cirrus CS2600](https://www.cirrus.com/products/cs2600) · [CS2100 停产说明](https://www.cirrus.com/products/cs2100) |

临时共用音频参考只用于尽早验证双向数字收发和左右声道。随后用独立差分同步线和从端恢复时钟验证失锁、回送及重连，再把同步和数据合入同一根网线。验收流程以 [上板验证](board-bringup.md) 和 [音频验收](audio-acceptance.md) 为准。

## 已购模块的台架推进

1. 拍摄两种模块各自正反面和排针丝印。记录 PCM1808 晶振标记、可配置跳线、LAN8720 模块 PCB 版本及其 50 MHz 时钟选择电阻/跳线，不要只凭芯片型号套用模块针序。
2. VCU108 和 UltraZed-EV 分别先做独立 I/O 工程。验证 PCM1808 MCK、BCK、LRCK、DOUT，PCM5102A BCK、LRCK、DIN 与模拟输出，再验证 LAN8720 的 50 MHz、MDC/MDIO、CRS_DV、RXD、TX_EN、TXD。此阶段不接两块板之间的线。
3. 每块 LAN8720 按本模块配置与所在 FPGA 端点提供有效的 RMII 50 MHz 时钟。两端链路时钟可独立。先证明各端本地 PHY 与 FPGA 收发正常，再用短 Cat5e 做双板数字回环。
4. 两个 PCM5102A 可分别作为两板的模拟播放监视口。PCM1808 第二块先留作备件，只有确认从端 ADC 的采样时钟能由恢复时钟驱动后，才用于从端模拟输入。

## 软件验证状态

本机 Vivado 2025.2 已通过以下两种端点综合。器件和角色用于覆盖逻辑分支。实物器件、主从分工及约束按对应原理图确定。

```sh
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal -source vivado/check_endpoint.tcl -tclargs xcvu095-ffva2104-2-e master
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal -source vivado/check_endpoint.tcl -tclargs xczu7ev-fbvb900-1-i slave
```

以上两种配置均通过端点综合。UltraZed-EV 接收工程 `synth_1` 完成，98 条普通警告，零错误和零关键警告。接收工程已布线，WNS `-2.252 ns`，619 个建立时间违例端点，75 个逻辑端口缺少引脚和电平约束。

发送板实现已完成布局布线且无未布线网络，但 WNS 为 `-3.177 ns`，违反时序。当前逻辑时钟约束把两个独立时钟域之间的 CDC 路径作为普通时序路径分析，板级时钟关系和 CDC 约束尚未核实，因此此报告用于暴露待处理路径，不能作为时序收敛结论。工程仍缺 75 个端口的封装管脚和 I/O 标准，Vivado DRC 报 `NSTD-1` 与 `UCIO-1`，不能生成可上板 bitstream。尚未验证板载 SGMII PHY、FMC 引脚或外部 RMII PHY。当前硬件管理器未枚举到 JTAG 设备。

VCS W-2024.09-SP1 已验证可取得许可证。`lmg` 是交互式 Bash 的别名，用于启动本机许可证服务。服务已运行时可直接执行 `make sim-vcs`。PCM 回环通过。VCS 也复跑了 `tb_top` 的正常和故障场景，每个方向分别逐样本通过 4,139 和 8,239 个立体声采样点。Vivado 仍用于综合和上板，Icarus 可用于以下回归。

```sh
make sim-iverilog sim-demo sim-sync sim-i2s sim-rmii sim-cdc check-vectors
make sim-top
```
