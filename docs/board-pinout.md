# 两块 FPGA 与三块模块的物理接线

断电布线。先找连接器上的 1 脚，再按针号查表。`JA1` 表示 UltraZed 载板 PL Pmod JA 的第 1 脚，`J52-1` 表示 VCU108 J52 的第 1 脚。两种连接器的电源位置不同。模块按丝印逐根接，照片朝向可能与实物相反。[原理图和模块照片](schematics/README.md)

## 先确定每块板的作用

| 部件 | 连接对象 | 用途 |
| --- | --- | --- |
| VCU108 | 电脑 JTAG、PCM1808、UltraZed、LAN8720 RJ45 | 存歌、发音频、发同步 |
| UltraZed-EV SOM 与载板 | 电脑 JTAG、PCM1808、VCU108、LAN8720 排针、PCM5102A | 收包、回送同步、输出 I²S |
| PCM1808 模块 | MCK 一分二 | 提供公共时钟，整曲数据来自 DDR4 |
| LAN8720 V1142 | 网线、UltraZed JA/JB | 以太网物理层转换 |
| PCM5102A | UltraZed JA、模拟音频设备 | 数字音频转换为模拟输出 |

## 逐线接线表

| 起点 | 终点 | 作用 |
| --- | --- | --- |
| PCM1808 MCK 分支 A | VCU108 J52-8 | 12.288 MHz 输入 |
| 同一 MCK 分支 B | UltraZed JB9 | 与发送板同源 |
| PCM1808 GND | VCU108 J52-9 | 时钟参考地 |
| VCU108 J52-10 | UltraZed JA11 | 实板使用的跨板共地 |
| VCU108 J52-2 | UltraZed JA7 | 正向同步 |
| UltraZed JA4 | VCU108 J52-4 | 同步回送 |
| VCU108 板载 RJ45 | LAN8720 RJ45 | Cat5e 直连，接收侧使用外接模块网口 |
| UltraZed JA1 | PCM5102A BCK | 串行位时钟 |
| UltraZed JA2 | PCM5102A LCK / LRCK | 左右声道时钟 |
| UltraZed JA3 | PCM5102A DIN | 音频数据 |
| UltraZed JA5 | PCM5102A GND | 音频参考地 |
| PCM5102A 模拟输出 | 音频输入或耳放 | 试听 |

下表采用模块视角。上述 JA5、JA11 已使用时，LAN8720 地线可接 JB5 或 JB11。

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


JB1 必须接配置成 50 MHz 输出的 `nINT/REFCLK`，JB9 接音频 MCK。`NC` 留空。模块无独立 RX_ER 引脚。PCM5102A 三线 I²S 模式按模块跳线确认 SCK 接地、FMT 为 I²S、XSMT 解除静音。MCK 两个分支均接 FPGA 输入。

## 电源与预留端子

两板使用各自电源。沿用原台架各模块已确认的供电方式，模块信号地加入上表公共地。现有照片无法确定每一批小板的稳压与跳线。新模块先核对 PCM1808 的 USB-C 和 VDD33 方向、PCM5102A 的 VIN 允许范围、LAN8720 的 VCC 与 I/O 电压。避免同时从 USB 和排针反向供电。

| 接口 | 地 | 3.3 V 电源脚 | 信号侧 |
| --- | --- | --- | --- |
| VCU108 J52 | 9、10 | 11、12 | FPGA 侧 1.8 V，经 U41 转为接头侧 3.3 V |
| UltraZed JA、JB | 每组 5、11 | 每组 6、12 | PL Pmod 3.3 V |

整曲模式可空出 J52-1、3、5、7。扩展采集时，J52-1 → PCM1808 BCK，J52-3 → LRCK，PCM1808 DATA → J52-7，需 ADC 处于从模式和相应音源逻辑。扩展发送侧 DAC 时用 J52-1、3、5 分别接 BCK、LCK、DIN。两个 FPGA 都会驱动本地 BCK、LRCK，禁止将两板同名输出相连。

## 换板后怎样复原连接

先按方向找新板的信号端，再查该端连接器针号。例：正向同步由发送板 `sync_out` 驱动接收板 `sync_in`，当前实际路径是 BC13 → J52-2 → JA7 → J16。回送则为 A16 → JA4 → J52-4 → BF7。每条线按此方法检查电平和驱动方。[全部封装脚与移植步骤](xdc-pinout.md) · [接线后启动](howtouse.md)
