# RTL Reference Vectors

Run make vectors to generate and make check-vectors to compare byte for byte. Each whitespace-separated hexadecimal token is one $readmemh word. Sample, edge, and cycle indices are zero-based. The data fixtures start in a qualified session at the start of PCM slot 0, with the first TX and RX anchors at 125 µs. Block 0 carries ASSM and block 1 is ordinary. The sync fixtures use a separate time origin.

| File | Word size and clock | Stimulus and expected result | SPEC |
| --- | --- | --- | --- |
| i2s_input.hex / i2s_output.hex | 2 bits, 3.072 MHz BCLK | Bit 1 WS and bit 0 SD at rising BCLK. Start with WS high before edge 0, then drive WS low at edge 0. Input has 12 pairs and output has 24. Use TX PCM as the expected I²S decode and RX playback as the input to I²S encode. | [Codec timing][clocks], DEMO-01 |
| tx_pcm.hex / rx_playback.hex | 48 bits, 48 kHz | Left in 47:24, right in 23:0. Feed TX PCM into the block collector. With the RX block arrivals below, expect 12 silent pairs followed by the 12 input pairs. | [TX/RX timebase][assm], DATA-01, ERR-01 |
| rx_playback_missing.hex | 49 bits, 48 kHz | Same epoch and PCM layout. Withhold RX block 0. Bit 48 indicates the missing-block event and the lower bits give playback PCM. Block 1 retains its scheduled slot. | [TX/RX timebase][assm], ERR-01 |
| tx_cdc_before.hex / tx_cdc_after.hex | 321-bit event record | Expect block collection at 48 kHz slot boundaries 6 and 12. Feed those events into TX CDC. Destination timestamps are 50 MHz edges and include the model's two-cycle CDC delay and launch alignment. | [CDC][cdc], [latency][latency], WIRE-04 |
| rmii_tx.hex / rmii_rx.hex | 3 / 4 bits, 50 MHz | Use the TX CDC output as the frame adapter input. Bit 2 is TX_EN or ideal CRS_DV, bits 1:0 are the dibit, and RX_ER in bit 3 is zero. Includes preamble, SFD, FCS and idle. The zero-delay RX stimulus copies the TX pin values. | [RMII timing][clocks], [wire profile][wire], WIRE-02/03 |
| rmii_tail.hex | 8 bits, 50 MHz | Upper nibble drives RX_ER, CRS_DV and RXD. Lower nibble gives error, decoded valid and dibit one cycle later. Covers carrier before data, alternation on the FCS nibbles and RX_ER during the second frame. | [RMII timing][clocks], ERR-01 |
| rx_cdc_before.hex / rx_cdc_after.hex | 321-bit event record | Expect the decoded block on the first 50 MHz edge after the final dibit. Use it as RX CDC input. The destination timestamp is PCM availability on the shared timeline in equivalent 50 MHz cycles, using the model's two-cycle delay. Use the resulting block and availability time as playback input. | [CDC][cdc], [latency][latency], WIRE-04 |
| frame_fault_input.hex / frame_fault_result.hex | 4-bit pins and 6-bit event result, 50 MHz | Three fixed windows of 5816 cycles drive bad FCS, a parity-only error with valid FCS, and a short frame with valid FCS. Result bits are accepted [5], rejected [4], and accepted parity row count [3:0]. | [wire profile][wire], ERR-01 |
| sync.hex | 1 bit, 49.152 MHz | Master output starts one period before the first ASSM short pulse. High widths are 8, 6, 10 and 8 ticks. The short pulse at index 16 begins master sample 2048. | [Sync pulse widths][pulses], CLK-02, WIRE-01 |
| sync_receive.hex | 2 bits, 49.152 MHz | Receiver starts unlocked with zero qualification delay and input low. Drive sync.hex, then hold the input low for 25 ticks. Bit 1 is model lock status and bit 0 pulses on detection at tick 42 (anchor at tick 16). The watchdog clears lock at tick 81. | [ASSM detection][assm], [watchdog][watchdog], CLK-01, WIRE-01 |
| sync_jitter.hex | 3 bits, 49.152 MHz | Three independent 128-tick runs. Bit 2 drives sync input and bits 1:0 give the receiver status above. The first four periods have high widths shifted by −1, 0, or +1 tick. Four nominal periods follow, with the ordinary interval between ASSMs clipped. | [ASSM detection][assm], CLK-01 |
| top_normal.hex / top_fault.hex | 193 bits, 48 kHz master sample slots | Bit 192 is cable connected. The four 48-bit fields from high to low are A input, B input, A output and B output. Tick 0 starts at master reset release. Each sync traversal is delayed three audio ticks and each data traversal is delayed 80 ns. The fault run corrupts forward block 0, delays reverse block 1 by an extra 9.52 µs, and disconnects during WAV samples 30 through 41. | [TX/RX timebase][assm], DEMO-02, DATA-01, ERR-01, CLK-01 |

For all 321-bit records, bits 320:289 contain the event timestamp, bit 288 is ASSM, and bits 287:0 contain six 48-bit stereo pairs, oldest at the high end. The CDC timestamps describe the reference model's availability events. The final RTL synchronizer and FIFO delays depend on the implementation.

For the top-level cases, `sw/top_vectors.py` generates the two source WAVs and invokes `python3 -B -m sw.system` with the same data and sync delays as the testbench. It checks the receive WAVs against the CSV before exporting the complete sample trace. Run `make sim-top` to compare both RTL directions to those vectors, including startup and relock.

[clocks]: ../../docs/SPEC/timing.md#时钟与边界
[cdc]: ../../docs/SPEC/architecture.md#cdc-与复位
[latency]: ../../docs/SPEC/timing.md#带宽与延迟
[assm]: ../../docs/SPEC/timing.md#assm-与收发时基
[pulses]: ../../docs/SPEC/timing.md#同步线脉宽候选
[watchdog]: ../../docs/SPEC/timing.md#锁定与看门狗
[wire]: ../../docs/SPEC/wire-profile.md
