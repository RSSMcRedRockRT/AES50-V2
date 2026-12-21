# 接好线后如何播放整首歌

适用 Linux、Vivado 2025.2、VCU108 和 UltraZed-EV。断电拆掉 PCM1808 和分线器，实测时 J52-8 → JB9 仅作调试观察，拔线验证待完成。按[接线表](board-pinout.md)检查公共地、同步线、网线和 DAC。给两板、LAN8720 和 PCM5102A 供电，接好两路 USB JTAG。接收板使用本地时钟，等待网络和正向同步。

## 1. 准备环境

在仓库根目录用同一个 Bash 终端执行。换电脑时将仓库和 Vivado 路径换成实际位置。需要 FFmpeg、gzip、sha256sum 和本地歌曲。Git 仓库提供两端实测镜像。

```bash
cd /home/RSS/Projects/AES50-V2
export PATH="/opt/Xilinx/2025.2/Vivado/bin:$PATH"
command -v vivado ffmpeg gzip sha256sum
bash bench/v2-local-clock-20261221/restore.sh
```

看到四项校验均为 `OK` 再继续。恢复脚本只解压文件。下次启动若文件已经存在，可复用。

## 2. 先配置 UltraZed

打开 Vivado Hardware Manager，选择 Open Target → Auto Connect，找到 `xczu7` 系列器件。右键 Program Device，Program file 选择 `build/local_rx/rx.bit`，Probes file 选择同目录 `rx.ltx`。完成后关闭硬件目标，释放 JTAG。该镜像包含已通过试听的 FIFO 接收路径。通用 `rx` 工程与此镜像使用不同的接收逻辑。

在 Hardware Manager 里同时记下 `xcvu095` 所在的线缆序列号。当前 [load_song.tcl](../vivado/load_song.tcl) 用 `*/210308A62363` 和 `xcvu095*` 筛选发送板。使用另一根线时将脚本里的序列号改成实际值。确认本机 `hw_server` 可在 `localhost:3121` 连接，关闭占用目标的其他会话。

## 3. 检查发送镜像

```bash
image=build/artifacts/vcu108-ddr-v2
ls -lh "$image/vcu108_sgmii_aes50_top.bit" "$image/song.ltx"
```

两项齐全且来自同一次构建就跳到第 4 步。新检出仓库或修改 RTL 时，安装 VCU108 板卡定义和所需器件/IP 后运行以下命令。确认实现时序通过并且上述两个文件均已生成。

```bash
vivado -mode batch -source vivado/create_board_project.tcl -tclargs tx xcvu095-ffva2104-2-e build 12.288 --ddr
```

## 4. 准备歌曲

本机已有 `build/full/song.pcm` 时可直接执行第 5 步。换歌时把 `song` 改为实际音频路径，以下命令覆盖原 PCM。

```bash
song='music/Feint - My Sunset.mp3'
mkdir -p build/full
ffmpeg -v error -y -i "$song" -ar 48000 -ac 2 -f s32le build/full/song.pcm
wc -c build/full/song.pcm
```

转换成功且字节数大于零、能被 8 整除、最多 1,073,741,824 时继续。原始 MP3、FLAC、WAV 都要先转换。

## 5. 下载并播放

```bash
vivado -mode batch -source vivado/load_song.tcl -tclargs build/full/song.pcm
```

脚本会重新配置 VCU108，等待 DDR 校准，分块写入并读回校验，再自动开始循环。写入时静音，整曲可能需要几分钟。`Verified` 显示分块进度。末行示例如下。

```text
frames=15653824 status=90005e33 -> 90011a40
```

两次状态高位都是 `9` 且长曲位置发生变化，说明发送播放器在运行。检查两端链路，再从 PCM5102A 试听。示例曲长约 5 分 26 秒。脚本结束只检查启动，验收整曲要听到曲末再回到开头。[状态字与验收](SPEC/README.md)

换歌重复第 4、5 步。发送板断电后 DDR 内容丢失，需要再执行第 5 步。接收板断电后重做第 2 步。两板均断电时先恢复接收端。

## 常见现象

| 现象 | 检查顺序 |
| --- | --- |
| `VCU108 cable not found` | 核对目标序列号、USB 数据线、hw_server 和目标占用 |
| `Expected one JTAG AXI core` | 核对 DDR 版 bit 与 song.ltx 配对，普通片段镜像缺少这个加载端口 |
| 校准超时或回读失败 | 查板载 SYSCLK1/2、板卡型号、DDR 配置和供电，记录报错地址，再重新加载 |
| 只有 LED0 亮 | LED0 表示 SGMII 时钟锁定。核对 LAN8720 供电、JB1、JA8/9、接收镜像和网线。若板载 PHY 需要复位，见下方步骤 |
| 四灯亮且状态正常，耳机静音 | 确认音频接 UltraZed 侧 JA1/2/3，检查 DAC 共地、SCK 模式、XSMT 与模拟输出 |
| 播放断续或咔嗒声 | 核对 FIFO 接收镜像、双向同步线、J52-10 到 JA11 共地和链路是否反复掉线 |

需要复位板载 PHY 时，先运行 `bash bench/bench-audio-20261219-v1/restore.sh` 恢复 PHY 诊断文件，按[冻结台架说明](../bench/bench-audio-20261219-v1/README.md)核对目标。可用下列命令在复位后装入 DDR 镜像，再执行第 5 步写歌。

```bash
vivado -mode batch -source build/rx_history/probe.tcl -tclargs "$PWD/build/artifacts/vcu108-ddr-v2/vcu108_sgmii_aes50_top.bit"
```
