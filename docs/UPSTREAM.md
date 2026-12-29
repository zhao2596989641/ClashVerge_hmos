# 上游跟进手册

> 角色：本对话（`upstream`）只做上游基线同步、补丁冲突、新功能评估与回移。
> **当前状态：🔧 跟进中**（按主人 2026-12-07 指示：上游非鸿蒙硬限制能跟就跟）。
> 2026-12-07 完成批次 A+B（前端同步到 `c6ef6771`）；2026-12-29 新一轮评估见下。

## 1. 基线

| 项 | 值 | 备注 |
|---|---|---|
| 上游仓库 | `clash-verge-rev/clash-verge-rev` | 本地参考 clone 在 `resources/git/clash-verge-rev`（不入库） |
| 前端基线 | `c6ef6771` = `v2.5.10-175` | 2026-12-07 批次 A+B 同步（原 `b3da333b`，2026-11-13，`2.6.0-dev`） |
| 内核基线 | mihomo `v1.19.34` | 上游本体零改动，只新增 `bridge/` |
| 本应用版本 | `2.6.0` | `AppScope/app.json5` |
| 上游最新检查 | **2026-12-29** | `origin/dev` = `117bfb56`（2.6.1）；已发布 `v2.6.0`（`a5f58a7f`）；详见 [UPSTREAM-ASSESSMENT-2026-12-29.md](UPSTREAM-ASSESSMENT-2026-12-29.md)（上次 [2026-12-06](UPSTREAM-ASSESSMENT-2026-12-06.md)） |
| 最新 release tag | **`v2.6.0`** | `a5f58a7f`，2026-12-15 发布（`v2.6.0-rc` 同在）；`dev` 已到 2.6.1 开发中 |
| 最新 mihomo tag | `v1.19.36`（上游 v2.6.1 目标） | 我方仍是 `v1.19.34`；是否升级见评估稿 |

## 2. 上游当前领先多少

`b3da333b..origin/dev(8d242b57)`：

- **110 个提交**（截至 2026-12-06 `c6ef6771`）；
- 其中 **35 个碰前端 `src/`**，其余主要是 Rust 后端、i18n、CI、依赖升级；
- 前端 diff：140 个文件，`+4733 / -2439`；后端（Rust）89 个文件，`+3321 / -8114`。

> 2026-11-29 拉取时 `origin/dev` 发生过 **force-push**：之前试跑用的 `1dba31c6`
> 已经不是当前 dev 的祖先。**不要拿旧 SHA 当基线**，每次跟进前先 `git fetch` 再确认。

### 2.1 自 2026-11-26 试跑以来的新增

试跑时 `1dba31c6`（领先 65 个提交），现在 `8d242b57`（领先 77 个），净增 12 个。
其中碰前端的只有 2 个，且都是应用内更新 UI 相关，**本项目不适用**：

- `385022bd` refactor(updater): drop the never-matching break-change gate
- `1a92ac9c` fix(updater): unify install lifecycle across startup and dialog paths

→ 2026-11-26 的冲突结论（3 个冲突文件）**大方向仍然有效**，但当前补丁集变了，必须重跑。

## 3. 我们的前端补丁集

`webapp/` 是上游 `b3da333b` 的 vendored 副本。相对上游的差异（2026-12-01 实测）：

- **24 个修改文件**（见 [PORTING.md](PORTING.md) §2.2）；
- **2 个新增**：`src/ohos/shim.ts`、`src/services/pending-selection.ts`；
- 根配置改动：`vite.config.mts`、`package.json`、`vendor/tauri-plugin-mihomo-api/`。

> ✅ 2026-12-01 已修正 [PORTING.md](PORTING.md) §2.2：移除了已与上游一致的
> `clash-info-card.tsx` / `pages/profiles.tsx`，补上了实际有差异的 `profile-more.tsx`。
> 当前清单为 24 个文件（23 行，第 21 行含 en/zh 两份 `home.json`）。

### 3.1 补丁集不是 git 补丁序列

目前是「整文件覆盖」的 vendored 副本，没有 `format-patch` 序列。同步时只能：

1. 以新上游为底；
2. 逐个文件套我们的改动；
3. 冲突手工合并；
4. 重新构建前端 + HAP。

**建议（下一轮做）**：把 24 个文件的改动固化成 `patches/` 下的 patch 序列，
并写一个 `apply-ohos-patches.sh`，这样每次跟进可复现、可回滚。做之前先问主人。

## 4. 2026-11-26 试跑结论（对 `1dba31c6`）

把 24 文件补丁套到当时的上游最新：

- **21 个文件干净应用**；
- **3 个冲突**，需要手工合并：

| 文件 | 冲突原因 | 处理原则 |
|---|---|---|
| `components/home/system-info-card.tsx` | 开机自启失败提示：`showNotice` vs `console.error` | 保留我们的鸿蒙提示 |
| `components/setting/setting-system.tsx` | 自动启动行 + `Button`/`React` import 变化 | 保留 `IS_OHOS` 分支与「转到设置」 |
| `components/proxy/use-render-list.ts` | 上游性能重构 + 全局模式行为改动 | **保留我们的「GLOBAL + 所有组」** |

### 4.1 预计的新冲突（待实测）

我们的补丁集在 2026-11-26 之后又改了 `profile-item.tsx` 和 `profile-more.tsx`；
上游 `profile-item.tsx` 有一次 194/186 的大改（format/重构），`profile-more.tsx` 有小改。
→ 预计 `profile-item.tsx` 会新增冲突，`profile-more.tsx` 可能冲突。**以重跑结果为准。**

### 4.2 上游对我们补丁文件的改动热度

| 文件 | 上游提交数 | diff |
|---|---|---|
| `services/bindings.ts` | 5 | +16/-4 |
| `components/proxy/use-render-list.ts` | 4 | +114/-72 |
| `services/delay.ts` | 3 | +30/-12 |
| `services/cmds.ts` | 3 | +6/-4 |
| `setting-system.tsx` | 2 | +4/-9 |
| `setting-verge-advanced.tsx` | 2 | +4/-4 |
| `profile-item.tsx` | 1 | +194/-186 |
| `profile-more.tsx` | 1 | +5/-2 |
| `system-info-card.tsx` | 1 | +1/-1 |
| `setting-verge-basic.tsx` | 1 | +1/-1 |
| `locales/{en,zh}/home.json` | 1 | +3 |
| `notice-handlers.ts` | 1 | -3 |
| 其余 | 0 | — |

## 5. 上游新功能评估（自基线以来）

### 5.1 值得评估 / 可能跟进

| 功能 | 上游提交 | 说明 | 需要的 ArkTS/前端改动 |
|---|---|---|---|
| 连接详情里直接配置规则 | `08d09cc5` | 域名 / 进程 / IP 规则；新增 `tldts` 依赖 | 新增 `tldts@7.6.2`（上游当前版本）；命令可复用现有 `patch_rules` 类；需确认 ArkTS 侧规则写入 |
| 延迟超时自动重测 | `3eb6883e` | 超时后重试一次再显示 | 纯前端；注意我们的测速闸门（≤24 / 并发 6） |
| 首页节点卡沿规则链跟随 | `e5e2cc81` / `498648cc` | 点节点后沿规则链跳转 | 纯前端 + `switch_proxy_node` 语义 |
| url-test / fallback 跟随 | `7b7a5947` / `54119cb1` | 跟随父 select 组 | 上游 `auto_switch_selector_group` 配置；ArkTS 侧尚未实现 |
| IP 查询走实际 mixed-port | `22188f98` | 修代理认证 | 我们已有 `HttpClient` mixed-port 逻辑，需对齐 |
| chain 顺序修复 | `fa3007d3` | 订阅顺序 | 纯前端/后端，需确认我们的 `proxy-chain.json` 语义 |
| 性能批次 | `48eab2c2`、`e4abdb8c`、`3d01cc6d` 等 | 减少 render/分配 | 与 `use-render-list.ts` 强冲突，需评估收益 |

### 5.2 明确不跟 / 平台不适用

| 上游改动 | 原因 |
|---|---|
| TUN 默认 MTU 改动（`41ad2d6d`） | 我们固定 mips / MTU 1400，真机验证值，不能跟 |
| 应用内更新 UI（`1a92ac9c`、`385022bd`、`59189189`） | 鸿蒙无应用内升级通道；「检查更新」跳 Release |
| Service 2.8 / Windows NSIS / macOS 签名 | Windows/macOS 平台专属 |
| Rust 后端重构（`929bb6a0` 等） | 我们的后端是 ArkTS + Go bridge，不是 Rust |
| 依赖升级批次 | 只在需要时跟（如 `tldts`） |
| i18n 新增文案 | 跟随前端同步即可，不单独回移 |

### 5.3 必须保留的刻意差异

| 项 | 上游行为 | 本项目 | 原因 |
|---|---|---|---|
| 全局模式代理页 | 仅 `GLOBAL` + 当前组 | `GLOBAL` + **所有组**（GLOBAL 可折叠） | 主人产品要求 |
| 测速 | 组接口一次测完 | ≤24 用组接口；大组逐条 + 并发 6 | 内核 200 节点并发会卡死 |
| 切节点 | 等 PUT 回包 | 立即返回 + 每组串行队列 + 乐观上屏 | 内核忙时 PUT 3–5 s |
| 内核升级 | 应用内下载/替换 | 随包发布，弹窗只留「重启」 | 平台无应用内替换通道 |
| 检查更新 | 应用内更新 | 跳 GitHub Release | 无应用内升级通道 |
| TUN 参数 | 可配 | mips / 1400 / 172.19.0.1/30 固定 | 真机验证值 |

## 6. 重跑补丁的步骤（下一轮照此执行）

> 在临时 worktree 里做，不要污染 `webapp/` 主工作区。

1. 确认上游 clone 已 fetch 到目标提交（先 `git fetch origin dev`，记下 SHA）。
2. 新建临时 worktree：`git worktree add /tmp/upstream-trial <SHA>`。
3. 以 `b3da333b` 为底，生成我们 24 个文件的 per-file diff（或整文件覆盖后 `git diff`）。
4. 把 diff 套到 worktree；用 `git apply -3` 或手工合并。
5. 记录三类结果：干净 / 冲突 / 需要 ArkTS 适配。
6. 在 worktree 里 `npm ci`（或复用 `webapp/node_modules`）+ `vite build`，确认前端能构建。
7. 输出报告到 `journal/upstream.md`，更新 [PORTING.md](PORTING.md) 与 `TASKS.md`。
8. 清理 worktree（`git worktree remove`），不要留下临时分支。

## 7. 决策记录

| 日期 | 决策 | 原因 |
|---|---|---|
| 2026-11-26 | 试跑 `1dba31c6`，21 干净 / 3 冲突 | 评估同步成本 |
| 2026-11-26 | 先回移部分功能（Geo 更新 / 日志 / 自动备份 / 端口探测） | 主人要求「新功能先看上游有没有」 |
| 2026-12-01 | **暂停上游同步**，先清当前基线 bug | 主人调整优先级：文档 → Bug 清零 → 上游 |
| 2026-12-01 | 上游跟进对话待命，Bug 顽疾可协助 | 主人明确 |

## 8. 风险与未决问题

- **上游 dev 会 force-push**：不能依赖旧 SHA，每次先 fetch。
- **补丁集没有版本化**：整文件覆盖容易漏改；建议后续固化成 patch 序列。
- **新功能依赖新命令/字段**：如 `auto_switch_selector_group`、`tldts`，需要 ArkTS 侧同步实现，
  否则前端会「看起来有、点了没反应」。
- **性能批次与我们的 `use-render-list.ts` 冲突**：收益 vs 合并成本需要实测后再定。
- **同步目标未定**：是整包 rebase 到 `8d242b57`，还是只挑功能回移？等 `UP-001`/`UP-002` 报告后请主人拍板。