# VCU108 与 UltraZed-EV 布线后检查

适用于 AES50-V2 的 CRC-8、FEC 和时序优化版。以下区分 Vivado 2025.2 布线结果与双板实测，不代表与商用 AES50 设备兼容。

## 保留的本地产物

| 板卡 | 目录 | 配套文件 |
| --- | --- | --- |
| VCU108，DDR4 + SGMII | `build/timing-opt/artifacts/vcu108-ddr-v2/` | `vcu108_sgmii_aes50_top.bit`、`song.ltx` |
| Avnet UltraZed-EV，LAN8720 + FIFO + ILA | `build/timing-opt/rx_guard_rebuild/` | `rx.bit`、`rx.ltx` |

两目录下均保留时序、资源、CDC、DRC 和总线偏斜报告。接收端另见 `frame_paths.rpt` 和 `hierarchy.rpt`。镜像和探针必须同次构建配套使用。`build` 为本地生成目录，不随 Git 克隆分发；默认 `demo.sh` 使用另行归档的稳定版镜像。

## 结果与待办

两板均完成综合、布局布线和位流生成。默认启用完整 FEC；DAC 数据在音频时钟下降沿暂存，接收端的载荷区间判定已寄存化。

接收板 WNS +3.662 ns、WHS +0.011 ns、WPWS +0.500 ns；帧接收局部建立余量 +13.422 ns。复位计数在音频域内更新，ILA 计数通过 Gray 编码同步。CDC 报告无关键项；仍有 FIFO 相关的 CDC-6、CDC-15 和总线偏斜方法学警告。优化版时序摘要未报 partial input delay。

接收板全板 4562 LUT、7215 FF、12 BRAM，其中 `frame_rx` 为 1175 LUT、1521 FF，非 FEC 单独增量。

VCU108 WNS +0.061 ns、WHS +0.030 ns、WPWS +0.022 ns，所有已指定的时序约束通过，但余量仍小。AMD SGMII PCS IP 内仍有 CDC-1 和 CDC-13 各一项，不应通过全局 false path 隐去。

- MDIO 的 302 ns 最大输入延时按 [Microchip LAN8720A 数据手册](https://ww1.microchip.com/downloads/aemDocuments/documents/OTH/ProductDocuments/DataSheets/8720a.pdf) 的 300 ns 最大输出有效时间加 2 ns 双向连线预算；980 ns 数据路径上限对应 1 us 控制器采样窗口扣除 20 ns 采样提前量。实板布线后应复核外部走线预算。
- `CDC-6` 和 `CDC-15` 仍需按 Vivado FIFO 推断报告确认其为预期结构。接收板 methodology 还报告一项 `TIMING-38`，因为 Gray 总线偏斜约束同时覆盖音频域和 RMII 域。包头诊断和纠错计数未直接接入现有 ILA。
- JTAG 加载两板成功，DDR 逐块写入回读一致。短片段实测回绕，接收端约 1.73 秒内 13840 个新增帧全部通过，无新增拒收、溢出、缺块或失锁；用户试听未发现失真。整曲载入并确认播放位置以约每秒 48000 个立体声采样对推进，未单独记录整曲回绕。长时间稳定性、重锁和实板误码恢复仍待验证。

## 重建

`.xpr` 工程树和实现运行目录均保留，Vivado 可直接打开。需要重跑接收板实现时，在项目根目录运行以下命令。VCU108 运行使用 `Performance_ExplorePostRoutePhysOpt` 策略。

```bash
V=/opt/Xilinx/2025.2/Vivado/bin/vivado
mkdir -p build
export AES50_BUILD_DIR=build/timing-opt
"$V" -mode batch -nojournal -log build/rx.log -source vivado/rx_signoff.tcl
AES50_IMPL_STRATEGY=Performance_ExplorePostRoutePhysOpt "$V" -mode batch -nojournal -log build/tx.log -source vivado/create_board_project.tcl -tclargs tx xcvu095-ffva2104-2-e build 12.288 --ddr
```

工程位于 `build/timing-opt/rx_guard_rebuild/proj/local_rx.xpr` 和 `build/timing-opt/vivado/vcu108_ddr/vcu108_ddr.xpr`。以上命令不访问开发板。资源比较可运行 `vivado/compare_fec_synth.tcl`：UltraZed 器件的独立接收模块在关闭纠错和行校验诊断后从 1249 LUT、1634 FF 降至 106 LUT、850 FF，包头 CRC-8 和 FCS 保留。这不是 ECP3-17 的实现结果。

## 仿真复测

`python3 -B -m unittest discover -s sw/tests`、`make check-vectors`、`make sim-rmii`、`make sim-music`。`build/sim` 保留 `header-results.csv`、`fec-results.csv` 及对应 VCD 波形。参见[包头与六组 CRC-8 向量](SPEC/header.md)和[接收纠错策略](SPEC/wire-profile.md)。
