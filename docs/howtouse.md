# V2 三线稳定版快速上手

适用 Linux、Vivado 2025.2、VCU108 和 UltraZed-EV。使用仓库内的[演示脚本](../demo.sh)和[稳定版镜像](../bench/v2-stage1-stable-20261221/README.md)。新板自制镜像按[移植与加载](xdc-pinout.md)操作。

## 1. 接好线并上电

断电按[逐针接线表](board-pinout.md)复核 J52-2 → JA7、JA4 → J52-4、J52-10 ↔ JA11。J52-8 和 JB9 留空。Cat5e 从 VCU108 接 LAN8720，确认 JB1 接模块 50 MHz 输出，PCM5102A 的 BCK、LCK、DIN 依次接 JA1、JA2、JA3。两板及模块供电，连接两路 USB JTAG。若打开过 Hardware Manager，先关闭硬件目标释放 JTAG。

## 2. 首次准备

在同一个 Bash 终端执行。换电脑时按实际安装位置设置 `VIVADO`，它指向可执行文件。脚本直接读取这个变量。

```bash
cd /home/RSS/Projects/AES50-V2
export VIVADO=/opt/Xilinx/2025.2/Vivado/bin/vivado
command -v "$VIVADO" ffmpeg gzip sha256sum flock
mkdir -p music
```

将本地歌曲放入 `music/` 顶层。支持 M4A、MP3、WAV、FLAC、AAC、OGG 和 Opus。下面两步可离线完成。

```bash
bash demo.sh decode
bash demo.sh list
```

`decode` 逐首生成 `build/full/原文件名.pcm`，保留原扩展名。已有 PCM 长度合规且源文件时间没有更新就跳过。失败时继续处理其余歌曲，最后汇总并返回非零退出码。同名替换若保留旧时间戳，或怀疑文件损坏，用 `bash demo.sh prepare 'music/新歌.m4a'` 强制重解码。歌单来自 `build/full/`，旧源文件移走后，其 PCM 仍可列出。

## 3. 冷启动并选歌

```bash
bash demo.sh start-pick
```

输入编号后回车，空回车取消。脚本校验并恢复原台架镜像，配置 UltraZed，复位 VCU108 PHY，再配置 DDR4 发送镜像、校准、写入和逐块回读。首次启动会自动恢复 PHY 诊断文件。若提示 `Existing build differs`，先核实并另存自建镜像，再恢复配套归档。

依次观察 `DONE=1`、`RESTORED_DONE=1`、`Verified`。整曲可能加载数分钟，期间静音。等命令结束，末行示例为 `frames=15653824 status=90005e33 -> 90011a40`。这里 `frames` 是立体声采样对数。长曲状态首位应为 `9` 且位置前进，从 PCM5102A 试听。任一板断电后重新执行 `start-pick`，主机保留的 PCM 可复用。

## 4. 换歌、短测和查看进度

以下命令按场景单独选用。加载期间等待当前命令结束，日志见 `build/demo-last.log`。

| 场景 | 在项目根目录执行 |
| --- | --- |
| 刚上电，先试 15 秒循环 | `bash demo.sh start 'music/新歌.m4a' 15` |
| 台架在播放，追加歌曲 | 放入 `music/` 后执行 `bash demo.sh decode`，再执行 `bash demo.sh pick` |
| 台架在播放，直接指定 PCM | `bash demo.sh change 'build/full/新歌.m4a.pcm'` |
| 台架在播放，指定原始歌曲并重新解码 | `bash demo.sh change 'music/新歌.m4a'` |
| 读取发送位置 | `bash demo.sh status`，查看 5 行 `status` 和 `position` |

`pick` 和 `change` 复用运行中的接收板，重新配置发送板。长曲位置每秒约增加 48,000，曲末回到开头。整曲验收还需听过一次循环边界。[状态位与通过条件](SPEC/README.md)

## 5. 换电脑、换线缆时核对 JTAG

使用同一对板时，先在 Vivado Hardware Manager 查看两个目标的实际序列号和器件名。也可在未连接服务器的 Vivado Tcl Console 中执行下列查询。完成后释放目标。

```tcl
open_hw_manager
connect_hw_server -url localhost:3121
foreach target [get_hw_targets] {
    open_hw_target $target
    puts "$target [get_hw_devices]"
    close_hw_target
}
close_hw_manager
```

| 角色 | 原台架筛选 | 需核对的脚本 |
| --- | --- | --- |
| 发送板 | `210308A62363`、`xcvu095*` | [写歌](../vivado/load_song.tcl)和[读状态](../bench/v2-stage1-stable-20261221/status.tcl)各有一处序列号 |
| 发送 PHY 初始化 | 自动扫描 `xcvu095*` | [probe.tcl](../bench/bench-audio-20261219-v1/probe.tcl) 由恢复脚本复制至 `build/rx_history/`。修改源脚本后需重新执行 `bash bench/bench-audio-20261219-v1/restore.sh` |
| 接收板 | `210251AAC120`、`xczu7_0`、IDCODE | [capture.tcl](../bench/v2-stage1-stable-20261221/capture.tcl) 同时检查目标和器件身份 |

## 常见现象

| 现象 | 检查顺序 |
| --- | --- |
| `VCU108 cable not found` | 核对目标序列号、USB 数据线、hw_server 和目标占用 |
| `Expected one JTAG AXI core` | 核对 DDR 版 bit 与 song.ltx 配对，普通片段镜像缺少这个加载端口 |
| 校准超时或回读失败 | 查板载 SYSCLK1/2、板卡型号、DDR 配置和供电，记录报错地址，再重新加载 |
| 只有 LED0 亮 | LED0 表示 SGMII 时钟锁定。核对 LAN8720 供电、JB1、JA8/9、接收镜像和网线。若板载 PHY 需要复位，见下方步骤 |
| 四灯亮且状态正常，耳机静音 | 确认音频接 UltraZed 侧 JA1/2/3，检查 DAC 共地、SCK 模式、XSMT 与模拟输出 |
| 播放断续或咔嗒声 | 核对 FIFO 接收镜像、双向同步线、J52-10 到 JA11 共地和链路是否反复掉线 |
| 脚本提示另一命令运行中 | 等待前一个加载或状态命令退出，再次执行 |

若仅 LED0 亮且接线已核实，使用 `bash demo.sh start-pick` 重新完成接收端配置及 PHY 初始化。四灯常亮后继续核对播放位置和实际声音。
