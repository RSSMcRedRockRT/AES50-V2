# AES50 V2 双板音频台架

V2 的目标是让两端独立供电，板间只接一根 Cat5e。计划用两对双绞线传输 100BASE-TX 音频数据，另两对通过专用差分前端传输正向和回送同步信号，在接收侧恢复音频时钟。

**[V2 本地时钟实测版](bench/v2-local-clock-20261221/README.md)**。断电拆下 PCM1808 和一分二线。两板各自产生音频时钟，使用正向同步、回送和共地。试听时 J52-8 → JB9 仍连接，接收端仅用它做调试观察。三线接法待断电拔线后复测。J52-8 是输出，禁止并接外部时钟源。

VCU108 从 DDR4 循环读取 48 kHz 立体声，经 Cat5e 和 LAN8720 送到 UltraZed-EV，由 PCM5102A 输出模拟音频。使用 V2 发送镜像和 `v2-local-clock-20261221` 的本地时钟 FIFO 接收镜像。V1 发送镜像需要外部 MCK，无法驱动新接线。

[接线表](docs/board-pinout.md) · [上电播放](docs/howtouse.md) · [系统架构](docs/architecture.md) · [设计规格书](docs/SPEC/README.md) · [XDC 移植](docs/xdc-pinout.md) · [文档目录](docs/README.md)

`rtl/` 保存硬件逻辑，`vivado/` 保存构建与约束，`bench/` 保存冻结台架，`sw/` 和 `sim/` 提供参考模型与仿真。歌曲由本机准备。协议互通范围见[候选线帧](docs/SPEC/wire-profile.md)。

## 快速换歌并播放

两板已能播放时，保持供电和 VCU108 的 USB JTAG 连接。把新歌（MP3、FLAC 或 WAV）放入 `music/`，改好 `song` 里的文件名，在 Bash 中复制执行整段。若 UltraZed 刚断过电，先按下方第 2 步恢复接收端。

```bash
(
  set -e
  cd /home/RSS/Projects/AES50-V2
  song='music/我的新歌.mp3'
  mkdir -p build/full
  ffmpeg -v error -y -i "$song" -ar 48000 -ac 2 -f s32le build/full/song.pcm
  /opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -source vivado/load_song.tcl -tclargs build/full/song.pcm
)
```

转换会覆盖本机 `song.pcm`。加载时暂时静音，看到 `Verified` 请继续等待。末尾出现 `frames=… status=9… -> 9…` 后，新歌会从头自动循环播放，戴上接在 PCM5102A 输出端的耳机即可试听。

## 快速上板演示

**两板刚上电，电脑已有发送镜像和歌曲**，按下面三步操作。若 UltraZed 已加载 FIFO 接收镜像并一直通电，完成第 1 步后直接到第 3 步。首次克隆或缺少文件时，先看下方的[首次准备](#首次准备)。

**上电前**按[接线表](docs/board-pinout.md)核对 J52-8 → JB9、J52-2 → JA7、JA4 → J52-4 和 J52-10 ↔ JA11。Cat5e 从 VCU108 接到 LAN8720 的 RJ45。给两板、LAN8720 和 PCM5102A 供电，连接两路 USB JTAG。

### 1. 检查演示文件

在同一个 Bash 终端执行。以下为原台架路径，其他电脑按实际安装位置修改。

```bash
cd /home/RSS/Projects/AES50-V2
export PATH="/opt/Xilinx/2025.2/Vivado/bin:$PATH"
command -v vivado
bash bench/v2-local-clock-20261221/restore.sh
ls -lh build/artifacts/vcu108-ddr-v2/{vcu108_sgmii_aes50_top.bit,song.ltx} build/full/song.pcm
```

确认 Vivado 路径和三个文件均已列出。`.bit` 与 `.ltx` 应来自同一次构建。缺文件时先按下方说明补齐。

### 2. 先给 UltraZed 下载接收镜像

看到上一步四项 `OK` 后，在 Vivado Hardware Manager 选择 **Open Target → Auto Connect**，右键 UltraZed 的 `xczu7` 系列器件，选择 **Program Device**。恢复脚本只负责解压与校验，下载需要在这里完成。

| 字段 | 选择文件 |
| --- | --- |
| Program file | `build/local_rx/rx.bit` |
| Probes file | `build/local_rx/rx.ltx` |

点击 **Program**，等待成功。核对 VCU108 的 `xcvu095` 所在线缆序列号，随后关闭硬件目标以释放 JTAG。原台架使用 `210308A62363`。若序列号不同，将 [load_song.tcl](vivado/load_song.tcl) 中 `get_hw_targets` 的 `*/210308A62363` 改为实际目标。

### 3. 加载 VCU108 并试听

```bash
vivado -mode batch -source vivado/load_song.tcl -tclargs build/full/song.pcm
```

这条命令会配置发送板、校准 DDR4、写入并逐块回读歌曲。看到 `Verified` 时等待传输完成，期间静音。原台架的《My Sunset》加载成功时，末尾会出现类似输出。

```text
frames=15653824 status=90005e33 -> 90011a40
```

**成功判据**：长曲的两次状态值都以 `9` 开头，播放位置向前推进，PCM5102A 有连续音乐。示例曲约 5 分 26 秒，曲末自动回到开头。发送板断电后重做第 3 步，接收板也断电时先做第 2 步。

若只亮 LED0，先检查 LAN8720 供电、JB1 的 50 MHz REFCLK 和网线。若四灯全亮且状态正常但无声，核对 FIFO 接收镜像及 JA1、JA2、JA3 到 DAC 的 BCK、LCK、DIN。[完整上电流程与故障排查](docs/howtouse.md)

### 首次准备

首次克隆后先执行第 1 步设置路径。恢复脚本提供两端实测镜像及探针。歌曲由本机准备。

**需要重新构建发送镜像**时，使用装有 VCU108 板卡定义和对应器件支持的 Vivado 2025.2 构建一次。确认时序通过，再检查第 1 步的文件。

```bash
vivado -mode batch -source vivado/create_board_project.tcl -tclargs tx xcvu095-ffva2104-2-e build 12.288 --ddr
```

**首次准备歌曲**时，先完成第 2 步，再执行[快速换歌并播放](#快速换歌并播放)中的整段命令。转换后的 PCM 最大为 1 GiB（约 46 分 36 秒）。

## 开发与仿真

```bash
make check-vectors
make sim-top
make sim-top-sgmii
make sim-music
```

[软件参考模型](sw/README.md) · [片段实验与仿真](docs/music-demo.md)
