# AES50 上板与采购准备

当前优先平台为借到的 AMD/Xilinx VCU108（目标 FPGA XCVU095）。第二块 FPGA 板仍从可借设备中选择，需结合接口和实物资料确认。先验证 VCU108 的 JTAG 与厂商示例，再确认第二块板和接口方案，之后搭双板台架。最终整机按同一根网线传输数据和同步的方案验收。

VCU108 的 RJ45 板载 PHY 为 Marvell M88E1111，板级资料标注 FPGA 侧使用 SGMII。当前 `aes50_endpoint` 的以太网接口是 RMII，不能直接接到板载 PHY。当前计划先用扩展接口接外置 RMII PHY，或实现并验证 SGMII 适配；扩展接口电压与引脚要按 VCU108 原理图和 Bank 配置核实。板载 PHY 和 RJ45 的可用性不代表现有 RMII RTL 已能驱动该网口。[VCU108 用户指南](https://docs.amd.com/r/en-US/ug1066-vcu108-evaluation-board)

## 第一次到实验室

1. 取出两块开发板、各自原配电源和下载线。拍下每块板的底板 `REV`、核心板型号、FPGA 顶标，以及 RJ45 附近的芯片丝印。优先从这些信息匹配 [官方资料包](../AI_cooperation/006-board-readiness.md)。
2. 每次只把一块板接到主机。使用对应的原配电源和标有 JTAG 的接口或厂商下载器。在 Vivado Hardware Manager 中打开目标，记录识别到的 FPGA 型号。首次下载使用匹配板卡版本的原厂 LED 示例，通过 JTAG 下载到 FPGA。观察 LED 心跳或按键响应，记录比特流及板卡版本。此时无需连接网线或音频模块。 [AMD 硬件目标说明](https://docs.amd.com/r/2025.2-English/ug908-vivado-programming-debugging/Opening-a-Hardware-Target-Using-Tcl-Commands)
3. 从对应的原理图和 XDC 核对电源、JTAG、时钟、LAN 和扩展接口。登记连接器方向、管脚、Bank 的实物 VCCO 及两个可用时钟输入。用板厂示例或 MDIO 查板载 PHY 型号和百兆全双工。此后才能固定板级顶层、XDC 和线束。

## 采购清单

| 用途 | 数量与型号 | 下单或借用条件 |
| --- | --- | --- |
| 线材和现有仪器 | 1 根短屏蔽 Cat5e 网线，可另备 1 根。模拟输入和输出各 1 根匹配插口的音频线。借用示波器、信号源和有源音箱。 | 库存缺少才补购。原配电源与下载线先随板找齐。单线验收用四对全通的网线。 [AES50 物理层](https://aes.org/project-status/aes50-r/) |
| 立体声 ADC/DAC | 若确无可复用模块，2 块 Digilent Pmod I2S2 `410-379`。 | 选为双端录放候选。先确认两端能提供 3.3 V 及匹配的信号电平和连接方式。板级顶层可让 FPGA 统一驱动 MCLK、BCLK 和 WS，Pmod ADC 设为 Slave，ADC WS 支路回接现有 RTL 的 `codec_adc_ws`。确认接线后再采购对应转接线束。 [Digilent 原理图](https://digilent.com/reference/_media/reference/pmod/pmodi2s2/pmodi2s2_sch.pdf) · [CS5343 手册](https://statics.cirrus.com/pubs/proDatasheet/CS5343-44_F5.pdf#page=12) |
| VCU108 上的 RMII 数据口 | 先检查是否有可借用的、与 VCU108 扩展口电平兼容的 RMII PHY 模块。 | 未确认具体模块和扩展接头接线前不采购。VCU108 板载 PHY 是 SGMII，不能直接替代当前 RTL 所需的 RMII。若外置 PHY 需要 3.3 V 逻辑，先核对 FMC VADJ、Bank VCCO 和电平转换。短线台架可让 PHY 与 AES50 同步前端分线，最终单线连接仍需专门前端设计。 [VCU108 用户指南](https://docs.amd.com/r/en-US/ug1066-vcu108-evaluation-board) |
| 两端与线缆之间的单线前端 | 初版预计每端 1 套。优先评审 `LAN8742A` 百兆 PHY 与 `SN65MLVD206B` 差分收发器候选，短台架先分线。 | 等前端原理图定版再下单。需要确定磁性器件、屏蔽 RJ45、两组同步收发、终端与保护、MDI/MDI-X 对应及板间转接。关键信号波形和收发方向要先测。 [参考前端设计](https://github.com/YetAnotherElectronicsChannel/AES50/tree/60e772eda29255a76d9534b8647d04de1b76c80c/Hardware%20Design) · [TI 差分收发器](https://www.ti.com/product/SN65MLVD206B) |
| 音频时钟 | 主端 1 路 49.152 MHz 本地参考，从端 1 套恢复电路。候选分别为 ECS `ECS-3225MV-491.52-CN-TR` 和 Cirrus `CS2600-CN`。 | 可先借用信号源提供共同的参考验证数字通路。独立恢复方案需验证从端以 3.072 MHz 同步为频率参考乘 16、短长脉冲通过、失锁静音和重锁。旧参考板的 CS2100 已停产。CS2600 评估子卡依赖配套母板，采购评估套件前先核对整套物料。 [ECS 振荡器](https://ecsxtal.com/products/oscillators/surface-mount-oscillators/ecs-3225mv-491-52-cn-tr/) · [Cirrus CS2600](https://www.cirrus.com/products/cs2600) · [CS2100 停产说明](https://www.cirrus.com/products/cs2100) |

临时共用音频参考只用于尽早验证双向数字收发和左右声道。随后用独立差分同步线和从端恢复时钟验证失锁、回送及重连，再把同步和数据合入同一根网线。验收流程以 [上板验证](board-bringup.md) 和 [音频验收](audio-acceptance.md) 为准。

## 软件验证状态

本机 Vivado 2025.2 已通过以下两种端点综合。器件和角色用于覆盖逻辑分支。实物器件、主从分工及约束按对应原理图确定。

```sh
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal -source vivado/check_endpoint.tcl -tclargs xcvu095-ffva2104-2-e master
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal -source vivado/check_endpoint.tcl -tclargs xcvu095-ffva2104-2-e slave
```

以上 VCU108 器件上的主从配置均已完成综合，均为零错误和零关键警告。发送板与接收板 Vivado 工程已重新生成为 `xcvu095-ffva2104-2-e`。发送板实现已完成布局布线且无未布线网络，但 WNS 为 `-3.177 ns`，违反时序。当前逻辑时钟约束把两个独立时钟域之间的 CDC 路径作为普通时序路径分析，板级时钟关系和 CDC 约束尚未核实，因此此报告用于暴露待处理路径，不能作为时序收敛结论。工程仍缺 75 个端口的封装管脚和 I/O 标准，Vivado DRC 报 `NSTD-1` 与 `UCIO-1`，不能生成可上板 bitstream。尚未验证板载 SGMII PHY、FMC 引脚或外部 RMII PHY。当前硬件管理器未枚举到 JTAG 设备。

VCS W-2024.09-SP1 已验证可取得许可证。`lmg` 是交互式 Bash 的别名，用于启动本机许可证服务。服务已运行时可直接执行 `make sim-vcs`。PCM 回环通过。VCS 也复跑了 `tb_top` 的正常和故障场景，每个方向分别逐样本通过 4,139 和 8,239 个立体声采样点。Vivado 仍用于综合和上板，Icarus 可用于以下回归。

```sh
make sim-iverilog sim-demo sim-sync sim-i2s sim-rmii sim-cdc check-vectors
make sim-top
```
