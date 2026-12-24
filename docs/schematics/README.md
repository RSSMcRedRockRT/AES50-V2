# 开发板原理图与模块资料

按[逐线接线表](../board-pinout.md)连接实物，按[XDC 对照表](../xdc-pinout.md)查封装脚及电气标准。下方保留原版板卡资料与模块照片。

## FPGA 开发板

| 开发板 | 原理图与引脚资料 |
| --- | --- |
| VCU108 Rev 1.0 | [原理图 0381631](0381631_HW-U1-VCU108_REV1_0_SCHEMATIC_20150629_124440_cu.pdf)（87 页）、[Master XDC](VCU108_Rev1.0_U1_04222015.xdc)，均取自 [AMD XTP405 原厂资料包](https://docs.amd.com/v/u/en-US/VCU108-Schematics-XTP405)。原理图第 69 页用于核对 J52/J53 Pmod。 |
| UltraZed-EV SOM | [Avnet SCH-US2SOM 原理图](PRJ-US2SOM-1-01-03-Schematic-Prints.pdf)（PCB Rev 1、BOM 01、Variant 03，共 25 页）。第 4 页为板载千兆 PHY。对照 [Tria 产品资料](https://www.tria-technologies.com/product/ultrazed-ev/)。 |
| UltraZed-EV 载板 | [Avnet SCH-US3CAR 原理图](https://www.avnet.com/fsp/opasdata/d120001/medias/docus/190/PRJ-US3CAR-1-01-02-Schematic-Prints.pdf)（PCB Rev 1、BOM 01、Variant 02）。第 5 页为板载 RJ45，第 9 页为 FMC HPC，第 11 页为 JA1/JA2 PL Pmod，第 13 页为 JTAG。原始 PDF 的下载请求返回错误，当前使用在线来源。另见 [Avnet 出厂测试 XDC](https://github.com/Avnet/hdl/blob/master/Boards/UZ7EV_EVCC/uz7ev_evcc_factest.xdc)。 |

### UltraZed-EV PL Pmod 针脚

本文的连接器 JA1、JA2 分别对应项目接线表中的 JA、JB。例如 JA2 的 1 脚写作 JB1。按 SCH-US3CAR 第 11 页的 Pmod 针号与 Avnet 出厂测试 XDC 的网络名交叉核对。实际插线时以连接器的 1 脚标识为准。两组 Pmod 均使用 3.3 V 逻辑。

| Pmod 针号 | JA1 FPGA 封装脚 | JA2 FPGA 封装脚 |
| --- | --- | --- |
| 1 | B15 | G16 |
| 2 | A15 | G15 |
| 3 | A17 | E15 |
| 4 | A16 | D15 |
| 5、11 | GND | GND |
| 6、12 | 3.3 V | 3.3 V |
| 7 | J16 | F16 |
| 8 | H16 | F15 |
| 9 | K15 | E17 |
| 10 | K14 | D17 |

JA2 的信号网标有 GC。用于 50 MHz RMII 或音频参考时，具体时钟脚仍需通过 Vivado 时钟布线检查。

## 已购模块

V2 稳定版使用 LAN8720 和 PCM5102A。PCM1808 仅供识别旧版接线。以下为用户提供的商品图。按收货板复核丝印和版本后，再把信号分配到 FPGA 的具体针脚。

| 模块 | 图中可读信息 | 接线前核实 |
| --- | --- | --- |
| [PCM1808_IIS ADC](modules/pcm1808-iis.jpg) | 图中可见 USB-C、3.5 mm 输入座和标为 MCK、DATA、BCK、LRCK、VDD33、GND 的六针焊盘。DATA 为 ADC 串行输出。 | 核对晶振标记、MCK 是否由模块驱动、BCK/LRCK 的方向和 MD0/MD1 模式。核对 VDD33 是输入还是稳压输出，再决定供电方式。参见 [TI PCM1808 数据手册](https://www.ti.com/lit/ds/symlink/pcm1808.pdf)。 |
| [PCM5102A DAC 与卖家原理图](modules/pcm5102a-vendor-schematic.jpg) | 图片标示 SCK、BCK、DIN、LCK、GND、VIN。LCK 对应 I²S 的 LRCK。卖家示意图芯片标为 PCM5102，收货后以实物顶标和跳线为准。 | 核对 VIN 允许的电压，以及 FMT、XSMT 和 SCK 跳线。台架从 UltraZed 输入 BCK、LRCK、DIN。按芯片手册核实 SCK 接地的三线模式。参见 [TI PCM5102A 数据手册](https://www.ti.com/lit/ds/symlink/pcm5102a.pdf#page=25)。 |
| [优信电子 LAN8720 V1142](modules/lan8720-v1142.jpg) | 排针丝印可辨认 TX1、TX0、TX-EN、RX0、RX1、CRS、MDC、MDIO、nINT/REFCLK、GND、VCC、NC。 | 核对 VCC 与 I/O 电平、50 MHz 时钟来源和方向、复位配置。nINT/REFCLK 的实际功能取决于模块设计和上电配置。RX_ER 没有单独丝印，按实物核实是否引出。参见 [Microchip LAN8720A 数据资料](https://www.microchip.com/en-us/product/LAN8720A)。 |

PCM1808 和 LAN8720 的商品图用于识别模块与排针。匹配这两个小板版本的完整原理图仍待取得。
