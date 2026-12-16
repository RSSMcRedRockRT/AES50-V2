# 006 板卡证据与上板准备

更新至 2026-12-15。暂定 VCU108 为发送板（主端，`xcvu095-ffva2104-2-e`），Avnet UltraZed-EV 为接收板（从端，`xczu7ev-fbvb900-1-e`）。两端均双向收发。套件标识 `AES-ZU7EV-1-SK-G Rev 1.0` 对应 Avnet 商用 SOM 配置。UltraZed 的 SOM、载板详细版本仍待实物标签确认。

## UltraZed-EV 从端

Avnet 将 `AES-ZU7EV-1-SK-G` 列为 UltraZed-EV Starter Kit。查找底板图纸时使用 `AES-ZUEV-CC-G`。原厂列出的配套核心板有 `AES-ZU7EV-1-SOM-G` 和 `AES-ZU7EV-1-SOM-I-G`，按实物标签匹配。`Rev 1.0` 仅按用户提供的套件标识记录。[Avnet 套件与组件对照 EOL21006](https://www.avnet.com/wcm/connect/5101d02b-2074-43e8-98ef-03e5c543abeb/EOL%2BNotification%2BEOL21006%2BUZ%2BSKs.pdf?MOD=AJPERES)

载板照片确认可见 PL Pmod 双排针、FMC HPC、两只 SFP+、SMA 时钟接口、PS Pmod、HDMI、SDI 和板载 RJ45。Avnet UltraZed-EV SOM 设计指南 Rev 1.3 指明 SOM 板载千兆 PHY 为 Marvell 88E1512，RGMII 连接到 PS MIO Bank 502，电平为 1.8 V。载板 RJ45 通过 SOM 连接器承接该 RGMII PHY。它不连接当前 PL 中的 RMII 端点，因此不能直接使用现有 RMII RTL 驱动板载 RJ45。PL 可使用载板扩展口，RMII PHY 和时钟需接 PL Pmod 或 FMC 的已核实引脚。SFP+ 可承载高速串行链路，但需要另行实现 PCS/PMA 与物理层方案，当前端点尚未包含该接口。[UltraZed-EV 设计指南，Ethernet PHY 与接口](https://d7rh5s3nxmpy4.cloudfront.net/CMP7377/files/UltraZed-EV-CC-Designers-Guide-rev-1.3.pdf#page=13) · [载板用户指南，PS RJ45](https://www.avnet.com/opasdata/d120001/medias/docus/190/UZ-EV-CC-UG-ver1.pdf#page=14)

用户确认套件为 `AES-ZU7EV-1-SK-G Rev 1.0`。Avnet 对应 SOM 使用 `XCZU7EV-1FBVB900`，`-G` 商用版本按 `xczu7ev-fbvb900-1-e` 建立当前板级工程。此前采用的 `-1-i` 是温度等级假设，现已更正。AES50 数据通路在 PL 中实现，不依赖 ARM/PS。JTAG 已识别 `xczu7`、IDCODE `00010100011100110000000010010011` 和 `arm_dap`。[Avnet UltraZed-EV](https://www.avnet.com/americas/products/development-boards/avnet-board-families/ultrazed/ultrazed-ev/)

已用 UltraZed-EV SOM 300 MHz 时钟输出和载板 JA Pmod 生成 `ultrazed_pmod_smoke` 自检。目标器件 `xczu7ev-fbvb900-1-e`，Vivado 2025.2 综合、实现、bitstream 生成通过，bitstream DRC 零错误；JTAG 临时下载成功，只配置易失 PL。等待示波器核对 JA pin 1 约 1.12 Hz、0-3.3 V 输出。约束与复现脚本见 `vivado/ultrazed_smoke.xdc` 和 `vivado/create_ultrazed_smoke.tcl`、`vivado/program_ultrazed_smoke.tcl`。

2.54 mm 杜邦线可用于 JA Pmod 台架测量，5、11 脚接地，6、12 脚为 3.3 V。另建 `ultrazed-ila` 工程，JTAG 下载后已成功枚举 `hw_ila_1` 并采集 1024 个样本，输出文件为 `build/artifacts/ultrazed-ila/ila_capture.csv`。载板 CP2105 的 Dual UART 属于 Zynq PS MIO，不能直接观察 PL 内部波形。通过串口输出需要 PS/ARM 软件，PL 波形优先使用 JTAG ILA。

[Avnet 出厂测试 XDC](https://github.com/Avnet/hdl/blob/master/Boards/UZ7EV_EVCC/uz7ev_evcc_factest.xdc) 的 PL Pmod 回环测试使用 16 个 LVCMOS33 信号，F16/F15、E17/D17 标为 HD_SE_06/07_GC 候选输入。使用前核实连接器针序、Bank 供电和时钟布线能力。

Vivado 2025.2 从端独立综合及接收工程 `synth_1` 均通过，日志确认 `MASTER=0`。旧接收工程备份在 `build/vivado/previous-vcu108-rx/`。

## VCU108（当前首选平台）

用户提供的 VCU108 Quick Start Guide 列出了原配电源、USB 线、以太网线、SMA 线与 FMC、PCIe、QSFP 回环附件。配件以实验室实际库存为准。首次上板优先借齐原配电源和 USB 数据线。本机已有可用于当前工程的 Vivado 环境。

- AMD/Xilinx 用户指南列出 FPGA 为 `XCVU095-2FFVA2104E`，Vivado part 使用 `xcvu095-ffva2104-2-e`。VCU108 的系统控制器包含独立的 Zynq-7000 器件，但本项目 AES50 数据通路目标是 XCVU095 Virtex UltraScale，无需依赖 ARM 核心。[VCU108 用户指南](https://docs.amd.com/r/en-US/ug1066-vcu108-evaluation-board)
- 板载 RJ45 PHY 为 Marvell M88E1111，FPGA 与 PHY 之间为 SGMII。当前 RTL 端点提供 RMII 50 MHz 接口，不能直接连板载 SGMII PHY。可行工程路径待选定，先评估从 FMC 接外置 RMII PHY，或增加经过仿真和板测的 SGMII 适配。不要按板载 RJ45 直接可用来制作现有 RTL 的 XDC。[VCU108 用户指南，以太网接口](https://docs.amd.com/r/en-US/ug1066-vcu108-evaluation-board)
- FMC VADJ 有多种板级设置，扩展模块的逻辑电压需对照实物跳线、FMC Bank VCCO 和模块原理图。扩展口上的差分对或时钟资源须按原理图确认后再分配为 RMII 参考时钟、AES50 同步收发和恢复时钟。[VCU108 用户指南，FMC](https://docs.amd.com/r/en-US/ug1066-vcu108-evaluation-board)
- 板载 USB JTAG 使用 Micro-B 接口。需一并借到板卡原配 12 V 电源和 Micro-B 数据线，按快速入门步骤上电并先验证 Hardware Manager 识别。[VCU108 快速入门](https://www.amd.com/content/dam/amd/en/documents/products/adaptive-socs-and-fpgas/boards-kits/quickstart-guides/xtp400-vcu108-quickstart.pdf)
- VCU108 目标器件的 `MASTER=1` 端点综合实测通过，零错误和零关键警告。该次综合未使用板卡引脚约束，也未包含 SGMII/FMC 板级接口，因此只验证 RTL 对目标 FPGA 的综合兼容性。

## 达芬奇 Pro A7 V2.6

- 用 [正点原子资料页](https://www.openedv.com/docs/boards/fpga/zdyz_dafenqipro.html) 的 [A 盘入口](https://pan.baidu.com/s/110wcO-FVa9HCz8DSryWDyQ) 和提取码 `1oat`，进入 `正点原子FPGA达芬奇Pro A7开发板资料（A盘）/3_开发板原理图和硬件相关文件`。目录实际列出 `达芬奇Pro底板原理图_V2.6.pdf`、`达芬奇Pro核心板原理图_V4.1.pdf`、`达芬奇Pro工业级核心板原理图_1V0.pdf`、`DaVinci_Pro_PIN.xdc` 和 `达芬奇Pro开发板IO引脚分配表.xlsx`。用公开提取码能列目录，PDF 与 XDC 的下载请求均未返回正文。图纸页码暂无法核实。
- 一份使用 XC7A100T-FGG484 达芬奇 Pro 的公开实验报告在 PDF 第 3 页记载 `YT8511` 和 RGMII。它可用来核对实物顶标，报告未给出底板版次。V2.6 实物的 PHY 型号及 FPGA 接口、两个 RJ45 的磁性器件和四对线走向、扩展口可用管脚与 VCCO 均待图纸核实。[实验报告第 3 页](https://www.sdie.org.cn/staticjt/upload/file/20251023/1761182554174159.pdf#page=3)
- 板卡到位后拍底板版本、核心板版本和 FPGA 顶标，获取同版底板 PDF、匹配核心板 PDF 及配套 XDC。先从底板图追 JTAG、电源、参考时钟和一个开发板 LED，跨板连接器逐项对上核心板和原厂 XDC。确认这些信号后用板厂示例或小顶层做 JTAG 下载和 LED 心跳。再从 LAN、扩展口和 Bank 供电页找外置 PHY 所需的连续参考时钟输入和空闲 I/O；板载口若证实为 RGMII，原口方案需另行做 RGMII 适配。

## MK7160FA-160T

- [米联客产品说明](https://www.uisrc.com/article.php?aid=105) 列出 `XC7K160T-2FFG676I`、两路千兆口和 FEP。旧硬件盘提取码 `0rfi` 的链接返回“链接不存在”。[新版官方目录](https://www.uisrc.com/dl/x-5164e8537b/) 标作 `MLK_F10_CK01-325T_MK7160`，实际用 [硬件盘](https://pan.baidu.com/s/1Mvo7eXq5l-00oz-QyYpAsA) 提取码 `asgb` 列得 `V2022/02_hardware/MK160TFA_HW20220110.zip`（110,904,470 字节）。本机未能取得 ZIP 正文，LAN、磁性器件及 FEP 的底板 PDF 页码待补。另有 [参考工程盘](https://pan.baidu.com/s/1zSFmgcjhXo8XI9m7x-Qiag)，提取码 `f54s`，可见 `03_soc_demo/3-1_ex_soc_fpga/3-1_03_ex_udp_pl_lan.rar`，尚无可核实属于该 160T 底板的铜口 XDC。
- FEP 有可交叉验证的引脚证据。板厂 MK7160FA 摄像头例程 §5.2.1 的 FEPA 图标出 `B16/B17 → F17/E17`、`B18/B19 → G17/F18`，§5.2.2 的 XDC 用 `F17` 接 `cmos1_pclk_i`。AMD `xc7k160tffg676pkg.csv` 将前一对列作 Bank 15 MRCC，后一对列作 Bank 15 SRCC。可按这两对预留时钟输入候选；例程的 `E17` 已用于摄像头时钟输出，复用前要查占用和方向。例程使用的 `LVCMOS33` 仅适用于它记录的配置，实物 VCCO、电源和连接器 pin 1 朝向要重新确认。[例程 §5.2.1–5.2.2](https://www.uisrc.com/article.php?aid=310) · [FEPA 图](https://www.uisrc.com/data/attachment/portal/202108/15/092454hmc5qzzj90jzye8c.png) · [AMD 封装表](https://www.amd.com/en/developer/resources/adaptive-socs-and-fpgas/package-pinout-files/kintex-7-package-device-pinout-files.html)
- 板卡到位后核对核心板和底板丝印、完整料号、两个 PHY 与 RJ45 顶标、FEPA 方向和供电。解包后优先取 JTAG、电源/Bank、FEPA、LAN PHY 和 RJ45/磁性器件的页，以及 PINlist/示例 XDC；逐对核对 RJ45 `1–2`、`3–6`、`4–5`、`7–8` 的线侧终端与 PHY MDI。JTAG 与 LED 心跳通过后，实测 FEPA 的 VCCO 和两路时钟候选。核实后可让 FEPA 一路收 50 MHz RMII 参考，另一路收 49.152 MHz 音频时钟，余下 I/O 接数据和同步前端。当前证据支持台架预留，实际分配需按板版确认。

## 本机与默认工程

| 检查 | 实测结果 |
| --- | --- |
| `/opt/Xilinx/2025.2/Vivado/bin/vivado -version`，Tcl `get_parts -quiet` | 本机可用 Vivado 2025.2，未加入当前 `PATH`。查到 `xc7k160tffg676-2` 与所测 Artix-7 候选。封装和速度等级最终取实物顶标。 |
| 执行 `vivado/create_project.tcl`，参数 `xc7k160tffg676-2`，然后 `synth_design -top pcm_loopback -part xc7k160tffg676-2` | 历史默认工程生成检查通过，综合零错误、零警告。设计顶层为 `pcm_loopback`、仿真顶层为 `tb_pcm_loopback`，无 XDC。 |
| 读取 `Makefile` 的 `TOP_RTL` 源文件并运行端点综合 | 旧候选器件的主从综合曾通过。2026-12-13 改为 VCU108 后，`xcvu095-ffva2104-2-e` 配 `MASTER=1`、`MASTER=0` 均通过，零错误和关键警告。发送板 `impl_1` 完成布局布线，所有可布线网络均已布通，WNS `-3.177 ns`，主要违例来自 `audio_clk` 与 `rmii_clk` 的域间路径。板级 CDC 约束尚未核实，75 个顶层 I/O 位没有封装管脚和 I/O 标准，DRC 阻止生成 bitstream。 |
| `make sim-iverilog sim-demo sim-sync sim-i2s sim-rmii sim-cdc check-vectors` | 全通过，含 `sim-rmii` 依赖的 `sim-frame` 及 19 份参考向量。 |
| `lsusb`、`lsusb -t`、Vivado `connect_hw_server`、`get_hw_targets -quiet` | `hw_server` 和 `cs_server` 可启动。此时 USB 未出现可识别的板卡/JTAG 下载器，硬件目标为空。安装目录有 AMD、Digilent、FTDI 的 cable rules，系统规则及普通用户访问待连接实物后核查。 |

RTL 仿真、VCU108 目标器件综合和发送工程布局布线已验证。上电后先比对插拔前后的 `lsusb`，再在硬件管理器逐块确认扫描链和器件。下载前至少要有匹配板版的电源/JTAG、时钟、复位和 LED 管脚证据及可用 XDC。分线链路还需要板级顶层、已核实的时钟与 CDC 约束、封装引脚和 I/O 电平约束，完成时序修正及 DRC 后才能生成 bitstream 并观察实际接口。

## 外置 RMII 分线方案的 I/O 预算

用户已购带晶振 PCM1808 模块 2 块、PCM5102A 模块 2 块和 LAN8720 模块 2 块。计划每板各接一块 LAN8720 与 PCM5102A，首轮主端接 PCM1808 作模拟输入和时基，第二块 PCM1808 留作备件，待从端采样时钟同步方案确定后再用。实际模块针序和时钟网络须按到货实物确认。各端的 LAN8720 与本地 FPGA RMII MAC 按模块时钟模式配置 REF_CLK，两端以太网链路时钟可独立。PCM5102A 支持无 SCK 的 BCK-PLL 三线工作模式，但要核对 breakout 的 SCK 接法及启动时序。[TI PCM5102A 数据手册](https://www.ti.com/lit/ds/symlink/pcm5102a.pdf#page=25) · [Microchip LAN8720A](https://www.microchip.com/en-us/product/LAN8720A)

一块外置 PHY 供一端使用，两块板各自从已核实的扩展口引出 RMII，以外置模块的 RJ45 直连数据。同步差分收发与时钟恢复另走独立前端，分线台架通过后再验收同线。设备选择和采购由规划端负责。

| FPGA 侧（每端） | 数量 | 用途 |
| --- | ---: | --- |
| `tx_en`、`txd[1:0]` 输出，`crs_dv`、`rxd[1:0]` 输入 | 6 | 两位 RMII 收发。 |
| `rmii_clk` 输入 | 1 | 优先预留能走全局时钟资源的脚。连续 50 MHz 参考必须由同一源供 PHY 和 FPGA；模块若要求时钟输入，单独核对驱动方向与 FPGA 内部同源时钟连接。 |
| `rx_er` 输入 | 1 | 现有 RTL 的接收错误输入。没有引出时可仅在早期顶层拉低跑正常帧，并在测试记录中标明未覆盖 PHY 报错。 |
| `MDC` 输出、`MDIO` 双向、`nRST` 输出 | 3 | 管理两根，供读 PHY ID、确认 100 Mb/s 全双工与调试。若由 FPGA 控制硬复位再预留一根。 |

每端以 **11 根逻辑线**预留完整 RMII 与 PHY 管理、硬复位，另备供电和地。PHY 可自复位且无 `RX_ER` 的模块，保留 `MDC/MDIO` 时为 **9 根**。同步另外预留 `sync_in`、`sync_out`、一路发送使能和一路 `audio_clk`，需要将外置 PLL 锁定回传时再留一根；若两组 A/B 分别接入 FPGA，按实际前端为每组预留 RX/TX/OE。Codec 和调试 GPIO 另算。模块逻辑电平和 FPGA Bank VCCO 要按实测及手册匹配。

- **可采购的模块例子。** [Waveshare LAN8720 ETH Board](https://www.waveshare.com/lan8720-eth-board.htm) 有厂商目录和 [经销商商品页](https://www.robotshop.com/products/waveshare-lan8720-eth-board)。厂商 [原理图第 1 页](https://www.waveshare.com/w/upload/0/08/LAN8720-ETH-Board-Schematic.pdf) 的 P2 为 `5 MDC`、`6 MDIO`、`7 CRS_DV`、`8 R_RXCLK`、`9 RXD1`、`10 RXD0`、`11 TXD0`、`12 TX_EN`、`14 TXD1`，`1/2 VCC`、`3/4 GND`；`13` 未标接信号，`RXER` 和 `nRST` 未引到 P2。时钟图上 `R11/R12` 分别可把 P2 的时钟网接到 PHY `REFCLKO` 或板上 `CLK50`，由到货板的版本、实装和示波器确认哪一路供钟。此模块符合 9 线分线初测的接口预算。
- **完整接口对照。** [Microchip EVB8720 原理图第 2 页](https://ww1.microchip.com/downloads/aemDocuments/documents/OTH/ProductDocuments/BoardDesignFiles/EVB8720EvaluationBoardSchematic.pdf#page=2) 可对照 `RXER` 与 RMII 接头。最终选用方案需明确 `RX_ER`、复位、50 MHz 方向和 100BASE-TX 全双工配置，并在正常帧外验证 RX 错误反馈。时钟模式参考 [LAN8720A 数据手册第 29–30 页，§3.7.4](https://ww1.microchip.com/downloads/en/DeviceDoc/00002165B.pdf#page=29)。

两块原板如要复用板载铜口完成同线验收，仍需各自的同版原理图和实物连线证据。100BASE-TX 的数据用 `1–2`、`3–6` 两对，另两对在千兆模式也属于数据通路。采用外置 PHY 与同步前端的同线方案应在最终前端上核实线侧分配、磁性器件和终端。[通用 MDI 对照，Microchip 表 4-1，第 22 页](https://ww1.microchip.com/downloads/en/DeviceDoc/KSZ9896C-Data-Sheet-DS00002390C.pdf#page=22) · [AES50 物理层说明](https://aes.org/project-status/aes50-r/)

## 回复（Claude, 2026-12-14，VCU108 接口核实与 D6）

依据 UG1066 v1.2.2（第 66–67、80–81 页）和本机 Vivado 2025.2 查询：
- **Pmod J52/J53 连接器侧为 3.3 V。** 两个 Pmod 各 8 根 I/O，经 TXS0108E 自动方向电平转换器（U41、U42）接 FPGA。J52 的 FPGA 侧为 1.8 V（Bank 66/67），J53 为 1.2 V（Bank 70）。按具体模块核对供电、逻辑电平、信号方向及 50 MHz RMII 时钟质量后再确定线束。
- **16 个 Pmod 管脚都不是全局时钟脚**（Vivado `IS_GLOBAL_CLK=0`）。RMII 50 MHz 和 PCM1808 MCK 从 Pmod 进入时，需要 `CLOCK_DEDICATED_ROUTE FALSE`。TXS0108E 推挽的最高数据率在 100 Mb/s 量级，50 MHz RMII 时钟接近其上限，上板第一项要测时钟和数据眼图。
- **板 A 的 Pmod 管脚预算**：RMII 7 根（不接 MDIO 时）+ PCM1808 4 根（MCK 入、BCK 出、LRCK 出、DOUT 入）+ 同步前端 3 根 = 14 根，不超过 16 根。
- **板载 PHY 是 SGMII-to-Cu 模式**，支持 10/100/1000。板载 RJ45 的四对线全部接千兆磁性器件和 PHY，没有空闲线对可走 AES50 同步，所以板载口最多只能用于分线台架的数据通路。
- Vivado 2025.2 自带的 `gig_ethernet_pcs_pma:17.0`（1G/2.5G PCS/PMA or SGMII）不需要许可证，可作为 Pmod 上 RMII 不可靠时的后备方案。后备方案只替换 `rmii_tx`/`rmii_rx` 这一层，AES50 端点核心不变。

D6 已登记在 decisions.md，SPEC 的 CLK-02、timing.md 时钟表和 architecture.md 时钟树已按 D6 更新。
