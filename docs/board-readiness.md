# AES50 双板台架准备

当前台架使用 VCU108 (`xcvu095-ffva2104-2-e`) 作发送/主端，Avnet UltraZed-EV (`xczu7ev-fbvb900-1-e`) 作接收/从端。UltraZed 套件型号为 `AES-ZU7EV-1-SK-G Rev 1.0`。两端均含音频发送和接收逻辑。

## 当前接线方案

VCU108 使用板载 M88E1111 SGMII PHY 和 RJ45。UltraZed 的 PL Pmod 外接一块 LAN8720 模块。Cat5e 连接两个 RJ45，PCM1808 MCK 共用，音频 I²S 和双向同步按[接线表](board-pinout.md)连接。当前同步仍需独立线，方案用于台架演示。

无需 FMC breakout 或 VCU108 外接 PHY/电平转换器。VCU108 FMC 接口不参与本方案。LAN8720 收发线必须接 UltraZed Pmod，网口模块至 FPGA 的 50 MHz RMII 时钟也由模块输出。接收错误 RX_ER 未见 LAN8720 模块引脚引出，当前输入按无错误处理。

实物照片和已取得的开发板原理图存放于[原理图与模块资料](schematics/README.md)。PCM1808、PCM5102A 和 LAN8720 的商品照片不包含完整模块原理图，故模块针位、逻辑电压、供电/稳压方式、时钟跳线需收货后依据板上丝印和实物测量确认。主机上电、连接网线和 JTAG 不要求把第二块开发板搬回家。首次物理演示需两板同时上电并连至电脑进行下载与状态观察。

## 已购设备与待确认项

| 项目 | 当前状态 | 上板前核对 |
| --- | --- | --- |
| VCU108 | 已借到，用户已观察板载 LED 闪烁 | 原配电源及 USB JTAG 连接线；完整器件识别 `xcvu095` |
| UltraZed-EV | 已借到，用户已观察过 PL Pmod 自检及 ILA 音频输出 | 原配电源、绿色 USB JTAG 模块、载板 JA/JB 针脚方向 |
| PCM1808 带晶振 | 已买 2 块 | MCK 标记频率和方向、MCK/BCK/LRCK/DATA 针序、VDD33 供电额定值、MD0/MD1 模式 |
| PCM5102A | 已买 2 块 | VIN 额定值、BCK/DIN/LCK 针序、SCK/FMT/XSMT 配置、模拟输出接头 |
| LAN8720 V1142 | 已买 2 块，当前用 1 块 | 50 MHz REFCLK 针的输入/输出方向、跳线/电阻配置、VCC 额定值、针序及上电复位；模块未见独立 RX_ER 针 |
| Cat5e 与示波器 | 已有 | 短线连接两只 RJ45，示波器探头和音频输出转接线 |

模块接线前先拍每块模块正反面与排针特写。LAN8720 照片中的排针丝印包含 TX1、TX0、TX-EN、RX0、RX1、CRS、MDC、MDIO、nINT/REFCLK、GND、VCC、NC，照片不能确认 nINT/REFCLK 是否已配置为时钟输出。Pmod 电源针暂不用给模块供电，避免未知模块 VIN 接错。

当前台架不需要采购 FMC 转接板、VCU 端 PHY 或同步差分收发器。后续若恢复“单根网线传数据与 AES50 同步”的目标，需另行完成符合接口电气规范的同步收发和从端时钟恢复，再核定其器件和供电。该目标不属于当前 Cat5e 以太网分线演示。

## 构建和下载

歌曲文件加载、片上循环播放及整首歌曲试听见[歌曲演示](music-demo.md)。歌曲版发送板导出目录为 `build/artifacts/vcu108-music/`，使用 `program_board.tcl -tclargs tx-music` 下载。该版沿用接收板比特流和共用 MCK、交叉同步接线。

Vivado 工程分别位于 `build/vivado/发送板/发送板.xpr` 和 `build/vivado/接收板/接收板.xpr`。默认 MCK 为 12.288 MHz。综合和实现使用[构建脚本](../vivado/create_board_project.tcl)，生成的 `.bit` 和 Vivado 报告位于 `build/artifacts/vcu108-aes50/` 与 `build/artifacts/ultrazed-aes50/`。执行本次下载脚本只加载 FPGA 易失配置，不擦写 QSPI、eMMC 或其他 Flash。

```sh
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal -source vivado/program_board.tcl -tclargs tx
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal -source vivado/program_board.tcl -tclargs rx
```

连接对应开发板的 USB JTAG 后，每次只运行一个命令。`tx` 检查 `xcvu095`。`rx` 接受 `xczu7ev`，也接受 Vivado 显示的 `xczu7`，后者额外核对 IDCODE `00010100011100110000000010010011`。下载完成后检查 DONE 状态。2026-12-16 本轮扫描返回 `No JTAG cable found`，完整端点的下载与板间实测等待两板上电并连接 USB JTAG。

首次连接时可先运行 `vivado -mode batch -source vivado/program_board.tcl -tclargs tx` 或 `rx`。如电脑同时连接多个兼容调试线，脚本会拒绝歧义目标并打印匹配错误，需断开另一条线后重试。

## 本轮软件结果

2026-12-16 使用 Vivado 2025.2 和 Icarus Verilog 运行以下检查，原始日志保存在 `build/artifacts/validation/`。

- `make sim-sync sim-i2s sim-frame sim-rmii sim-cdc sim-demo sim-mdio` 检查同步、音频串行接口、帧校验、跨域 FIFO 和 PHY 管理。
- `make sim-sgmii-bridge` 双向核对每帧 1526 字节，覆盖标称时钟、RMII ±200 ppm、帧连续性和 RX_ER。
- `make sim-top` 对照软件模型，正常场景每方向 4139 对立体声样本，故障场景每方向 8239 对。`make sim-top-sgmii` 加入桥接后每方向 4139 对。
- `make sim-sgmii-serial` 使用实际生成的 AMD PCS/LVDS 串行收发模型及仿真 PHY，完成 100 Mb/s 全双工协商、双向每帧 1518 个前导码后字节，以及复位重新协商后重发。协商定时器采用 AMD 的 `EXAMPLE_SIMULATION=1` 加速设置。该测试检查字节传输，端点帧内容和 PCM 由上述端到端回归检查。
- `vivado/simulate_board_clocks.tcl` 覆盖 12.288、24.576 MHz 两种 MCK、两板 49.152 MHz 音频时钟、VCU108 50 MHz RMII 时钟、链路丢失和恢复、音频时钟停止时复位断言和恢复。
- `make check-vectors` 核对 19 份参考向量，Python 单元测试共 26 项。

两端综合、布局布线和 bitstream 生成均通过，所有用户设定的时序约束及 Gray 总线偏斜约束满足。最终报告来自 2026-12-16 19:16 接收板及 19:18 发送板的构建。

| 板卡 | 建立 WNS | 保持 WHS | 脉宽 WPWS | DRC | CDC 严重项 |
| --- | --- | --- | --- | --- | --- |
| VCU108 | +0.081 ns | +0.032 ns | +0.080 ns | 0 错误，PLCK-58 警告 1 项 | AMD PCS 内部 CDC-1、CDC-13 各 1 项 |
| UltraZed-EV | +4.256 ns | +0.013 ns | +9.427 ns | 0 项 | 0 项 |

两端 TNS、THS、TPWS 均为 0。实际输出文件为 `build/artifacts/vcu108-aes50/vcu108_sgmii_aes50_top.bit` 和 `build/artifacts/ultrazed-aes50/ultrazed_aes50_top.bit`，同目录保存时序、CDC、DRC、总线偏斜与 methodology 报告。比特流按 **12.288 MHz MCK** 构建，24.576 MHz 模块需要按对应参数重新构建两端。发送板建立余量 81 ps 较小，源码、时钟或约束变动后应重跑布局布线并重新检查结果。

## 时序与 CDC 审核

接收 FIFO 先在播放时钟域寄存数据，再使用槽号决定消费，消除了存储器数据直接到读指针控制的跨域路径。PHY 链路资格和端点复位请求均经寄存器输出，FIFO 与端点共用各时钟域的复位释放。FIFO 数据由同步 Gray 指针授予读侧所有权，数据在读侧消费前保持，XDC 对数据路径和 Gray 总线偏斜设定上限。CDC 报告中的 CE-controlled 数据与 Gray 多位同步仍需结合这些握手和约束审查。[AMD 复位同步说明](https://docs.amd.com/r/en-US/ug906-vivado-design-analysis/Asynchronous-Reset-Synchronizer) · [AMD CE-controlled CDC 说明](https://docs.amd.com/r/en-US/ug906-vivado-design-analysis/CE-Controlled-CDC)

VCU108 的 MCK 输入 BC16 使用非专用时钟布线，保留 `PLCK-58` 警告。SGMII 串行端口保留缺少外部 I/O delay 的 `TIMING-18`，MMCM/SERDES 时钟映射保留 `CLKC-23` 提示。时钟输出映射与 AMD 生成例程一致，SGMII 串行仿真通过，板载 PHY 电气时序和采样校准仍要实测。AMD PCS 内部 `rxclk_r` 的 CDC-1 与 gearbox 的 CDC-13 保留原报告。原厂生成例程对前者有专门 CDC waiver。gearbox 的 LUTRAM→SRL 路径在当前报告中被标为 False Path，但仍报告 CDC-13，保留该项待板测与 IP 级审查。原厂例程及生成 XDC 的证据副本保存在 `build/artifacts/validation/amd-example-evidence/`。

当前完整工程已准备到双板联调阶段，板级外部时序、时钟信号质量和模拟输出以实测验收。普通示波器上的正弦观测还需记录输入/输出幅度、频率、毛刺情况与持续运行时间，操作步骤见[音频验收](audio-acceptance.md)。

板载 PHY 链路、模块供电与 50 MHz 时钟方向、双板时钟同步及模拟音频均需要两块板实物连接后验证。先核对 PCM1808 的实际晶振与从模式配置，以及 LAN8720 的 REFCLK 输出设置，再按接线表连接。

原理图入口和照片索引见[资料目录](schematics/README.md)。
