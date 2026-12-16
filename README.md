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
| [歌曲演示](docs/music-demo.md) | 歌曲文件转换、片上播放构建、双板下载与整首歌曲试听 |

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

暂定 VCU108 为发送板（主端，`xcvu095-ffva2104-2-e`），Avnet UltraZed-EV 为接收板（从端，`xczu7ev-fbvb900-1-e`）。两端均双向收发。套件标识为 `AES-ZU7EV-1-SK-G Rev 1.0`，按 Avnet 商用 SOM 配置使用 `-1-e` 器件等级。JTAG 已识别到 `xczu7` 与 `arm_dap`。下列命令生成或更新工程，并构建 12.288 MHz MCK 配置的比特流。

~~~bash
vivado -mode batch -source vivado/create_board_project.tcl -tclargs tx xcvu095-ffva2104-2-e build
vivado -mode batch -source vivado/create_board_project.tcl -tclargs rx xczu7ev-fbvb900-1-e build
~~~

当前 VCU108 工程使用板载 M88E1111/SGMII RJ45，UltraZed 使用 PL Pmod 上的一块 LAN8720/RMII。SGMII PCS/PMA 与 RMII↔GMII 桥接已实现，GMII 节拍跟随链路协商速率。`make sim-sgmii-serial` 检查实际 AMD PCS 的串行协商和双向长帧，`make sim-top-sgmii` 检查桥接后的双向 PCM。方案、构建报告与引脚见[上板准备](docs/board-readiness.md)及[板级引脚表](docs/board-pinout.md)。
