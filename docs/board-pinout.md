# VCU108 与 UltraZed-EV 接线表

本接线用于分线台架。VCU108 板载 RJ45/M88E1111 走 SGMII，UltraZed PL Pmod 接一块 LAN8720 模块走 RMII。两端 RJ45 用 Cat5e 连接，音频同步和回送仍用独立杜邦线。完整 FPGA 引脚依据见 [板卡原理图与模块照片](schematics/README.md)。

## 网络接口

| LAN8720 V1142 信号 | UltraZed Pmod | FPGA 封装脚 | 方向 |
| --- | --- | --- | --- |
| REFCLK 50 MHz | JB1 | G16 | 模块输出到 FPGA |
| RX0 | JB2 | G15 | 模块到 FPGA |
| RX1 | JB3 | E15 | 模块到 FPGA |
| CRS | JB4 | D15 | 模块到 FPGA |
| TX0 | JB7 | F16 | FPGA 到模块 |
| TX1 | JB8 | F15 | FPGA 到模块 |
| TX-EN | JB10 | D17 | FPGA 到模块 |
| MDC | JA8 | H16 | FPGA 到模块 |
| MDIO | JA9 | K15 | 双向，开漏/上拉按模块核实 |
| GND | JA/JB 5 或 11 | GND | 信号共地 |

MCK 接 UltraZed **JB9 / E17**。JB9 与 JB10 已分别核对 Avnet 原厂 pinout。Pmod 6、12 脚为 3.3 V，暂不拿它给模块供电。模块的排针没有独立 RX_ER 信号，因此接收错误输入在当前顶层固定为无错误。LAN8720 照片显示 nINT/REFCLK 复用针，需实物确认该针已配置为 50 MHz 输出。

## 音频与同步

VCU108 J52 信号根据 VCU108 Rev 1.0 原理图和 Master XDC。针 9、10 为 GND，针 11、12 为 3.3 V。UltraZed Pmod 的 5、11 为 GND，6、12 为 3.3 V。VCU108 J52 与 UltraZed 的针号排列不同，逐针按原理图、连接器 1 脚标识和下表连接。VCU108 J52 的 FPGA 侧为 1.8 V，连接器侧经板载 U41 TXS0108E 转换为 3.3 V。[VCU108 原理图第 69 页](schematics/0381631_HW-U1-VCU108_REV1_0_SCHEMATIC_20150629_124440_cu.pdf#page=69)

| 信号 | VCU108 J52 | UltraZed | 说明 |
| --- | --- | --- | --- |
| PCM1808 MCK | 8 | JB9 | 模块 MCK 输出，标称 12.288 MHz。短线并接两板 |
| BCK | 1 | JA1 | VCU ADC 输入时钟和两侧 DAC 输出时钟 |
| LRCK/LCK | 3 | JA2 | ADC/DAC 帧时钟 |
| PCM1808 DATA | 7 | — | VCU108 ADC 串行输出 |
| VCU DAC DIN | 5 | — | VCU108 PCM5102A 输入 |
| UltraZed DAC DIN | — | JA3 | PCM5102A 输入 |
| 同步发送 | 2 | JA7 | VCU108 到 UltraZed |
| 同步回送 | 4 | JA4 | UltraZed 到 VCU108 |
| 公共地 | 9/10 | JA/JB 5/11 | 两板和信号模块共地 |

两块 FPGA 各自生成本地 BCK 和 LRCK。VCU108 J52-1、J52-3 连接发送侧 PCM1808 和本地 PCM5102A。UltraZed JA1、JA2 连接接收侧 PCM5102A。表中这两行列出各板用途，两个 FPGA 的 BCK 输出之间、LRCK 输出之间禁止相连。跨板连接为共用 MCK、两根交叉同步信号和公共地。

VCU108 输入时钟 `mclk_in` 对应 BC16，非 GCIO，XDC 使用了 `CLOCK_DEDICATED_ROUTE FALSE`。需上板测 MCK 和音频时钟锁定。PCM5102A 图示针序为 SCK、BCK、DIN、LCK、GND、VIN，PCM1808 图示可见 MCK、DATA、BCK、LRCK、VDD33、GND。模块各自供电和逻辑电压尚未由完整原理图确认，先核对 PCB 正反面和芯片/稳压器标记，再按模块允许范围供电。不要把 FPGA Pmod 的 3.3 V 直接接到未知 VIN/VDD33。

## 工程与当前边界

发送板的 SGMII-to-copper PCS/PMA 通过 VCU108 板载 PHY 和 RJ45 工作。工程不使用 VCU108 FMC 或第二块 LAN8720。UltraZed 板载 PHY 接 PS MIO，不属于 PL 设计。

比特流默认 PCM1808 MCK 为 12.288 MHz，命令行可另建 24.576 MHz 变体。当前三类商品模块尚未由实物照片确认排针方向、供电方案及 LAN8720 REFCLK 跳线。对应商品照片及待核对项见 [模块资料](schematics/README.md)。
