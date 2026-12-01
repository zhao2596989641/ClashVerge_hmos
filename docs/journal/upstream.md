# 上游跟进对话日志

## 2026-12-01 17:35 · 暂停上游，转文档与待命

- 目标：记录主人对阶段的调整，避免下一轮误启动 rebase。
- 结论：**上游同步暂停**。顺序改为：文档 → Bug 修复对话全面验证/清零 → 上游跟进。
  期间 Bug 修复对话遇到顽疾，本对话协助，但不主动抢跑。
- 改动：无代码；更新 `STATUS.md` / `UPSTREAM.md` / `TASKS.md`。
- 验证：不涉及。
- 未做 / 阻塞：`UP-001`（重跑 24 文件补丁到 `8d242b57`）等 Bug 清零后再做。
- 交接：Bug 修复对话优先；本对话保持待命。

## 2026-11-29 18:10 · 熟悉项目 + 核对上游现状（补记）

- 目标：接手「上游跟进」角色，先熟悉项目，不改代码。
- 结论：
  - 项目是 Clash Verge Rev → HarmonyOS PC 的移植：ArkWeb 跑上游 React，ArkTS 做 Tauri 桥，
    mihomo 1.19.34 跑独立 native 子进程，TUN 由 VpnExtension 建隧道后经 `SCM_RIGHTS` 递 fd。
  - 前端基线 `b3da333b`（`v2.5.10-65`）；上游 `origin/dev` 已到 `8d242b57`（`v2.5.10-142`），
    领先 77 个提交，其中 29 个碰前端 `src/`。
  - 上游 `dev` 发生过 force-push，`1dba31c6` 已不是当前 dev 的祖先；旧 SHA 不能当基线。
  - 最新 release tag 仍是 `v2.5.10`；mihomo 最新 tag 仍是 `v1.19.34` → 内核无需升级。
  - 2026-11-26 试跑：24 文件补丁 21 干净 / 3 冲突（`system-info-card.tsx`、`setting-system.tsx`、
    `use-render-list.ts`）；试跑后净增 12 个提交，前端仅 2 个且都是应用内更新 UI（本项目不适用）。
- 改动：无代码；只更新参考 clone 的 `origin/dev` 引用（`resources/git/clash-verge-rev`，不入库）。
- 验证：`git ls-remote` 活查；`git rev-list --count` 核对 77 / 29；`git describe` 核对 `v2.5.10-142`。
- 未做 / 阻塞：没有重跑补丁（本轮只熟悉项目）；补丁集在 2026-11-26 后改过 `profile-item.tsx` /
  `profile-more.tsx`，预计会新增冲突，需重跑确认。
- 交接：下一轮先出「干净 / 冲突 / 需 ArkTS 适配」三类清单，再和主人定同步策略。