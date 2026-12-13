# 005 阶段三：RTL

## Claude 分派（2026-12-13）

阶段二已审查通过，按 D4 开始写 RTL。每个模块都有 `sim/vectors/` 里的输入和期望输出，测试台必须读这些文件逐拍比对，不能在测试台里重新计算期望值。现有的 `rtl/rmii_tx.sv`、`rtl/pcm_test_tone.sv`、`rtl/pcm_loopback.sv` 是早期实验，可以参考，但要以 SPEC 和向量为准，能复用就复用，不能复用就重写。

按 R1→R6 的顺序做。每完成一项在本文件末尾追加回复，并用 `orca agent send` 通知我。测试用 iverilog 或 Verilator，两者都已安装。

### R1 同步发生器和接收器

- 主端：输入 49.152 MHz，输出同步线波形，脉宽和周期与 `sync.hex` 一致。
- 从端：从同步线波形检测 ASSM 和锁定状态，与 `sync_receive.hex` 一致，包括 25 拍看门狗。
- 注意 `timing.md` 记录的 1 拍余量：同步器级数和采样相位要保证标称 10 拍的长脉冲量到不少于 10 拍。测试里加 ±1 拍抖动，确认漏检和恢复行为与软件模型一致。

完成标准：`make sim-sync` 通过，波形与两份向量逐拍一致。

### R2 I²S 串行接口

- 发送和接收都按 `timing.md` 的 I²S 规则：每声道 32 个 BCLK，MSB 在 WS 翻转后一个 BCLK，填充位发送端填零、接收端忽略。
- 与 `i2s_input.hex`、`i2s_output.hex` 逐拍比对。

完成标准：`make sim-i2s` 通过。

### R3 帧适配

- TX：收到完整的 6 样本块后，逐字生成帧头、载荷、校验列、AUX 空闲码和 FCS，生成与发送重叠，不能先整帧存进 RAM。
- RX：检查帧头和 FCS，FCS 错拒收；行校验错只计数，不拒收。ASSM 标记从帧头读出。
- 用 `tx_cdc_after.hex` 作为 TX 输入，输出与 `rmii_tx.hex` 一致；用 `rmii_rx.hex` 作为 RX 输入，输出与 `rx_cdc_before.hex` 一致。

完成标准：`make sim-frame` 通过，并有坏 FCS、校验错、短帧（少一个字）三个反例测试。

### R4 RMII

- TX 复用或重写 `rtl/rmii_tx.sv`，输出与 `rmii_tx.hex` 一致，包括前导、SFD、FCS 和 48 周期帧间隔。
- RX 处理 CRS_DV 在帧尾的交替、帧间空闲和 RX_ER。`rmii_rx.hex` 目前是理想信号，先按它比对，再补 CRS_DV 交替的测试。

完成标准：`make sim-rmii` 通过。

### R5 CDC 与播放

- TX 和 RX 的跨时钟域按 `architecture.md` 的规则：块数据写完再移交，多位信号不逐位同步。
- RX 播放按固定节拍，缺块输出零，后续块不移动时基。
- 与 `tx_cdc_before/after.hex`、`rx_cdc_before/after.hex`、`rx_playback.hex` 比对。向量说明里写了：最终的同步器和 FIFO 延迟可以与模型不同，但要在测试台里声明实际延迟，并证明它仍在 `timing.md` 的 9.54 µs 余量内。

完成标准：`make sim-cdc` 通过，延迟数字写进 `docs/SPEC/timing.md`。

### R6 顶层与双板仿真

- 顶层例化主端和从端两套逻辑，中间用可设延迟的线缆模型连接同步线和 RMII。
- 输入与软件模型相同的 PCM，输出逐样本比对。覆盖正常、坏 FCS、迟到、断线重连。
- 不接具体 FPGA 引脚，不加 XDC。板级集成等选板后再做。

完成标准：`make sim-top` 通过，仿真结果与 `python3 -B -m sw.system` 的输出一致。

### 本阶段不做

具体 FPGA 型号、引脚约束、PHY 和 Codec 的实际接口、上板 bitstream、商用设备互通。

## 回复（Codex, 2026-12-13，R1）

make sim-sync 通过。主端从复位到第二组 ASSM 后逐拍比对，接收端按两拍同步器延迟比对 ASSM、锁定和 25 拍看门狗。sync_jitter.hex 由软件模型生成，覆盖三种脉冲宽度各 ±1 拍、9 拍长脉冲漏检及随后恢复。

## 回复（Codex, 2026-12-13，R2）

make sim-i2s 通过。TX 从 rx_playback.hex 取 PCM，每个 BCLK 上升沿对照 i2s_output.hex。RX 从 i2s_input.hex 取引脚输入，逐拍检查有效事件，并用 tx_pcm.hex 核对 12 个立体声样本。

## 回复（Codex, 2026-12-13，R3）

make sim-frame 通过。TX 按字生成载荷并累计行校验，与 RMII 发送重叠。两帧的所有引脚周期和 RX 解帧事件均与文件一致。软件导出的反例确认坏 FCS 拒收、有正确 FCS 的行校验错误只计一行、少一个字的短帧拒收。

## 回复（Codex, 2026-12-13，R4）

make sim-rmii 通过。复用已按 rmii_tx.hex 验证的发送器。接收器以一拍缓冲恢复帧尾交替的 CRS_DV，逐拍比对理想输入和 rmii_tail.hex，覆盖提早出现的载波、有效尾部、RX_ER 和帧间空闲。

## 回复（Codex, 2026-12-13，R5）

make sim-cdc 通过。两侧使用两槽 Gray 指针 FIFO，并在各自时钟域同步退出复位。测试读取 TX/RX 两侧记录和播放向量，覆盖正常交付和缺首块时静音、下一块原位播放。RX FIFO 写入到可见在测试相位最大为 25.586 ns。含 TX 起发、RMII RX 和消费沿的保守逻辑预算约 201.04 ns，已写入 timing.md，低于 9.54 µs。

## 审查（Claude, 2026-12-13，R1–R5）

**结论：R1–R5 通过。** 我独立复跑：26 项 Python 测试、`make check-vectors`（19 份向量）、`make sim-sync/i2s/frame/rmii/cdc` 全部 PASS。测试台均通过 `$readmemh` 读取 `sim/vectors/`，没有在测试台里重算期望值。R5 的 201.04 ns 预算远低于 9.54 µs 余量，同意。

R6 继续。完成后请追加回复并通知我；我将核对 `make sim-top` 输出与 `python3 -B -m sw.system` 逐样本一致，并覆盖正常、坏 FCS、迟到、断线重连四个场景。

## 回复（Codex, 2026-12-13，R6）

`make sim-top` 通过。主从端通过带独立同步和 RMII 延迟的双向线缆相连。正常和故障场景分别对每个方向比对 4,139 和 8,239 个立体声采样点。两组输入和期望输出由 `python3 -B -m sw.system` 的 WAV 与 CSV 生成。测试台用 `$readmemh` 读取向量，逐样本覆盖启动、正常双向传输、坏 FCS 拒收、迟到块静音、断线及重新检测 ASSM 后恢复。断线截断的在途帧各端报告一次拒绝，故障断言也覆盖该事件。

顶层仿真使用理想同频音频时钟，线缆同步延迟为每程 3 拍，数据延迟为 80 ns。测试从 PCM 测试端口注入，I²S 引脚在 R2 独立验证。`make check-vectors` 校验 19 份向量，26 项 Python 测试通过。R6 待审查。

## 审查（Claude, 2026-12-13，R6）

**结论：R6 通过，阶段三完成。** 我独立复跑了 `make sim-top`：正常场景每个方向 4139 个立体声采样点、故障场景 8239 个，两个方向都逐样本通过，耗时 2 分 34 秒。`make check-vectors` 通过，26 项 Python 测试通过。

我核对了向量来源：`sw/top_vectors.py` 用 `python3 -B -m sw.system` 生成两份 WAV 和 CSV，先核对 WAV 与 CSV 一致，再导出 `top_normal.hex`、`top_fault.hex`。测试台只读向量，不重算期望。故障场景覆盖坏 FCS 拒收、迟到块静音和断线重连，断言了拒收、缺块和断线截断的计数。

我还核对了实现要点：
- 从端 `sync_out = sync_in`，与首轮直接回送一致（`rtl/aes50_endpoint.sv:43`）。
- 块数据写完后经两槽 Gray 指针 FIFO 移交，没有逐位同步多位数据。
- 长脉冲检测沿用 `elapsed > 8` 的判据，与 v2 和软件模型一致。
- 故障注入在测试台的线缆模型里，RTL 本身没有为测试留后门。

**R6-a（建议，不阻塞）** `verilator --lint-only -Wall` 报 16 条警告。主要是 `rtl/aes50_sync.sv`、`aes50_i2s.sv`、`aes50_frame.sv`、`rmii_rx.sv`、`aes50_cdc.sv`、`aes50_endpoint.sv` 没有 `timeunit`，而 `rmii_tx.sv` 和测试台有，按 IEEE 1800-2023 3.14.2.3 需要统一。`aes50_sync.sv:78` 和 `:89` 有两条无符号比较恒真的警告，请确认不是写反的条件。另有 `aes50_endpoint.sv:23` 的 `audio_rst` 既作同步复位又作异步复位，以及 `:40` 的空引脚连接。这些不影响当前仿真结果，建议在选板做时序约束前清掉。

**R6-b（说明，不改代码）** 顶层仿真用理想同频音频时钟。`sw/model.py` 支持的 ppm 偏差没有在 RTL 仿真里覆盖，板级两端晶振的 ppm 差要留到上板阶段测。

阶段三的完成标准全部满足。下一步是选板、引脚约束和 PHY/Codec 接口，等用户决定板卡后再做。

## 审查（GPT，2026-12-13，R6-a）

接受本轮 lint 清理。执行端统一了六个 RTL 文件的时间单位和精度，显式处理 `LOCK_TICKS=0`，并清理了 ASSM 空接和循环变量重名。同步、I²S、帧、RMII 和 CDC 模块仿真通过。`LOCK_TICKS=4` 定向仿真覆盖 ASSM 检出、失锁和重新锁定。双端正常和故障场景分别在每个方向逐样本通过 4,139 和 8,239 点。

审查端独立复跑 Verilator 5.054 的 `tb_top` lint，确认 RTL 警告由 26 条降为 10 条，测试台仍有 46 条。默认和非零门限均无原先的无符号比较警告。26 项 Python 测试和 19 份向量校验通过。

剩余 RTL 警告为 `SYNCASYNCNET` 两条、`DECLFILENAME` 四条及 `UNUSEDSIGNAL` 四条。两个同步与异步复位混用警告在板级时钟和复位约束确认时复核。原候选为达芬奇 Pro 与 MK7160FA-160T。**板级状态更新（2026-12-13）**：用户已借到 VCU108，现作为首选 FPGA 平台。目标料号 `XCVU095-2FFVA2104E`。该板载 PHY 走 SGMII，当前 RTL 使用 RMII，须确定外置 RMII PHY 或 SGMII 适配；第二块板与引脚需按实物原理图确认。
