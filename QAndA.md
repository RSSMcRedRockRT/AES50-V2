# AES50-V2 问答

## 1. 网口的管脚定义？时钟是怎么从 A 板传到 B 板的？

这里的 A 板指 VCU108 发送板，B 板指 UltraZed-EV 接收板。网口分成两段：VCU108 FPGA 通过板内 SGMII 连接板载 PHY；网线再从 VCU108 RJ45 接到外置 LAN8720 模块 RJ45。LAN8720 与 UltraZed FPGA 之间走 JB 排针上的 RMII。不要把 SGMII、RMII 排针信号直接跨板相连，板间网络连接只接两个 RJ45。

### 网口信号

VCU108 的 SGMII 差分信号由板内连接到板载 PHY，不需要另外飞线：

| VCU108 顶层端口 | FPGA 球位 | 方向（相对 FPGA） | 作用 |
| --- | --- | --- | --- |
| `sgmii_rx_p/n` | AR24 / AT24 | 入 | 板载 PHY 到 FPGA 的接收数据 |
| `sgmii_tx_p/n` | AR23 / AR22 | 出 | FPGA 到板载 PHY 的发送数据 |
| `clk625_phy_p/n` | AT22 / AU22 | 入 | 板载 PHY 提供的高速差分参考时钟 |
| `phy_reset_n` | AU21 | 出 | 板载 PHY 低有效复位 |

UltraZed-EV 与 LAN8720 模块之间的 RMII 和管理信号如下。方向均相对 UltraZed FPGA：

| 信号 | UltraZed 排针 / FPGA 球位 | 方向 | 连接 LAN8720 |
| --- | --- | --- | --- |
| `rmii_refclk` | JB1 / G16 | 入 | nINT/REFCLK，模块输出 50 MHz |
| `rmii_rxd[0]` | JB2 / G15 | 入 | RX0 |
| `rmii_rxd[1]` | JB3 / E15 | 入 | RX1 |
| `rmii_crs_dv` | JB4 / D15 | 入 | CRS_DV |
| `rmii_txd[0]` | JB7 / F16 | 出 | TX0 |
| `rmii_txd[1]` | JB8 / F15 | 出 | TX1 |
| `rmii_tx_en` | JB10 / D17 | 出 | TX-EN |
| `mdc` | JA8 / H16 | 出 | MDC 管理时钟 |
| `mdio` | JA9 / K15 | 双向 | MDIO 管理数据 |

### 音频时钟与同步

当前三线稳定版**没有把音频主时钟从 A 板送到 B 板**。A 板从自己的 300 MHz SYSCLK2 经 MMCM 生成 49.152 MHz 音频时钟；B 板从自己的 300 MHz 板载参考时钟经 MMCM 独立生成 49.152 MHz。音频采样和播放分别使用两端的本地时钟。

两端通过两根单端同步线对齐节拍和采样边界：

| 方向 | 信号与连接 | 用途 |
| --- | --- | --- |
| A → B | VCU108 `sync_out`，BC13 / J52-2 → UltraZed `sync_in`，J16 / JA7 | 正向同步和周期标记 |
| B → A | UltraZed `sync_out`，A16 / JA4 → VCU108 `sync_in`，BF7 / J52-4 | 回送同步，供主端跟踪 |
| 共地 | VCU108 J52-10 ↔ UltraZed JA11 | 两根单端同步线的电气参考 |

同步线的标称节拍为 3.072 MHz，正向线还编码周期标记；它们是同步脉冲，不是传送 49.152 MHz 音频时钟的时钟线。VCU108 J52-8 上的 12.288 MHz `mclk_out` 在当前接法中留空，UltraZed JB9 的 `mclk_in` 也留空。LAN8720 的 50 MHz `rmii_refclk` 只供 RMII 网络接口使用，不是 B 板的音频时钟。

详细接线见[逐针接线表](docs/board-pinout.md)，封装球位和约束见[XDC 对照表](docs/xdc-pinout.md)。

## 2. AES50 的编码和解码都是用仓库提供的程序吗？

**如果指本项目仓库，是的。** 两块板都使用 [rtl/aes50_frame.sv](rtl/aes50_frame.sv) 中的 SystemVerilog 模块。Vivado 将这些模块综合成 FPGA 硬件逻辑。以从 A 板向 B 板播放音乐为例：

| 环节 | 使用的模块 | 作用 |
| --- | --- | --- |
| [A 板发送端](rtl/aes50_endpoint.sv) | `aes50_frame_tx` | 将连续 6 对左右声道 PCM 样本按协议格式打包，生成帧头和载荷。 |
| [B 板稳定版接收端](bench/v2-stage1-stable-20261221/endpoint.sv) | `aes50_frame_rx` | 解析收到的帧，检查帧头和帧校验序列（FCS），提取 PCM 样本供后续播放。 |

**如果指上游开源仓库 `YetAnotherElectronicsChannel/AES50v2`，则没有直接使用它的 VHDL 收发核上板。** 本项目用它做[仿真对照](sw/README.md)，实际编入两板工程的是上述 SystemVerilog 模块。当前[候选帧格式](docs/SPEC/wire-profile.md)仍需独立验证，双板互通不等于已验证与商用 AES50 设备兼容。

这里的“编解码”指协议帧的打包和解析。MP3、M4A 等歌曲文件由电脑上的 [demo.sh](demo.sh) 调用 FFmpeg 解码为 PCM；LAN8720 负责以太网物理层收发，不负责解析 AES50 帧。
