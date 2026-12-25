# AES50 V2 双板音频台架

把一首歌从电脑写入 VCU108 的 DDR4，两块 FPGA 就能通过 Cat5e 传输并循环播放 48 kHz 立体声。歌曲加载完成后，电脑可以退出 Vivado。

```text
电脑 ──USB JTAG──→ VCU108 ──Cat5e──→ LAN8720 ──RMII──→ UltraZed-EV ──I²S──→ PCM5102A ──→ 模拟输出
```

当前[三线稳定版](bench/v2-stage1-stable-20261221/README.md)使用两端本地时钟。除 Cat5e 外，板间还接正向同步、回送同步和公共地。后续目标是用一根 Cat5e 同时传输音频与同步。

## 快速上手

**首次接线**请断电按[逐针接线表](docs/board-pinout.md)连接。核对 J52-2 → JA7、JA4 → J52-4、J52-10 ↔ JA11。拆除 PCM1808 和 MCK 分线器，**J52-8 与 JB9 留空**。网线从 VCU108 接到外置 LAN8720。接好两路 USB JTAG，给两板和模块上电。

在 Linux 下准备 Vivado 2025.2、FFmpeg、Bash、gzip、sha256sum 和 flock。换电脑或线缆时，先核对 [Vivado 路径和 JTAG 目标](docs/howtouse.md)。

**刚上电**，将本地歌曲放入仓库根目录的 `music/`（首次可用 `mkdir -p music` 创建），在根目录执行以下两条命令。`demo.sh` 默认使用已经完成时序优化并实板验证的镜像。

```bash
bash demo.sh decode
bash demo.sh start-pick
```

输入歌曲编号并回车。脚本自动启动 `hw_server`、配置两板并写入歌曲。看到 `Verified` 后等写入结束，再从 PCM5102A 试听。断电后重新上电，已有歌单时直接执行 `bash demo.sh start-pick`。需要使用稳定归档时，在命令前加 `AES50_DEMO_PROFILE=stable`。

| 想做什么 | 在项目根目录执行 |
| --- | --- |
| 添加歌曲 | 放入 `music/` 后执行 `bash demo.sh decode`，自动跳过已解码且未更新的歌曲 |
| 查看曲目和时长 | `bash demo.sh list` |
| 播放中换歌 | `bash demo.sh pick`，输入编号并回车 |
| 查看播放进度 | `bash demo.sh status` |

支持 M4A、MP3、WAV、FLAC、AAC、OGG 和 Opus。加载期间暂时静音，完成后自动循环。[单曲转换、短片段演示与故障排查](docs/howtouse.md)

## 项目结构

```text
AES50-V2/
├── README.md       项目概览、演示步骤和文件索引
├── demo.sh         解码、选歌、配置双板和查询播放状态
├── Makefile        仿真与参考向量检查入口
├── docs/           接线、操作、架构、设计规格与原理图
├── bench/          实板验证过的镜像、配套源码和恢复工具
├── rtl/            FPGA 顶层、音频处理、同步与网络传输逻辑
├── vivado/         工程创建、引脚约束、时序约束和 JTAG 加载
├── sw/             Python 参考模型、向量生成和单元测试
├── sim/            HDL 测试台、参考向量和回归脚本
├── music/          本机放置原始歌曲的目录
└── build/          本机生成的 PCM、工程、镜像和运行日志
```

## 文档导航

| 任务 | 入口 |
| --- | --- |
| 搭建台架、播放与排障 | [接线表](docs/board-pinout.md) · [上电与换歌](docs/howtouse.md) |
| 理解数据流、时钟和模块分工 | [系统架构](docs/architecture.md) · [设计规格与验收](docs/SPEC/README.md) |
| 换板或修改引脚 | [XDC 引脚对照](docs/xdc-pinout.md) · [原理图、Master XDC 与模块照片](docs/schematics/README.md) |
| 查协议字段和互通范围 | [候选线帧与 FEC](docs/SPEC/wire-profile.md) · [包头 CRC-8](docs/SPEC/header.md) · [协议调研](docs/aes50-research.md) |
| 开发和验证 | [软件模型](sw/README.md) · [参考向量](sim/vectors/README.md) · [双板布线检查](docs/board-signoff.md) · [ROM 片段实验](docs/music-demo.md) |

## 文件索引

<details>
<summary>bench/ · 实板镜像、恢复与诊断</summary>

演示使用 [v2-stage1-stable-20261221](bench/v2-stage1-stable-20261221/README.md) 的双板镜像。稳定版仍复用下方 V1 目录中的 PHY 初始化、接收核心和约束。

[bench-audio-20261219-v1](bench/bench-audio-20261219-v1/README.md) 保存 FIFO 接收镜像和发送板 PHY 诊断工程。该目录的 `build.tcl` 构建 PHY 诊断镜像。

| 文件 | 用途 |
| --- | --- |
| `README.md`、`restore.sh`、`*SHA256SUMS` | 各版本的复现说明、解压恢复脚本和校验清单 |
| `*.bit.gz`、`*.ltx.gz` | 压缩的 FPGA 配置镜像和配套调试探针 |
| `diag.sv`、`core.sv`、`endpoint.sv` | 接收调试顶层、台架核心和 FIFO 播放端点 |
| `stable.sv`、`pcm_test_tone.sv` | LAN8720 管理与测试音源 |
| `clock.xdc`、`metrics.xdc` | 板内时钟与调试计数器的时序约束 |
| `phy_diag.sv`、`phy_diag.xdc`、`probe.tcl` | VCU108 PHY 诊断逻辑、管脚约束和初始化流程 |
| `make.tcl`、`run.py`、`capture.tcl` | 早期接收工程重建、批量采集分析和板上 ILA 采样 |
| V2 的 `build.tcl`、`sync.sv`、`status.tcl` | 重建接收镜像、实现同步逻辑、读取发送播放位置 |
| 稳定版的 `check.sv`、`drive.xdc` | 验证同步丢失与重锁，设置输出驱动强度和闲置输入下拉 |

</details>

<details>
<summary>rtl/ · 歌曲从 DDR 到音频输出经过哪些模块</summary>

| 文件 | 用途 |
| --- | --- |
| `vcu108_sgmii_aes50_top.sv` | 发送板顶层，连接播放器、时钟、网络和状态灯 |
| `vcu108_sgmii_clocking.sv` | 生成 SGMII 所需时钟和就绪信号 |
| `ultrazed_aes50_top.sv` | 通用接收顶层，实板 FIFO 版本从 `bench/` 查起 |
| `ddr_song_player.sv`、`pcm_song_player.sv` | 分别从 DDR 预取整曲、从片上 ROM 读取片段 |
| `aes50_bench_core.sv` | 管理链路复位、音源选择与端点连接 |
| `aes50_endpoint.sv` | 协调同步启动、音频组块和收发调度 |
| `aes50_sync.sv` | 生成同步脉冲并检测锁定和超时 |
| `aes50_cdc.sv` | 在不同时钟域间交接音频块并控制播放 |
| `aes50_frame.sv` | 编码、解析和校验音频帧 |
| `rmii_tx.sv`、`rmii_rx.sv` | 分别发送和接收 RMII 数据 |
| `rmii_gmii_bridge.sv` | 转换 RMII 与 GMII 的位宽和节拍 |
| `lan8720_mdio.sv` | 识别和管理外置 PHY |
| `aes50_i2s.sv` | 转换 I²S 串行数据与左右声道样本 |

</details>

<details>
<summary>vivado/ · 建工程、改引脚或加载歌曲</summary>

| 文件 | 用途 |
| --- | --- |
| `create_board_project.tcl` | 创建板级工程，选择顶层、IP 和约束，运行构建 |
| `song_memory.tcl`、`song_memory.xdc` | 分别配置 DDR4 与 AXI 系统、约束内存参考时钟及校准信号 |
| `load_song.tcl` | 配置 DDR 发送板，写入、回读并启动歌曲 |
| `program_board.tcl` | 下载通用收发镜像或 ROM 片段镜像 |
| `vcu108_sgmii_aes50.xdc`、`ultrazed_aes50.xdc` | 分别定义发送板和接收板的球位与电气标准 |
| `vcu108_sgmii_aes50_timing.xdc`、`ultrazed_aes50_timing.xdc` | 分别约束两板的时钟与外部接口时序 |
| `aes50_sgmii_timing.xdc`、`aes50_bench_timing.xdc` | 分别处理 SGMII 和台架公共逻辑的跨时钟域路径 |

</details>

<details>
<summary>sw/ 与 sim/ · 软件参考、测试台和回归</summary>

在根目录运行 `make check-vectors` 核对参考向量，`make sim-top` 检查双端链路，`make sim-top-sgmii` 检查桥接，`make sim-music` 检查片段播放。

| 文件或目录 | 用途 |
| --- | --- |
| `sw/__init__.py`、`sw/__main__.py` | Python 包入口与命令行采样轨迹输出 |
| `sw/bench.py` | 模拟 DDR 预取、接收队列和音频输出 |
| `sw/clock.py`、`sw/model.py`、`sw/system.py` | 分别模拟时钟、采样与故障、双端系统调度 |
| `sw/wire.py`、`sw/interfaces.py` | 分别处理线帧布局和 I²S、MAC、RMII 接口位序 |
| `sw/music.py`、`sim/music_regression.py` | 分别生成 ROM 片段和比对接收音频 |
| `sw/vectors.py`、`sw/top_vectors.py` | 分别生成模块级与顶层参考向量 |
| `sw/compare_v2.py`、`sim/reference/tb_v2_export.vhd` | 对照外部参考实现，后者导出 VHDL 仿真结果 |
| `sw/tests/test_*.py` | 按文件名覆盖台架、主时钟、音乐、参考模型和系统行为 |
| `sim/simulate_board_clocks.tcl`、`sim/simulate_sgmii_serial.tcl` | 分别运行板级时钟和 SGMII 串行仿真 |
| `sim/testbench/tb_*.sv` | 按同名模块或场景运行 RTL 测试，`tb_top.sv` 验证端到端链路 |
| `sim/vectors/*.hex` | 各场景的输入、预期输出和故障对照数据 |
| `.gitignore`、`.gitattributes` | 根目录的 Git 忽略规则和文本换行规范 |

</details>
