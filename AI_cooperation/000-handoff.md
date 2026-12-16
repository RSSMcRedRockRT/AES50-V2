# 000 项目交接（新会话从这里开始）

本文件供任一方在上下文清空后重新进入项目。读完本文件、[README.md](README.md)、[decisions.md](decisions.md) 和当前阶段的任务文件，就能接着工作。以工作区文件和 git 状态为准，本文件只是索引。

## 项目目标

公司的 AES50 FPGA 开发项目。验收方式：信号发生器产生正弦波，经 AES50 传到另一端，解码后波形无明显变形、毛刺、失真；再用 MP3 播放器放歌，经链路传输后从音箱播放，听起来没有变形。

## 用户已定的范围（decisions.md）

- **D1** 立体声，左右两路都要验证。
- **D2** 两块自研 FPGA 开发板直连：板 A 为 AES50 主端，用本地晶振产生 48 kHz 和同步线 ASSM；板 B 为从端，锁定同步线并直接回送（首轮简化，再生回送留作后续）。
- **D3** 商用设备抓包推迟。
- **D4** 软件模拟器跑通、与开源 AES50v2 对照一致后，参照模型写 RTL；商用设备互通推迟。

固定参数：48 kHz、24 bit、每帧 6 个样本、1442 字节全长帧、50 MHz RMII、1024×fs = 49.152 MHz 音频时钟、端到端固定延迟 12 个样本。

## 分工

- **Codex（执行）**：写 SPEC、`sw/` 模型、测试和 RTL。每完成一项，在任务文件末尾追加 `## 回复（Codex, 日期，项号）`，再用 `orca agent send orca_session_id:2374d18d-2747-4adf-b406-192f33d0d85f --text "..."` 通知 Claude。
- **Claude（统筹与审查）**：分派任务、审查每轮结果、做用户已定范围内的技术决策。
- **用户**：决定范围、采购、验收口径。需要用户决定的事登记到 decisions.md，双方都不按假设实现。
- 会话 ID 可能变化，发消息前先运行 `orca agent list`。

## 阶段与状态

| 阶段 | 文件 | 状态 |
| --- | --- | --- |
| 调研 | `docs/aes50-research.md` | 完成 |
| SPEC 审查 R1–R10、复查 C1–C4 | `docs/REVIEW-2026-12-12.md`、003 | 完成 |
| 线协议证据 | 002 | 已结论，商用采集按 D3 推迟 |
| 阶段二：软件模拟器 T1–T5 | 004 | 完成，Claude 审查通过 |
| **阶段三：RTL R1–R6** | **005** | **完成**，R1–R6 经 Claude 复跑审查通过 |

## 关键文件

- **SPEC**：`docs/SPEC/` 下的 requirements、architecture、timing、wire-profile、verification。
- **软件模型**：`sw/clock.py` 同步线主从；`sw/wire.py` 组帧解帧；`sw/interfaces.py` I²S、MAC、RMII；`sw/model.py` 单向通路与双向链路；`sw/system.py` 双板 WAV 模拟；`sw/vectors.py` 导出 RTL 向量；`sw/compare_v2.py` 与 v2 对照。
- **命令**：
  - `python3 -B -m unittest discover -s sw/tests`：软件测试，阶段二结束时 26 项。
  - `make vectors` / `make check-vectors`：生成或核对 `sim/vectors/`。
  - `make compare-v2 V2_SRC=... GHDL=...`：GHDL 6.1.0 和干净的 v2 检出在 `/tmp/aes50-v2.vaygn7Z8/`，只放在仓库外。
  - `make sim-sync` / `sim-i2s` / `sim-frame` / `sim-rmii`，以及 005 要求的 `sim-cdc`、`sim-top`：RTL 仿真，用 iverilog 或 Verilator。
- **RTL**：`rtl/`。`pcm_loopback.sv`、`pcm_test_tone.sv`、`rmii_tx.sv` 是早期实验，以 SPEC 和向量为准。

## 必须遵守的约定

1. RTL 测试台读取 `sim/vectors/` 逐拍比对，不在测试台里重算期望值。新的期望值由 Python 模型导出。
2. 不把 AES50v2 的 GPL 代码复制进仓库。v2 检出只放在仓库外，仓库内只放我们自己写的测试台和脚本。
3. 回复只追加在任务文件末尾，不改对方写的内容。
4. 已知风险和简化要写进 SPEC，例如 ASSM 长脉冲检测只有 1 拍余量、从端直接回送、接收端不做 FEC 纠错、v1 短帧不兼容。
5. 不 commit、不 push，除非用户要求。

## GPT 审查与规划端接手

用户指定新开的 GPT 接替 Claude 担任审查与规划端。Codex 继续负责执行。上面的 Claude 会话 ID 是历史记录，后续通信以 `orca agent list` 显示的当前会话为准。

1. 先在 `/home/RSS/Projects/AES50` 查看 `git status --short`，保留已有改动。读本文件、[decisions.md](decisions.md)、[README.md](README.md) 和 [005 末尾](005-phase3-rtl.md)，再按需查 `docs/SPEC/`。Claude 的最后一条回复见 [审查缓存](claude-r6-review-cache.md)。
2. 以阶段三已审查通过为基线。Claude 复跑 `make sim-top`，正常和故障场景分别在每个方向对照 `sw.system` 比对 4139 和 8239 点。26 项 Python 测试和 19 份向量校验通过。R6-a 的 lint 警告是非阻塞待办，R6-b 的两端 ppm 偏差留到上板测。暂定 VCU108 为发送板（主端，`xcvu095-ffva2104-2-e`），Avnet UltraZed-EV 为接收板（从端，`xczu7ev-fbvb900-1-i`）。两端均双向收发。用户提供的套件标识为 `AES-ZU7EV-1-SK-G Rev 1.0`。接收工程采用 Avnet 板卡定义的器件，核心板与底板各自的版本待核实。优先评估双端外置 RMII PHY，见 006。
3. GPT 在 `AI_cooperation/` 写任务、验收标准和审查意见，Codex 执行后在对应文件末尾追加结果。短消息用 `orca agent send <id> --text "要点和文件路径"`。用户决定板卡、采购、范围和验收口径，并记入 `decisions.md`。
4. 接手后用 Orca 发一条简短确认给执行端 `orca_session_id:6c63e3ee-dfd5-4220-afe9-1ea55b28b6b7`，附上自己的会话 ID。

## 2026-12-16 板级实现接续

用户已否决 FMC breakout 路线，并授权自主推进到线下接线。当前发送板为 VCU108 `xcvu095-ffva2104-2-e`，接收板为 UltraZed-EV `xczu7ev-fbvb900-1-e`。VCU108 使用板载 M88E1111 SGMII/RJ45，UltraZed PL Pmod 接一块 LAN8720。共用一块 PCM1808 的 MCK，独立交叉同步线和共地。两板 BCK/LRCK 输出各接本地 Codec，禁止跨板短接。当前台架供演示，单网线同步差分收发和接收时钟恢复仍属后续目标。

最新入口为 [板级准备](../docs/board-readiness.md)、[接线表](../docs/board-pinout.md) 和 [上板步骤](../docs/board-bringup.md)。两工程位于 `build/vivado/发送板/发送板.xpr`、`build/vivado/接收板/接收板.xpr`。构建脚本 `vivado/create_board_project.tcl`，易失下载脚本 `vivado/program_board.tcl`，比特流与实现报告保存在 `build/artifacts/{vcu108,ultrazed}-aes50/`。默认 MCK 12.288 MHz，24.576 MHz 需按参数重建。

本轮新增实际 AMD PCS 串行仿真与 PHY 模式伙伴，100/full 协商、双向长帧和复位重新协商已覆盖。回归另含双板正常/故障 PCM、SGMII 桥接 PCM、±200 ppm 桥接长帧、两种 MCK 和停钟复位。接收 FIFO 增加读域输出寄存器，复位请求寄存且共用域内释放，报告与日志以板级准备的最新结果为准。本轮硬件扫描返回 `No JTAG cable found`，需要用户重新接两板电源和 JTAG 才能继续实板下载。模块供电、PCM1808 模式与 LAN8720 REFCLK 设置仍待实物核对。

## 2026-12-16 歌曲加载与试听接续

用户将验收扩展为歌曲传输与听感。新增 `sw/music.py` 将 MP3/WAV/FLAC 解码为 48 kHz 双声道 24 位 PCM，截取最长 10 秒，默认头尾各 10 ms 淡变。`pcm_song_player.sv` 采用同步 BRAM ROM，经端点 `pcm_tx_tick` 仅在实际组帧采样时前进，链路重建从零开始。VCU108 顶层参数 `SONG_SAMPLES=0` 使用 ADC，正数启用片上播放。完整歌曲连续试听使用电脑模拟输出→PCM1808→VCU108→网线→UltraZed→PCM5102A→有源音箱。

`create_board_project.tcl` 第五参数为歌曲生成目录。歌曲版导出 `build/artifacts/vcu108-music/`，使用 `program_board.tcl -tclargs tx-music` 下载，接收板沿用当前比特流。10 秒合成和弦版综合、实现、bitgen 通过，WNS/WHS/WPWS +0.166/+0.031/+0.080 ns，BRAM 690/1728。保留 PCS CDC-1/13 与非 GCIO MCK PLCK-58，详情见报告。当前音源为人工生成夹具，验收歌曲等待用户提供，听感和双板完整歌曲链路待实测。

`make sim-music` 覆盖播放器字序/循环/结束/复位/单字 ROM，正常运行 967 对样本经 bench core、双向桥和接收端 I2S 解码后与输入 PCM 逐位一致，恢复后再校验 487 对。独立 Python 转换测试和原有模型测试共 30 项通过。原有端点正常/故障/桥接回归、19 份参考向量、组件和 ±200 ppm 桥接检查通过。12.288 MHz 板级时钟仿真通过。歌曲模式操作入口为 `docs/music-demo.md`。

## 2026-12-16 用户歌曲构建

用户已提供 `music/Feint - My Sunset.mp3` 和同名 `.flac`。MP3 解码为 44.1 kHz 双声道约 326.12 秒。FLAC 文件当前不能识别有效采样率、声道和 PCM，因此采用 MP3。选开头 0–10 秒，转换为 480000 对 48 kHz/24 位立体声采样，头尾 10 ms 淡变。实际歌曲版已重新综合、布局布线并导出至 `build/artifacts/vcu108-music/`，该目录的 `song.json`、`reference.wav` 和 `release.json` 绑定本次歌曲内容和比特流。接收板使用 `ultrazed-aes50` 版本。

新增 `python3 -B -m sim.music_regression --song build/music`，支持歌曲开头静音，直接检查播放 PCM 的固定延迟并从 I2S 捕获样本。完整 ROM 加速播放两轮共 960007 对核对通过，开头 4096 对通过 bench core/桥接/I2S 逐位比较，断线恢复后再核对 4096 对。完整歌曲的现场听感待两板及模块物理连接。当前主机 USB 列表没有开发板调试线，歌曲版尚未实板下载。
