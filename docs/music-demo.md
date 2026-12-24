# 片上 ROM 片段实验与回归

整曲播放、换歌和恢复请使用[操作手册](howtouse.md)。以下命令用于复现早期片段版本。

## 准备歌曲

在项目根目录运行，文件路径替换为自己的歌曲。示例从第 30 秒截取 10 秒。

```sh
cd /home/RSS/Projects/AES50-V2
python3 -B -m sw.music '/绝对路径/歌曲.mp3' --start 30 --seconds 10 --output build/music
```

转换结果保存在 `build/music/`。

| 文件 | 用途 |
| --- | --- |
| `song.hex` | FPGA ROM 初始化内容，每个 48 位字依次包含左、右声道 |
| `reference.wav` | 转换后的数字参考音频，供电脑试听和接收结果对照 |
| `song.json` | 源文件路径、SHA256、时长、采样率、峰值和转换设置 |
| `sample_count.txt` | 实际立体声采样数量 |

MP3、FLAC、WAV 等输入由 ffmpeg 解码并重采样。默认对片段头尾各作 10 ms 淡入淡出，减少循环接缝的突变。使用 `--fade-ms 0` 可保持解码后采样字不作淡变。左右声道分别保存，接收比对的基准为 `reference.wav`。不足 10 秒的文件按实际长度构建，空音频、越界截取和大于 10 秒的请求会报错。

## 构建与写入

**仅限旧 ROM 片段实验和通用 `rx` 工程。** 当前 DDR 三线稳定版请保持 J52-8 和 JB9 留空，按[操作手册](howtouse.md)启动。只有下述通用接收工程依赖外部 MCK。复现实验时断电拆下 PCM1808 和一分二线，在[基础接线](board-pinout.md)上额外连接 J52-8 → JB9，提供 12.288 MHz。恢复稳定版前断电拆除此线。

```sh
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -source vivado/create_board_project.tcl -tclargs rx xczu7ev-fbvb900-1-e build 12.288
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal \
  -source vivado/create_board_project.tcl \
  -tclargs tx xcvu095-ffva2104-2-e build 12.288 build/music
```

发送板工程为 `build/vivado/发送板/发送板.xpr`，歌曲模式通过顶层参数 `SONG_SAMPLES` 启用，`song.hex` 随工程加入综合输入。导出的歌曲版在 `build/artifacts/vcu108-music/vcu108_sgmii_aes50_top.bit`。该目录也保存本次歌曲副本、参考 WAV 和实现报告。Vivado 同步 ROM 编码依据如下。[AMD ROM 综合说明](https://docs.amd.com/r/en-US/ug901-vivado-synthesis/ROM-HDL-Coding-Techniques)

接好模块、共用 MCK、交叉同步线和地，连接两端 RJ45，两板上电并连接 USB JTAG，然后逐条运行。

```sh
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal \
  -source vivado/program_board.tcl -tclargs rx
/opt/Xilinx/2025.2/Vivado/bin/vivado -mode batch -nolog -nojournal \
  -source vivado/program_board.tcl -tclargs tx-music
```

脚本打印 `PROGRAM_DONE` 后，等两板协商和音频同步完成，接收端音箱应循环播放片段。歌曲随比特流存入 FPGA 易失配置，断电后需要重新下载。

## 回归与实测记录

```sh
make sim-music
python3 -B -m sim.music_regression --song build/music
python3 -B -m unittest discover -s sw/tests -v
```

`sim-music` 检查播放器双声道字序、循环、单次结束、复位和单字 ROM。端到端用例经过发送板 bench core、双向 RMII/GMII 桥、接收板 bench core，再从接收端 I2S 引脚解码，生成 `build/music-test/received.wav`，与独立输入的 PCM 逐字比较。还检查断线重新同步后是否从采样零开始播放。测试台采用标称音频和 PHY 时钟，模拟 PCB 电气信号质量与音箱音质需要实物试听确认。

`--song build/music` 使用已转换的实际歌曲核对整段 ROM 两轮播放和循环边界，并将前 4096 对采样经过完整端点及桥接传输，核对数字播放和 I2S 引脚数据，断线恢复后重播同一段再次核对。该用例支持歌曲头部静音，输出 `build/music-acceptance-test/received.wav`。该接收 WAV 对应约 85 ms 的端到端测试窗口，电脑试听参考使用完整的 `build/music/reference.wav`。

验收时先在电脑播放 `reference.wav`，再播放接收端音箱输出，记录音量、片段起点和持续时间，分别核对左右声道，听是否有爆音、掉音、明显变调或破音。连续听完整首歌曲能覆盖长时间播放稳定性。可以把 PCM5102A 输出接声卡线路输入录音，以固定增益保存实际接收 WAV 作对照。

2026-12-16 已切换到用户提供的《Feint - My Sunset.mp3》，使用开头 0–10 秒、480000 对立体声采样，头尾各 10 ms 淡变。源 MP3 为 44.1 kHz 双声道、约 326.12 秒，转换后为 48 kHz/24 位双声道。用户提供的同名 `.flac` 在当前解码器中无法识别有效采样率、声道和 PCM，当前采用 MP3。

该歌曲版本可用下列命令重新生成输入，再执行本页的发送板构建命令。

```sh
python3 -B -m sw.music 'music/Feint - My Sunset.mp3' --start 0 --seconds 10 --output build/music
```

完整歌曲片段的 ROM 读取以加速消费时钟核对两轮及边界，共 960007 对立体声采样。真实音频时钟下的端到端检查覆盖开头 4096 对采样，I2S 捕获与参考逐位一致，断线恢复后再核对 4096 对。完整 10 秒的参考试听文件为 `build/artifacts/vcu108-music/reference.wav`，对应歌曲和比特流的 SHA256 保存在构建目录和 `build/artifacts/validation/bitstream-sha256.json`。整曲实测见[设计规格书](SPEC/README.md)。

本轮歌曲版布局布线满足用户设定时序约束，WNS +0.166 ns、WHS +0.031 ns、WPWS +0.080 ns。10 秒歌曲版本占用 690/1728 个 Block RAM Tile，约 39.93%。音频内容变化会影响 ROM 优化和布局，替换歌曲后需要重新检查构建报告。

DRC 保留非 GCIO MCK 输入的 PLCK-58 警告。CDC 报告保留 AMD PCS 内部 CDC-1、CDC-13 各一项严重项。基础夹具的 I2S 仿真抓取 967 对立体声 PCM 与输入逐位一致，断线恢复后另外核对 487 对样本。数字仿真结果和实际歌曲试听分别记录。
