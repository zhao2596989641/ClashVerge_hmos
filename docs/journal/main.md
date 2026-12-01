# 主对话日志

## 2026-12-01 17:35 · 建立文档骨架 + 推送 3 个本地提交

- 目标：让下一个对话只读文档就能接手；同时把本地领先的 3 个提交推到两个远端，防止换机/对话丢失。
- 结论：
  - 文档层从「4 篇技术文档」扩展为「技术文档 + 协作文档 + 逐轮日志」。
  - 新建 `docs/README.md`（导航）、`STATUS.md`（现状）、`WORKFLOW.md`（规约）、`TASKS.md`（任务板）、
    `KNOWN-ISSUES.md`（已知问题）、`ENV.md`（环境/构建/推送）、`LESSONS.md`（经验）、`UPSTREAM.md`（上游手册）、
    `journal/`（本目录）。
  - 主人 2026-12-01 调整优先级：**先文档，再 Bug 清零，最后上游跟进**；上游同步暂停。
- 改动：
  - 文档：`docs/README.md`、`docs/STATUS.md`、`docs/WORKFLOW.md`、`docs/TASKS.md`、
    `docs/KNOWN-ISSUES.md`、`docs/ENV.md`、`docs/LESSONS.md`、`docs/UPSTREAM.md`、`docs/journal/*`。
  - 代码：无。
  - 提交：`docs(status): ...`（本轮单独提交）。
- 验证：
  - 3 个既有提交已推送并活查：GitHub / GitCode 的 `refs/heads/main` 曾均为 `5fabf0c` ✅。
  - 本轮文档提交 `9f8450e`，推送后活查两个远端均为 `9f8450e` ✅。
  - 构建未重跑（本轮只改文档）。
- 未做 / 阻塞：
  - `KNOWN-ISSUES.md` 里部分条目标「待核实」，等 Bug 修复对话逐项确认。
  - `PORTING.md` §2.2 的 2 处过时清单已在本轮修正（`DOC-003` 完成）。
- 交接：
  - Bug 修复对话从 `STATUS.md` → `WORKFLOW.md` → `TASKS.md` → `KNOWN-ISSUES.md` 开始；
  - 上游对话保持暂停，等 Bug 清零后再启动。