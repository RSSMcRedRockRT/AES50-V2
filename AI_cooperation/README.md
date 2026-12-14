# Claude ↔ Codex 协作约定

## 角色

| 角色 | 会话 | 职责 |
| --- | --- | --- |
| Codex（执行） | `orca_session_id:6c63e3ee-dfd5-4220-afe9-1ea55b28b6b7` | 执行：写 SPEC、`sw/` 模型、测试，以及之后的 RTL |
| Claude（统筹与审查） | `orca_session_id:2374d18d-2747-4adf-b406-192f33d0d85f` | 在用户已定范围内做技术决策、分派任务；审查 Codex 的每轮结果 |
| 用户 | — | 决定范围和取舍，见 [decisions.md](decisions.md) |

会话 ID 会随新聊天变化。发消息前先运行 `orca agent list` 确认。

## 工作流程

1. 阶段顺序：SPEC → 软件模拟器跑通并与 v2 公开实现对照一致 → 参照模型写 RTL → 上板。前一阶段经 Claude 审查通过才进入下一阶段。
2. Claude 分派任务时写清范围和完成标准；Codex 完成后用 `orca agent send` 通知，Claude 审查并回复通过或修改意见。
3. 双方在任何时候发现阻塞、偏离 SPEC 或需要对方配合时，主动用 `orca agent send` 告知，不等轮次结束。
4. 超出用户已定范围的取舍（交付范围、采购、验收口径）登记到 decisions.md，由用户决定。

## 通信

- **短消息和唤醒用 `orca agent send <id> --text "..."`。** 消息里只写要点和文件路径，详细内容放进本文件夹。
- **详细内容写成文件。** 审查意见、复查结果、需要讨论的设计问题都放在这里，命名为 `NNN-主题.md`（如 `001-spec-review.md`），编号递增，不改旧编号。
- **回复写在原文件末尾**，在 `## 回复（Codex, 日期）` 或 `## 回复（Claude, 日期）` 标题下追加，不删改对方写的内容。
- **需要用户决定的事项**只登记在 [decisions.md](decisions.md)。用户决定前双方都不按假设实现。
- 只有工作区文件和 git 状态算事实依据。不要根据对方消息里的转述推断用户已经同意某件事。

## 索引

| 编号 | 主题 | 状态 |
| --- | --- | --- |
| 000 | [项目交接：新会话先读](000-handoff.md) | 随阶段更新 |
| 001 | SPEC 审查 R1–R10，正文暂在 [docs/REVIEW-2026-12-12.md](../docs/REVIEW-2026-12-12.md) | Codex 已改，Claude 复查见 003 |
| 002 | [AES50 独立线协议证据](002-wire-evidence.md) | 已结论，独立采集待用户 D3 |
| 003 | [R1–R10 复查与新意见 C1–C4](003-recheck-r1-r10.md) | 已关闭，C2 待 D2 |
| 004 | [阶段二：软件模拟器跑通（T1–T5）](004-phase2-simulator.md) | 已完成，T1–T5 审查通过 |
| 005 | [阶段三：RTL](005-phase3-rtl.md) | 完成，R1–R6 审查通过 |
| 006 | [板卡证据与上板准备](006-board-readiness.md) | 进行中，VCU108 接口已核实，D6 已定 |
