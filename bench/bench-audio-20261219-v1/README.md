# VCU108 → Cat5e → LAN8720 → UltraZed → PCM5102A

2026-12-19，Vivado 2025.2。实板试听确认音乐连续清晰，咔嗒声消失。共享 12.288 MHz MCK，VCU108 J52-10 与 UltraZed JA11 共地。发送端循环播放 10 秒片段。

本目录保存实际使用的接收端源码和压缩后的实板文件。`stable.sv` 首次配置 PHY 后轮询状态，`endpoint.sv` 按 FIFO 顺序播放通过校验的帧，输出幅度 1/16。此模式绕过严格时隙和标记检查。采样期间有一次复位并恢复，缺帧、拒收和溢出计数均为零。长期稳定性及严格帧对齐待验证。

在新检出的仓库根目录执行 `bash bench/bench-audio-20261219-v1/restore.sh` 解压并校验四个文件。脚本会覆盖同名构建文件。`SHA256SUMS` 最后一项对应本机保存的含音乐发送端镜像。使用原发送端镜像时可执行 `sha256sum -c bench/bench-audio-20261219-v1/SHA256SUMS`。另选歌曲时按 docs/music-demo.md 生成 tx-music。

两板接线及供电就绪后，使用 Vivado Hardware Manager 先给 UltraZed 下载 `build/rx_history/elastic/rx.bit`，探针选同目录 `rx.ltx`。然后在仓库根目录运行下列命令，复位 VCU108 PHY 后自动加载歌曲。

```bash
vivado -mode batch -source build/rx_history/probe.tcl -tclargs "$PWD/build/artifacts/vcu108-music/vcu108_sgmii_aes50_top.bit"
```

`make.tcl` 和 `run.py` 保留原台架构建流程，依赖已有的 `build/rx_history/project/diag.xpr`。直接恢复使用上述已验证镜像。`capture.tcl` 的 load 模式依赖本机构建时序报告。接收端 176 位计数按高位到低位每 16 位依次为收帧、通过、拒收、溢出、采样、静音、缺块事件、复位、失锁、启动、短帧。
