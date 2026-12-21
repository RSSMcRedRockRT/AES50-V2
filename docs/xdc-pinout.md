# 从 RTL 端口到实物针脚

`get_ports` 选择顶层信号，`PACKAGE_PIN` 对应 FPGA 封装球位，`IOSTANDARD` 描述芯片焊球侧电气标准。排针号来自板卡原理图。以下方向均相对所在 FPGA，P/N 成对按表中顺序对应。[板卡依据](schematics/README.md)

## VCU108 发送端

[主 XDC](../vivado/vcu108_sgmii_aes50.xdc) · [DDR 参考时钟](../vivado/song_memory.xdc) · [顶层](../rtl/vcu108_sgmii_aes50_top.sv)

| 端口 | 封装脚 | 方向 | 物理去向与功能 |
| --- | --- | --- | --- |
| `dac_bclk` | BC14 | 出 | J52-1 本地 BCK |
| `sync_out` | BC13 | 出 | J52-2 → JA7 |
| `dac_lrck` | BA10 | 出 | J52-3 本地 LRCK |
| `sync_in` | BF7 | 入 | J52-4 ← JA4 |
| `dac_sd` | AW16 | 出 | J52-5 本地 DAC DIN |
| `adc_sd` | BB16 | 入 | J52-7 ← ADC DATA |
| `audio_ref_p/n` | G22 / G21 | 入 | 板内 SYSCLK2 300 MHz，DIFF_SSTL12 |
| `mclk_out` | BC16 | 出 | J52-8 → UltraZed JB9，12.288 MHz，禁止并接外部时钟输出 |
| `clk625_phy_p/n` | AT22 / AU22 | 入 | 板载 PHY 侧 625 MHz 差分时钟，LVDS_25 |
| `sgmii_rx_p/n` | AR24 / AT24 | 入 | PHY 到 FPGA，DIFF_HSTL_I_18 |
| `sgmii_tx_p/n` | AR23 / AR22 | 出 | FPGA 到 PHY，DIFF_HSTL_I_18 |
| `phy_reset_n` | AU21 | 出 | 板载 PHY 低有效复位，歌曲顶层驱动高 |
| `status[0]` | AT32 | 出 | GPIO LED0，SGMII 时钟锁定 |
| `status[1]` | AV34 | 出 | GPIO LED1，`sgmii_status[0]` |
| `status[2]` | AY30 | 出 | GPIO LED2，`sgmii_status[1]` |
| `status[3]` | BB32 | 出 | GPIO LED3，`sgmii_status[7]` |
| `sys_clk_p/n` | G31 / F31 | 入 | 板内 DDR 300 MHz 参考，LVDS |

J52 信号与 PHY 复位为 LVCMOS18，LED 为 LVCMOS12。J52-6 在本顶层未分配。J52 经 U41 电平转换，移植时需按新板的 VCCO 和外设电平重新选型。`dram_*` 数据、选通、地址和控制走 PCB 内部，由[板卡接口配置](../vivado/song_memory.tcl) 的 `ddr4_sdram_c1_062` 和 DDR4 IP 生成约束。更换内存时重选器件、位宽、时钟与板卡预设，用实现后的 `report_io` 核对每根 DDR 管脚。

## UltraZed-EV 载板 PL Pmod

[引脚约束](../vivado/ultrazed_aes50.xdc) · [冻结接收顶层](../bench/v2-local-clock-20261221/diag.sv)。表内均为 LVCMOS33。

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
| `mclk_in` | E17 | 入 | JB9 ← MCK 12.288 MHz，仅供 ILA 观察 |
| `rmii_tx_en` | D17 | 出 | JB10 → TX-EN，发送使能 |

JA10 空闲。TX 数据和使能设 FAST，音频、同步和 MDC 设 SLOW。时钟与数据延迟需随走线重新评估。冻结镜像的调试时钟另见[接收时钟约束](../bench/bench-audio-20261219-v1/clock.xdc)。

## 冻结镜像额外使用的板内信号

| 镜像与端口 | 封装脚 | 方向 | 物理连接与约束 |
| --- | --- | --- | --- |
| UltraZed `user_sys_clk_p/n` | AC8 / AC7 | 入 | 载板 300 MHz 差分系统时钟，LVDS，供调试逻辑使用 |
| VCU108 诊断 `sysclk_p/n` | G31 / F31 | 入 | 板内参考时钟，诊断 XDC 指定 DIFF_SSTL12，歌曲镜像使用前述 LVDS |
| VCU108 诊断 `phy_reset_n` | AU21 | 出 | M88E1111 复位，LVCMOS18 |
| VCU108 诊断 `mdc` | AV21 | 出 | 板内 PHY 管理时钟，LVCMOS18 |
| VCU108 诊断 `mdio` | AV24 | 双向 | 板内 PHY 管理数据，LVCMOS18，上拉 |

[PHY 诊断 XDC](../bench/bench-audio-20261219-v1/phy_diag.xdc) 单独生效。这里的 MDC、MDIO 走 VCU108 板内线路，UltraZed JA8、JA9 管理另一端的 LAN8720。换板时按新板原理图确认差分输入标准。

## 移植顺序

1. 确认新板 FPGA 型号、可用 PL 连接器、PHY 接口和 DDR 型号。把每行扩成“逻辑端口 → 新板网络名 → 封装脚 → Bank/VCCO → 排针 → 外设”。从新板原理图沿网络追到连接器，核实收发方向、P/N 极性及上拉。
2. 为发送端差分参考、接收端 300 MHz 板内参考 AC8/AC7 和 REFCLK 选择时钟输入脚。发送端 BC16 用 ODDRE1 转发 MCK。按新时钟重新算 MMCM 和 `create_clock`。检查[发送时序](../vivado/vcu108_sgmii_aes50_timing.xdc)与[接收时序](../vivado/ultrazed_aes50_timing.xdc)的输入输出延迟。DDR 校准异步例外仅指向首级同步触发器。
3. 修改[构建入口](../vivado/create_board_project.tcl)的器件、顶层、IP 和 XDC 选择。若新板使用 RGMII，需实现对应接口和时钟适配。保留音频帧格式及 FIFO 顺序。冻结 RX 镜像绑定原器件，新板需集成冻结接收逻辑并重新实现。
4. 实现后在 Vivado Tcl 执行 `report_io`、`report_drc`、`report_cdc`、`report_timing_summary`，核对端口覆盖、时钟域和时序。更新加载器的 JTAG 目标及器件筛选，再依次验证时钟、PHY、短曲、整曲回绕。
