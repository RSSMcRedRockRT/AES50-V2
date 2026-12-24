# 从 RTL 端口到实物针脚

`get_ports` 选择顶层信号，`PACKAGE_PIN` 对应 FPGA 封装球位，`IOSTANDARD` 描述芯片焊球侧电气标准。排针号来自板卡原理图。以下方向均相对所在 FPGA，P/N 成对按表中顺序对应。[板卡依据](schematics/README.md)

## 先判断移植范围

| 变化 | 最少需要核对和修改的内容 |
| --- | --- |
| 同一块板只换外接 GPIO 位置 | 端口名保持一致。选电平、方向、驱动能力和时钟能力相容的空闲脚，改对应 `PACKAGE_PIN`，重建、核对时序、按新针号接线 |
| 同型号板换了一套 JTAG | 核对两条目标序列号和器件筛选。同版同配置可复用镜像，见[启动手册](howtouse.md) |
| 换接收板，保留 LAN8720 和 PCM5102A | 优先选择有兼容 PL 电平、50 MHz 时钟输入、独立参考时钟和足够 I/O 的板。检查器件、时钟原语、调试 IP 和 JTAG |
| 换发送板 | 逐项匹配 DDR4、SGMII PCS/PMA、PHY 初始化、参考时钟和电平转换。RGMII 或 PS 专用网口需要另行适配数据路径 |

接收端在排针上实际使用 14 个信号脚，含 5 个输入、8 个输出和 1 个双向口。保留现有 `mclk_in` 观测逻辑还要分配第 15 个脚。发送板对外只接一入一出两个同步 GPIO，但当前顶层还要给本地 I²S、ADC、MCK、LED 分配合法管脚。供电、地、板内差分时钟和 JTAG 单独核对。对照[逐针接线表](board-pinout.md)做一份目标板副本，保留逻辑端口列，替换球位、排针号与对端。

## VCU108 发送端

[主 XDC](../vivado/vcu108_sgmii_aes50.xdc) · [DDR 参考时钟](../vivado/song_memory.xdc) · [顶层](../rtl/vcu108_sgmii_aes50_top.sv)

| 端口 | 封装脚 | 方向 | 物理去向与功能 |
| --- | --- | --- | --- |
| `dac_bclk` | BC14 | 出 | J52-1 本地 BCK |
| `sync_out` | BC13 | 出 | J52-2 → JA7 |
| `dac_lrck` | BA10 | 出 | J52-3 本地 LRCK |
| `sync_in` | BF7 | 入 | J52-4 ← JA4 |
| `dac_sd` | AW16 | 出 | J52-5 本地 DAC DIN |
| `adc_sd` | BB16 | 入 | J52-7，DDR 模式留空 |
| `audio_ref_p/n` | G22 / G21 | 入 | 板内 SYSCLK2 300 MHz，DIFF_SSTL12 |
| `mclk_out` | BC16 | 出 | J52-8 留空，仍输出 12.288 MHz，禁止并接外部时钟输出 |
| `clk625_phy_p/n` | AT22 / AU22 | 入 | 板载 PHY 侧 625 MHz 差分时钟，LVDS_25 |
| `sgmii_rx_p/n` | AR24 / AT24 | 入 | PHY 到 FPGA，DIFF_HSTL_I_18 |
| `sgmii_tx_p/n` | AR23 / AR22 | 出 | FPGA 到 PHY，DIFF_HSTL_I_18 |
| `phy_reset_n` | AU21 | 出 | 板载 PHY 低有效复位，歌曲顶层驱动高 |
| `status[0]` | AT32 | 出 | GPIO LED0，SGMII 时钟锁定 |
| `status[1]` | AV34 | 出 | GPIO LED1，`sgmii_status[0]` |
| `status[2]` | AY30 | 出 | GPIO LED2，`sgmii_status[1]` |
| `status[3]` | BB32 | 出 | GPIO LED3，`sgmii_status[7]` |
| `sys_clk_p/n` | G31 / F31 | 入 | 板内 DDR 300 MHz 参考，LVDS |

J52 信号与 PHY 复位为 LVCMOS18，LED 为 LVCMOS12。J52-6（AW12）在本顶层未分配。J52 经 U41 电平转换，移植时需按新板的 VCCO 和外设电平重新选型。`dram_*` 数据、选通、地址和控制走 PCB 内部，由[板卡接口配置](../vivado/song_memory.tcl) 的 `ddr4_sdram_c1_062` 和 DDR4 IP 生成约束。更换内存时重选器件、位宽、时钟与板卡预设，用实现后的 `report_io` 核对每根 DDR 管脚。

## UltraZed-EV 载板 PL Pmod

[引脚约束](../vivado/ultrazed_aes50.xdc) · [冻结接收顶层](../bench/v2-stage1-stable-20261221/diag.sv)。表内均为 LVCMOS33。

| 端口 | 封装脚 | 方向 | 排针及对端 |
| --- | --- | --- | --- |
| `dac_bclk` | B15 | 出 | JA1 → BCK |
| `dac_lrck` | A15 | 出 | JA2 → LCK |
| `dac_sd` | A17 | 出 | JA3 → DIN |
| `sync_out` | A16 | 出 | JA4 → J52-4 |
| `sync_in` | J16 | 入 | JA7 ← J52-2 |
| `mdc` | H16 | 出 | JA8 → LAN8720 MDC 管理时钟 |
| `mdio` | K15 | 双向 | JA9 ↔ MDIO 管理数据，启用上拉 |
| `rmii_refclk` | G16 | 入 | JB1 ← REFCLK 50 MHz |
| `rmii_rxd[0]` | G15 | 入 | JB2 ← RX0 |
| `rmii_rxd[1]` | E15 | 入 | JB3 ← RX1 |
| `rmii_crs_dv` | D15 | 入 | JB4 ← CRS，接收有效指示 |
| `rmii_txd[0]` | F16 | 出 | JB7 → TX0 |
| `rmii_txd[1]` | F15 | 出 | JB8 → TX1 |
| `mclk_in` | E17 | 入 | JB9 留空，内部下拉，仅供 ILA 观察 |
| `rmii_tx_en` | D17 | 出 | JB10 → TX-EN，发送使能 |

JA10（K14）空闲。TX 数据和使能设 FAST，音频、同步和 MDC 设 SLOW。时钟与数据延迟需随走线重新评估。冻结镜像的调试时钟另见[接收时钟约束](../bench/bench-audio-20261219-v1/clock.xdc)。

## 板内时钟和 PHY 诊断镜像

| 镜像与端口 | 封装脚 | 方向 | 物理连接与约束 |
| --- | --- | --- | --- |
| UltraZed `user_sys_clk_p/n` | AC8 / AC7 | 入 | 载板 300 MHz 差分系统时钟，LVDS，同时生成 49.152 MHz 音频时钟和 150 MHz ILA 时钟 |
| VCU108 诊断 `sysclk_p/n` | G31 / F31 | 入 | 板内参考时钟，诊断 XDC 指定 DIFF_SSTL12，歌曲镜像使用前述 LVDS |
| VCU108 诊断 `phy_reset_n` | AU21 | 出 | M88E1111 复位，LVCMOS18 |
| VCU108 诊断 `mdc` | AV21 | 出 | 板内 PHY 管理时钟，LVCMOS18 |
| VCU108 诊断 `mdio` | AV24 | 双向 | 板内 PHY 管理数据，LVCMOS18，上拉 |

[PHY 诊断 XDC](../bench/bench-audio-20261219-v1/phy_diag.xdc) 单独生效。这里的 MDC、MDIO 走 VCU108 板内线路，UltraZed JA8、JA9 管理另一端的 LAN8720。换板时按新板原理图确认差分输入标准。

## 只换外接针脚的例子

假设第一组 Pmod 第 3 脚损坏，拟将 DAC 数据移到空闲的第 10 脚。先按目标载板版次复核 K14 通往 JA10、Bank 为 3.3 V、具备输出能力且没有其他占用。复制接收端约束后，在副本中**替换** `dac_sd` 的原 A17 行，并让接收构建脚本读取副本。

```tcl
set_property -dict {PACKAGE_PIN K14 IOSTANDARD LVCMOS33} [get_ports dac_sd]
```

该例仅示范映射。保留 `dac_sd` 名称，原有 `SLEW SLOW` 和 `DRIVE 4` 仍按端口匹配。实现并加载新接收镜像，断电布线时将 PCM5102A DIN 从 JA3 改接 JA10。复核表可按以下格式逐线填写。

| 逻辑信号 | 方向 | 目标板网络、球位 | Bank / VCCO | 接头侧电平 | 新接头 | 对端 | 核验 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `dac_sd` | 出 | 第一组 Pmod 第 10 脚 / K14 | 查目标板 / 3.3 V | 3.3 V | JA10 | DAC DIN | 示例，待实现及试听 |
| `rmii_refclk` | 入 | 填时钟网络和球位 | 填 Bank / VCCO | 填实测或图纸值 | 填针号 | LAN8720 REFCLK | 查时钟布线和 20 ns 约束 |

## 按构建入口核对依赖

### 接收端

1. 以[稳定版 build.tcl](../bench/v2-stage1-stable-20261221/build.tcl)为模板，在独立目录保留该目录下 `diag.sv`、`endpoint.sv`、`sync.sv`、`drive.xdc` 的相对关系。改 `-part xczu7ev-fbvb900-1-e`、输出目录 `d` 和 XDC 路径。保留脚本引用的 `bench/bench-audio-20261219-v1` 依赖。通用 `rx` 工程采用另一套播放逻辑。
2. [clock.xdc](../bench/bench-audio-20261219-v1/clock.xdc) 分配 AC8/AC7 并定义 300 MHz、50 MHz 和预留 `mck`。新参考频率需同步调整 `diag.sv` 的两级 MMCM、时钟周期和调试分频。保持音频 49.152 MHz。`mclk_in` 进入 BUFG 和 ILA，虽留空仍需约束。删该端口时同时改缓冲、ILA 观测、时钟及下拉约束。
3. [主 XDC](../vivado/ultrazed_aes50.xdc) 决定 JA、JB 引脚。[drive.xdc](../bench/v2-stage1-stable-20261221/drive.xdc) 将三根 DAC 输出和回送设为 4 mA，并下拉 JB9。[RMII 时序](../vivado/ultrazed_aes50_timing.xdc) 按短线 1 ns 预算，输入最小/最大 0.4/6.0 ns，输出 −2.0/8.0 ns。换 PHY 或走线后重算。检查 [CDC](../vivado/aes50_bench_timing.xdc) 与[调试约束](../bench/bench-audio-20261219-v1/metrics.xdc)中的层次路径。
4. LAN8720 管理使用[冻结版 stable.sv](../bench/bench-audio-20261219-v1/stable.sv)。换 PHY 要检查 ID、寄存器 31、协商方式和 REFCLK 方向。维护 MDIO 的三态读回与上拉。

### 发送端

1. [create_board_project.tcl](../vivado/create_board_project.tcl) 检查 `expected_part`，发送端为 `xcvu095-ffva2104-2-e`。在移植副本中调整器件、板卡分支、输出路径和 XDC 列表。`mck_frequency.xdc` 由 Tcl 生成，改生成处。核对[顶层时序](../vivado/vcu108_sgmii_aes50_timing.xdc)及[跨域约束](../vivado/aes50_sgmii_timing.xdc)。
2. [song_memory.tcl](../vivado/song_memory.tcl) 选择 VCU108 板卡预设和 64 位 DDR4，当前器件为 MT40A256M16LY-062E。换板按原理图重新生成内存接口，核对 DQ、DQS、DM、地址、时钟和控制组。保留[地址映射](SPEC/README.md)，容量变化时同时调整播放器、加载器和 `demo.sh` 长度上限。
3. [SGMII 时钟](../rtl/vcu108_sgmii_clocking.sv) 与 625 MHz 输入和器件资源相关。原 PHY 的复位镜像另有 [phy_diag.sv](../bench/bench-audio-20261219-v1/phy_diag.sv)，更换 PHY 时按新板执行初始化。确认 PCS 与铜缆侧均达到 100 Mb/s 全双工运行条件。

## 新镜像的实现和加载

每次改 XDC 都需重新实现、生成 bit 和对应 ltx。打开已实现的设计，在 Vivado Tcl Console 执行以下检查。逐行比对 `report_io`、板卡原理图和接线表，确认每个端口只有一个球位，时钟及例外命中预期对象，处理 DRC、跨域和时序问题。

```tcl
open_run impl_1
report_io
report_clocks
check_timing
report_drc
report_cdc
report_timing_summary
```

**新板首次调试用独立镜像目录。** `demo.sh start-pick` 会恢复原台架归档并运行原板 PHY 诊断，`pick` 也会校验归档。`capture.tcl load` 固定校验原 RX 哈希。新板须先按自己的器件和电源配置完成初始化，再用 Hardware Manager 选新 RX 的 `rx.bit` 和同次 `rx.ltx`，下载后释放目标。原构建脚本默认将重建结果写入 `build/rx_guard_rebuild/`。

发送端若沿用 AXI 布局、目标和文件命名，可用下列方式指定独立镜像目录，其中须包含 `vcu108_sgmii_aes50_top.bit` 与 `song.ltx`。换器件或线缆时先在加载器副本中更新目标与文件名，再调用副本。

```bash
vivado -mode batch -source vivado/load_song.tcl -tclargs 'build/full/新歌.m4a.pcm' build/artifacts/new-tx
```

按时钟锁定、PHY 管理和链路、正反同步、短曲出声、整曲回绕的顺序完成[验收](SPEC/README.md)。确认可用后，再将演示脚本里的镜像路径、校验清单、JTAG 选择与初始化步骤指向新板版本。
