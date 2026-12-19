> 本文保留协议调研与历史方案。当前台架参数以[设计规格书](SPEC/README.md)为准。

# AES50 FPGA 开源实现调研与原型计划

调研日期 2026-12-12

首轮范围后来按 [当前设计规格](SPEC/README.md) 改为两块 FPGA 板直连。

## 结论

**有开源的 AES50 FPGA 收发实现。** 建议把 Markus Noll 的 **AES50v2** 作为首选评估对象。它提供 VHDL 收发逻辑、同步时钟控制、I²S/TDM 接口、仿真用例和 Efinity 参考工程。原版 AES50 仓库的 KiCad 原理图可用于核对板级电路，OpenX32 的移植记录和已知问题可用于设计互通测试。现有工程已具备 24 bit 立体声 PCM 回环和自检仿真，AES50 协议链路和板级接口待实现。[AES50v2](https://github.com/YetAnotherElectronicsChannel/AES50v2/tree/69e6cedfb2ee42e9acc48cd9a88fe3fa1bad5303) · [AES50 v1](https://github.com/YetAnotherElectronicsChannel/AES50/tree/60e772eda29255a76d9534b8647d04de1b76c80c) · [OpenX32 FPGA](https://openx32.com/FPGA/) · [本工程现状](../README.md)

老师转述的目标是走通实物链路，用信号发生器观察接收端正弦波，再用 MP3 播放器和音箱试听。建议首轮固定为 **48 kHz、24 bit PCM，验证两个音频通道**，先用一块目标板和一台已知正常的 AES50 设备逐方向验证，再做双向传输。采样率和声道数是原型建议，交付配置与失真门限由公司确认。

## 公开实现与参考资料

| 项目和版本 | 查到的实现 | 用途与局限 |
| --- | --- | --- |
| [YetAnotherElectronicsChannel/AES50v2，69e6ced](https://github.com/YetAnotherElectronicsChannel/AES50v2/tree/69e6cedfb2ee42e9acc48cd9a88fe3fa1bad5303) | VHDL 收发核，提供 44.1/48 kHz、24 bit PCM、2×2 I²S 和 48×48 TDM8 模式。采用 50 MHz RMII、音频 PLL 和 BCLK 时钟域。附参考工程及覆盖启动同步、接收恢复、坏 FCS 等场景的仿真用例。 | 首选原型候选。作者报告与 WING Rack、DL32 做过实机测试，并提供 Artix-7 的 Vivado 资源对比。目标板上的资源、时序和互通结果需实测。 |
| [YetAnotherElectronicsChannel/AES50，60e772e](https://github.com/YetAnotherElectronicsChannel/AES50/tree/60e772eda29255a76d9534b8647d04de1b76c80c) | v1 收发核、VHDL 仿真台、Efinix Trion T20 参考板、KiCad 原理图和 PCB。 | 可参考电路与协议行为。作者记录了 v1 接收侧未实现位错误纠正、从端时钟回送方式简化等偏离项。实际采用的版本需要对照标准核验。 |
| [OpenMixerProject/OpenX32，v1.0-rc2](https://github.com/OpenMixerProject/OpenX32/releases/tag/v1.0-rc2) | 面向 X32/M32 的开源固件与 FPGA 集成，提供 Lattice 和 Xilinx 平台参考。 | 可借鉴 RMII、时钟和 TDM 接法。该版发布说明列出了 WING 到 OpenX32 的接收问题。报告中的 Lattice 版 X32 Compact 约每 3–5 秒出现失真，Xilinx 版 X32 Rack 未收到音频。应按实际设备组合分别验证每个方向。[问题 #59](https://github.com/OpenMixerProject/Ticketsystem/issues/59) |

检索还找到 Christian Nöding 的 AES50_Transmitter 项目旧引用。原仓库本次核查时返回 404，代码和功能覆盖无法核验。[旧引用](https://github.com/xn--nding-jua/FPGA_Ethernet/blob/main/FPGA/eth_ram.vhd)

**许可。** v2 README 将核心声明为 GPL v3 或更新版本，并提示第三方文件可能使用各自的许可。v1 README 在 GPL 声明之外还列有其他用途须另行书面授权的措辞。若公司计划把源码或 bitstream 随产品交付，由公司确认所用版本、第三方文件及交付方式适用的条款，必要时向权利人确认授权。[v2 许可说明](https://github.com/YetAnotherElectronicsChannel/AES50v2/blob/69e6cedfb2ee42e9acc48cd9a88fe3fa1bad5303/README.md#license) · [v1 许可说明](https://github.com/YetAnotherElectronicsChannel/AES50/blob/60e772eda29255a76d9534b8647d04de1b76c80c/README.md#license) · [GNU GPL v3 正文](https://www.gnu.org/licenses/gpl-3.0.html)

## 移植条件与实施顺序

AES50 是点对点数字音频互连。音频帧走 100BASE-TX 数据路径，采样同步时钟走同一线缆的独立线对。目标板应核对 RJ45、磁性器件和 PHY 组成的数据路径，以及时钟线对、差分收发与恢复时钟电路。调试时分别观察 PHY、AES50 链路和音频同步的状态。[AES50-2020 官方预览](https://www.aes.org/publications/standards/preview.cfm?ID=45) · [AES 标准项目状态](https://aes.org/standards/standards-development/project-status/) · [v1 前端原理图](https://github.com/YetAnotherElectronicsChannel/AES50/blob/60e772eda29255a76d9534b8647d04de1b76c80c/Hardware%20Design/KiCad%20Files/AES50_FrontEnd.kicad_sch)

| 阶段 | 工作与退出条件 |
| --- | --- |
| 1. 确认板卡和对端 | 取得 FPGA 完整料号、原理图、PHY 型号及其 RMII/MII 接口、Codec 及数字音频格式、AES50 时钟前端和可借用的参考设备。明确采样率、端口号、通道路由以及谁提供时钟。若目标板缺少 AES50 时钟前端，评估参考板或转接板。 |
| 2. 验证候选 IP | 固定 v2 提交，在独立 VHDL 仿真中验证收发、启动和恢复。若沿用 Vivado，在板级顶层接入 VHDL，保留现有 SystemVerilog PCM 测试路径。核对 RMII 时序、BCLK/WCLK、复位与跨时钟域约束，确认 ADC/DAC 本地回环正常。 |
| 3. 分方向互通 | 用参考设备和目标板直连，分别验证 FPGA 发送、FPGA 接收，再验证双向。观察时钟锁定、帧错误与采样缓冲异常。使用固定配置测试冷启动和拔插重连。若交付要求两种时钟角色，再分别覆盖主端和从端。 |
| 4. 完成演示 | 测正弦波并抓取数字样本，再做 MP3 听测。保存每个方向的路由、版本、仪器设置、计数器起止值和录音或波形。 |

立体声 Codec 可先评估 v2 的 2×2 I²S 接口。PCM 透明度验证应关闭测试路径中的增益、混音和采样率转换。话放远控、AUX 数据、更高采样率和全通道压力测试按产品需求确定范围。[上板验证](howtouse.md)

## 首轮验收记录

> 信号发生器或 MP3 播放器线输出 → 发送端 ADC/Codec → AES50 TX → 线缆 → AES50 RX → 接收端 DAC/Codec → 示波器、音频分析仪或有源音箱

MP3 播放器在源端解码，音频链路传送 PCM。建议先用相同仪器和增益建立本地模拟回环基线，再测 AES50 端到端路径。[音频验收与记录模板](SPEC/README.md)

| 用例 | 做法 | 首轮判据与留档 |
| --- | --- | --- |
| 正弦波 | 1 kHz 起测，避开削波，分别验证左右声道。记录输入与输出频率、RMS 电平及波形。有音频分析仪时记录 THD+N 和测量带宽。 | 对照本地基线检查削顶、毛刺、失真和掉音。连续观察建议至少 10 分钟，保存波形并记录异常时间点。频率、电平和 THD+N 的正式容差待公司确认。 |
| 数字 PCM | 在 TX 组帧前注入带起始标记的确定性序列，从 RX 解帧后抓样。按固定时延和声道映射对齐，检查整段样本数值和顺序。 | 同格式、无音频处理的路径以零错样、零丢样、零重复为原型目标。记录样本数、异常位置及可取得的帧错误、失锁和缓冲异常计数。 |
| MP3 听测 | 固定歌曲片段和音量，用本地回环作听音参考。按每个方向核对歌曲连续性与左右声道。 | 测试段内无可闻破音、爆音、异常变音或掉音可记为听测通过，保存录音或异常时间点。 |

## 需要公司确认

- **硬件和对端。** 现有板卡及原理图、可用 Codec、参考设备型号和固件、是否要求两块自研板互连。
- **交付范围。** 采用的 AES50 标准版本、采样率、通道数、时钟角色，以及 AUX、话放控制或多机型互通需求。
- **验收口径。** 正式模拟门限、连续测试时间、线缆条件、掉线恢复判据，以及源码和 bitstream 的交付方式。

本次核查范围为公开仓库、源码目录、上游测试说明、发行记录和标准公开资料。上游实机结果来自项目作者或问题报告。本工程的 v2 仿真复跑、目标器件综合和实板互通待执行。
