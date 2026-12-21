# V2 本地音频时钟实测版 · 2026-12-21

实板使用 VCU108 DDR4 发送端、UltraZed-EV、LAN8720 和 PCM5102A。已移除 PCM1808。试听《My Sunset》时音乐连续、清晰，无咔嗒声。接收端运行约 5 分 45 秒后的抓取显示时钟失锁、同步解锁、拒收、FIFO 溢出及缺块计数均为 0。发送位置在 4.018 秒内前进 192,865 对采样。发送端 PCS 的 CDC-1 和 CDC-13 仍需复核。

实测接线见[引脚表](../../docs/board-pinout.md)。当时 J52-8 → JB9 仍连接，仅进入 ILA 观察路径。三线复测需两板断电，拔掉这根线，保留 J52-2 → JA7、JA4 → J52-4、J52-10 ↔ JA11 和 Cat5e。重新上电后按下方步骤加载，再检查播放和计数。

## 恢复并播放

在仓库根目录使用 Vivado 2025.2。恢复脚本校验两端共四个文件。不同版本的同名文件需先移至别处。歌曲 PCM 按[上电手册](../../docs/howtouse.md)准备，断电后重新加载。

```bash
export PATH="/opt/Xilinx/2025.2/Vivado/bin:$PATH"
bash bench/v2-local-clock-20261221/restore.sh
vivado -mode batch -source bench/v2-local-clock-20261221/capture.tcl -tclargs load 0
vivado -mode batch -source vivado/load_song.tcl -tclargs build/full/song.pcm
```

接收端线缆序列号为 `210251AAC120`，发送端为 `210308A62363`。更换线缆时核对脚本中的目标。只有 LED0 亮时按上电手册复位 PHY，再加载歌曲。

## 读取运行状态

```bash
vivado -mode batch -source bench/v2-local-clock-20261221/status.tcl
vivado -mode batch -source bench/v2-local-clock-20261221/capture.tcl -tclargs observe 5 check
```

长曲位置每秒约前进 48,000 对。`build/local_rx/check*.csv` 中 `losses` 为本地时钟失锁次数。`observed_history` 从高到低每 16 位记录收帧、通过、拒收、溢出、采样、全零采样、缺块、复位、同步解锁、启动、短帧。计数可回绕。

## 从源码构建

```bash
vivado -mode batch -source bench/v2-local-clock-20261221/build.tcl
vivado -mode batch -source vivado/create_board_project.tcl -tclargs tx xcvu095-ffva2104-2-e build 12.288 --ddr
```

接收端重建到 `build/local_rx_rebuild/`，复用同一提交下 `bench/bench-audio-20261219-v1/` 的核心、PHY 管理和约束。构建后核对布线时序，使用 Hardware Manager 加载新生成的 `.bit` 和 `.ltx`。`capture.tcl load` 校验并加载归档镜像。发送端构建会更新默认 DDR 镜像目录。
