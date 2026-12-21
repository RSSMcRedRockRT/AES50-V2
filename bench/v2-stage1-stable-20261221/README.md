# V2 第一阶段三线稳定版 · 2026-12-21

VCU108 从 DDR4 发送《My Sunset》，UltraZed-EV 通过 LAN8720 收帧并驱动 PCM5102A。板间使用 Cat5e、J52-2 → JA7、JA4 → J52-4、J52-10 ↔ JA11。J52-8 和 JB9 均留空。详见[接线表](../../docs/board-pinout.md)。

接收端采用本地音频时钟。锁定并识别同步标记后，从端根据跟踪的相位产生回送信号。同步超时阈值为 128 个音频时钟周期，约 2.60 µs。持续中断会触发重新锁定。`drive.xdc` 设置接收端 DAC 和回送引脚的驱动强度，并下拉闲置的 JB9。

拔掉 MCK 后实板采集 68 次，首末间隔 373 秒。播放启动一次，时钟失锁、同步解锁、拒收、溢出、缺块、短帧计数均为零。发送位置从 15,636,094 回到 30,417，确认跨过曲尾。试听确认播放连续，偶发停顿消失。发送端 PCS 的 CDC-1 和 CDC-13 仍需复核。

## 恢复并播放

在仓库根目录使用 Vivado 2025.2。恢复脚本校验两端共四个文件。不同版本的同名文件需先移至别处。歌曲 PCM 按[上电手册](../../docs/howtouse.md)准备，断电后重新加载。

```bash
export PATH="/opt/Xilinx/2025.2/Vivado/bin:$PATH"
bash bench/v2-stage1-stable-20261221/restore.sh
vivado -mode batch -source bench/v2-stage1-stable-20261221/capture.tcl -tclargs load 0
vivado -mode batch -source vivado/load_song.tcl -tclargs build/full/song.pcm
```

接收端线缆序列号为 `210251AAC120`，发送端为 `210308A62363`。更换线缆时核对脚本中的目标。只有 LED0 亮时按上电手册复位 PHY，再加载歌曲。

## 读取运行状态

```bash
vivado -mode batch -source bench/v2-stage1-stable-20261221/status.tcl
vivado -mode batch -source bench/v2-stage1-stable-20261221/capture.tcl -tclargs observe 5 check
```

长曲位置每秒约前进 48,000 对。`build/rx_guard/check*.csv` 中 `losses` 为本地时钟失锁次数。`observed_history` 从高到低每 16 位记录收帧、通过、拒收、溢出、采样、全零采样、缺块、复位、同步解锁、启动、短帧。计数可回绕。

## 从源码构建

```bash
vivado -mode batch -source bench/v2-stage1-stable-20261221/build.tcl
vivado -mode batch -source vivado/create_board_project.tcl -tclargs tx xcvu095-ffva2104-2-e build 12.288 --ddr
```

接收端重建到 `build/rx_guard_rebuild/`，复用同一提交下 `bench/bench-audio-20261219-v1/` 的核心、PHY 管理和约束。构建后核对布线时序，使用 Hardware Manager 加载新生成的 `.bit` 和 `.ltx`。`capture.tcl load` 校验并加载归档镜像。发送端构建会更新默认 DDR 镜像目录。

## 同步容错仿真

在仓库根目录用 Icarus Verilog 检查锁定、同步标记、短时中断、持续断线和重新捕获。

```bash
mkdir -p build
iverilog -g2012 -s check -o build/check_sync bench/v2-stage1-stable-20261221/{sync,check}.sv
vvp build/check_sync
```
