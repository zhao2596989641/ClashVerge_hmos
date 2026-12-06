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

## 2026-12-06 22:58 · 上游更新评估：累计领先 110 提交

- 目标：确认上游是否有更新，出一份可直接实施的上游跟进评估。
- 结论：
  - 上游 `origin/dev` 已到 `c6ef6771`（`v2.5.10-175`，2026-12-06）；距我方基线 `b3da333b`
    **累计 110 个提交**，其中 **35 个碰前端**；自上次核对 `8d242b57` 新增 **33 个**。
  - 新增 33 个里真正要动的只有 3 个：`cc074d89`（perf）、`186ec116`（去 foxact）、`16ef6fbc`（i18n）。
  - 用户可见变更共 **23 条**：9 条纯前端可直取、6 条需 ArkTS 配合、3 条须先修既有 bug、5 条不适用/不跟。
  - 上游仍未发新 tag（最新 `v2.5.10`）；`package.json` 版本已改 `2.6.0`。
  - mihomo 内核：上游 Changelog 写「升级至 v1.19.34」，**我们已经是 v1.19.34**，不用动。
- 关键发现（都有代码证据）：
  - `HttpPlugin.ets:56-86` **完全不读 `clientConfig.proxy`** → 首页 IP 卡片走直连，不是节点出口。
  - `MihomoBridge.ets:334` 的 `get_base_config` 返回 kebab-case，前端要 camelCase →
    `mixedPort` 恒 `undefined`，上游 `resolveIpProxy()` 的 proxyUrl 会变成 `http://127.0.0.1:undefined`。
    （已作为 BUG-201 记录，是 F16 的前置阻塞。）
  - `save_profile_file` 恒 `valid`（BUG-101）是 N1 连接规则功能的前置阻塞。
  - 上游 `use-render-list` 的「全局模式只显示 GLOBAL+当前组」**与我们主人的要求正面冲突**，保留我们的。
- 评估稿：[docs/UPSTREAM-ASSESSMENT-2026-12-06.md](../UPSTREAM-ASSESSMENT-2026-12-06.md)（642 行）
  - 含：完整 23 条用户可见变更清单、每条「跟/不跟」、ArkTS 侧实现方案（含 HarmonyOS 官方 API 依据）、
    冲突预测（3 个高危文件）、分批实施建议（3 批）、7 个待核验问题。
- 改动：新增评估稿；更新 `UPSTREAM.md` 基线与 delta；`TASKS.md` 新增 `UP-000`（完成）/`UP-001`（待 bugfix 核验）。
- 验证：上游 `git fetch` + `rev-list --count` + `diff --stat` 实测；`plugin-http` 的 Proxy 类型读的是本地
  `node_modules/@tauri-apps/plugin-http@2.8.3/dist-js/index.d.ts`；HarmonyOS 能力结论查了 MCP 文档
  （`web-cookie-and-data-storage-mgmt`、`js-apis-http`、`js-apis-net-connection`）。
- 未做 / 阻塞：**没有动任何业务代码**。等 Bug 修复对话核验 7 个问题 → 主人拍板策略 → 再实施。
- 交接：Bug 修复对话按 `UPSTREAM-ASSESSMENT-2026-12-06.md` §8 逐条核验；
  重点 Q3b（`/configs` 的 authentication 是否只有用户名）、Q4（`@ohos.net.http` 的 `maxLimit`）、
  Q2（plugin-http 2.10.0 协议是否变）。
