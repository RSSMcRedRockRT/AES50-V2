# 双板音频台架文档

当前基准为 V2 三线稳定版，板间接一根 Cat5e、两根同步线和一根地线，J52-8 与 JB9 留空。第一次搭建按 [接线](board-pinout.md) → [上电与播放](howtouse.md) → [验收](SPEC/README.md) 操作。已接好线的台架直接从第二步开始。

| 想解决的问题 | 阅读入口 |
| --- | --- |
| 歌曲怎么从电脑到耳机，时钟又从哪里来 | [系统架构](architecture.md) |
| 手上的模块、板卡和连接器如何辨认 | [原理图、Master XDC 与模块照片](schematics/README.md) |
| 换板时怎样把排针换算成 FPGA 管脚 | [XDC 引脚与移植](xdc-pinout.md) |
| 数据格式、寄存器和通过条件 | [设计规格书](SPEC/README.md) |
| 帧头、载荷与校验细节 | [候选线帧](SPEC/wire-profile.md) · [协议调研](aes50-research.md) |
| 复现早期 ROM 片段和仿真（通用 RX 需要额外 MCK） | [片段实验](music-demo.md) |
