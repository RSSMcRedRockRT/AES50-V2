# 48 kHz 候选线帧

待标准或独立设备向量核对。当前范围为 48 kHz、24 bit PCM、全长候选帧和 AUX 空闲。每帧含六个采样时刻，每个时刻有 48 个线上的声道位置。模型按现有本地接口映射 PCM，未使用位置置零。

| 位段 | 候选布局 |
| --- | --- |
| MAC 包络 | 八字节前导与 SFD，22 字节帧头、1408 字节载荷、四字节 FCS。 |
| 帧头偏移 0–15 | v2 实例目的地址为 02:00:00:00:00:00，源地址与用户字节为零，12–14 为 88 DD 01。接收模型按协议字段匹配。 |
| 帧头偏移 16–21 | 普通帧 31 01 46 00 00 1A，ASSM 帧 31 11 46 00 00 AA。偏移 21 是对偏移 16–20 的 CRC-8。候选模型匹配两个已知结果 1A/AA，多项式和其他头部取值待核。 |
| 载荷 | 11 行，每行 32 个 32 bit 字，按行、列递增，字内低位先发。除校验和 AUX 列外，按列号分配 24 个 audio LC。 |
| audio LC | 每个 LC 为两声道。每个采样对先生成 a23、b23、a22、b22 至 a0、b0，再加六个元数据位。拆成两个 27 位段，各在末位前插两个零，共 58 位。六对后加四个零，切成 11 个 32 bit 字。模型发送元数据零，接收返回 PCM。 |
| AUX | 列 26、28 分别对应连续空闲流的偶、奇位，同一帧内贯穿各行。初始相位为 0，空闲模式为 0、九个 1、0 循环。 |
| 校验 | 列 15、23、27、29、30 的值是该列唯一为 0 的索引位对应的此前各列的 XNOR。列 31 为此前全行各列的 XNOR。FCS 错误拒收。FCS 和帧头有效时，行校验错误仅作为诊断，帧可正常交付。接收纠错及其处理顺序待验证。 |

上游 v2 测试用例描述了一种 v1 IP 短帧。零起始第 10 行缺列 31，SFD 后共 1430 字节，其中 1426 字节进入 FCS 计算，另有 4 字节 FCS。根据 D2，首轮双板演示只收发全长帧，C2 的 v1 短帧留作后续兼容项。上游测试使用自产向量。 [D2](../../AI_cooperation/decisions.md) · [v2 短帧测试](https://github.com/YetAnotherElectronicsChannel/AES50v2/blob/69e6cedfb2ee42e9acc48cd9a88fe3fa1bad5303/tb/tb_rx_v1short.vhd)

上游 issue #10 记录 v1 和 v2 的发送端填充纠错数据，接收端未实现 FEC 纠错及其计数。本模型报告行校验诊断，接收纠错仍需按标准及独立故障向量核对。[上游 FEC 问题](https://github.com/YetAnotherElectronicsChannel/AES50v2/issues/10)

公开 README 记录作者与 X32/DL32 抓包做过比对。固定提交公开树中有仿真用例，未发现相应原始商用端点抓包文件。当前软件向量可检验字段、位序、校验和样本回读。兼容证据需独立取得。[参考实现的格式说明](https://github.com/YetAnotherElectronicsChannel/AES50v2/blob/69e6cedfb2ee42e9acc48cd9a88fe3fa1bad5303/rtl/aes50_pkg.vhd) · [作者的测试说明](https://github.com/YetAnotherElectronicsChannel/AES50v2/tree/69e6cedfb2ee42e9acc48cd9a88fe3fa1bad5303)
