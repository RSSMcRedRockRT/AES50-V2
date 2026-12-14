# AES50 FPGA 开发框架

当前提供 AES50 软件参考模型和 48 kHz、24 bit 立体声双向 RTL。主从同步、音频组帧与解帧、RMII 收发及跨时钟域传输已通过仿真。目标板集成、实物时钟恢复和模拟音频验收待上板验证。

| 路径 | 用途 |
| --- | --- |
| [rtl/](rtl/) | AES50 主从端点、同步、I²S、组帧与解帧及 RMII 收发 |
| [docs/SPEC/](docs/SPEC/README.md) | 需求、架构、时序和验证规格 |
| [sw/](sw/README.md) | 软件参考模型、参考向量和测试 |
| [sim/](sim/) | SystemVerilog 测试台与共用源文件清单 |
| [vivado/](vivado/) | 指定 FPGA 器件后生成工程 |
| [上板验证](docs/board-bringup.md) | 硬件选择、调试点与逐阶段判据 |
| [音频验收](docs/audio-acceptance.md) | 正弦波测量、MP3 听测与记录模板 |

## Linux 仿真

在仓库根目录运行任一目标。Verilator 路径需要支持 --binary 和 --timing 的版本及对应 C++ 工具链，VCS 路径需要可用的许可证。

~~~bash
make sim-verilator
make sim-vcs
~~~

仿真以 48 kHz 样点间隔计算左右声道正弦 PCM（1 kHz / 1.5 kHz），覆盖零值、满幅边界和下游暂停。测试台比对 4800 对样本的数值、声道和顺序，并检查等待期间数据稳定。仿真握手时钟与实际音频采样时钟独立。可用 make sim-iverilog 做同一套回归。

运行 `make sim-demo` 可独立检查两个演示模块。`pcm_test_tone` 需要外部提供 48 kHz 采样脉冲，输出 1 kHz、24 bit 正弦 PCM。`rmii_tx` 接收已组装的 MAC 帧字节，在 50 MHz 时钟下发送，自动加前导码、FCS 和帧间隔。测试覆盖波形样本、线序、CRC 和发送断供恢复。

`make sim-top` 运行双板正常和故障场景，对照软件模型逐样本校验双向 PCM。`make check-vectors` 核对参考向量。

## Vivado 工程

暂定 VCU108 为发送板（主端，`xcvu095-ffva2104-2-e`），Avnet UltraZed-EV 为接收板（从端，`xczu7ev-fbvb900-1-i`）。两端均双向收发。用户提供的套件标识为 `AES-ZU7EV-1-SK-G Rev 1.0`。接收工程采用 Avnet 板卡定义的器件，核心板与底板各自的版本待核实。在对应工程目录尚不存在时运行下列命令。

~~~bash
vivado -mode batch -source vivado/create_board_project.tcl -tclargs tx xcvu095-ffva2104-2-e
vivado -mode batch -source vivado/create_board_project.tcl -tclargs rx xczu7ev-fbvb900-1-i
~~~

工程生成到 `build/vivado/发送板/` 和 `build/vivado/接收板/`。综合顶层为 `aes50_endpoint`，包含 RTL、仿真测试台和逻辑时钟约束。VCU108 板载网口使用 SGMII。UltraZed-EV 板载 Marvell 88E1512 通过 RGMII 接处理器侧 MIO。现有 RMII 端点需外接 PL PHY 和同步前端。生成可下载比特流前还需完成板级顶层、引脚和电平约束及时序验证。见[板卡证据](AI_cooperation/006-board-readiness.md)。
