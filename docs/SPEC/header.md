# 48 kHz 候选帧包头识别

偏移从目的地址算起，不含前导和 SFD。Python 用 `parse_header(frame[8:30])` 解析带前导的线帧，调用返回对象的 `errors()` 取得错误掩码。RTL 在 `accepted` 或 `rejected` 有效时读取 `header_complete`、`header_bytes` 和 `header_errors`。偏移 0 对应 `header_bytes[175:168]`。头不完整时掩码为零，忽略头数据。头无误也可能因 SFD、长度或整帧 FCS 错误被拒，只有 `accepted` 才可交付音频。

| 错误位 | 字节偏移 | 匹配条件（十六进制） |
| --- | --- | --- |
| 0 | 0–5 | 目的地址，可选 |
| 1 | 6–11 | 源地址，可选 |
| 2 | 15 | 用户字节，可选 |
| 3 | 12–13 | EtherType `88 DD` |
| 4 | 14 | 协议字段 `01` |
| 5 | 16、18–20 | 格式 `31`，参数 `46 00 00` |
| 6 | 17 | 普通 `01` 或 ASSM `11` |
| 7 | 21 | 对实际收到的偏移 16–20 计算 CRC-8，独立于格式和标志校验 |

Python 的 `errors()` 和 `decode_frame()` 可指定 `destination`、`source`（各六字节）和 `user`（整数）。RTL 对应 `FILTER_DESTINATION`、`FILTER_SOURCE`、`FILTER_USER` 三个开关和 `DESTINATION`、`SOURCE`、`USER_BYTE` 三个匹配值。默认均不限制这三个字段。

## 候选 CRC-8

`header_crc8(header[16:21])` 接受任意五字节。多项式 `x^8 + x^2 + x + 1`（`0x07`），初值 `FF`，按偏移递增、字节内 bit 0 先输入，左移寄存器直接输出，无最终异或。Python 等价地使用 `E0` 右移，末尾反转寄存器位序。RTL 发送端仅在字节握手成功时更新，接收端在收齐每个受保护字节时更新，波形看 `header_crc`。

`sw/tests/test_header.py` 与 `sim/header_vectors.py` 固定使用上游 `aes50_pkg.vhd` 的六组参考值，不通过待测算法生成。输入为 `31 flags format 00 00`，普通和 ASSM 的 flags 分别为 `01`、`11`。

| kHz | format | 普通 CRC | ASSM CRC | 本机格式判定 |
| --- | --- | --- | --- | --- |
| 44.1 | 06 | CC | 7C | 仅报格式错误 |
| 48 | 46 | 1A | AA | 通过 |
| 96 | 56 | 4B | FB | 仅报格式错误 |

六组固定长度数据不能分别唯一确定初值与最终异或值，仍需标准原文或独立抓包确认。

## 复测

在本分支根目录运行 `make sim-frame`，含 `make sim-header`、`make sim-fec` 和发送端逐周期参考向量检查。`sim/header_vectors.py` 生成参考向量，`tb_header.sv` 穷举 65536 个 CRC 状态和输入字节组合，再对 232 帧分别执行默认和三项过滤全开的检查。对 22 字节逐位翻转后重算 FCS，另对受保护的 40 位逐位翻转并同时重算 CRC-8 和 FCS（`repaired_*`）。其中 `repaired_12` 将普通帧变为合法 ASSM 帧，其他 39 帧因字段不支持被拒。测试同时核对原始头、错误位、收拒事件、PCM 和 ASSM，拒收时音频输出应保持不变。`tb_header_fifo.sv` 进一步检查稳定版接收路径的 FIFO 拒收和恢复。

- `build/sim/header-results.csv`：逐帧对照 Python 与 RTL 的错误掩码和接收结果，`strict=1` 表示开启三项过滤。
- `build/sim/header.vcd`：接收事件、包头、错误位和音频输出波形。

自生成向量用于检查实现一致性。独立设备抓包、实板互通和其他帧格式仍待验证。
