# 上游跟进评估（2026-12-29）

> 上游：`clash-verge-rev/clash-verge-rev` `dev` 分支
> 我方前端基线：`c6ef6771`（2026-12-07 批次 A+B 同步；`v2.5.10-175`）
> 上游当前：`dev` = `117bfb56`（`package.json` 2.6.1，2026-12-29）；已发布 tag **`v2.6.0`**（`a5f58a7f`，2026-12-15）
> 状态：**已实施部分（2026-12-29 晚）**：批次 1 + 批次 2 纯前端修复 + Gemini 1 行 + 版本号 2.6.1；批次 3 两个大功能推迟（见 §7）。

---

## 0. 结论摘要

| 项 | 结论 |
|---|---|
| 上游是否有更新 | **有**。自 `c6ef6771` 起 **120 个提交**（`c6ef6771..v2.6.0` 43 个 + `v2.6.0..dev` 77 个） |
| 前端变更多少 | **24 个提交碰 `src/`**，208 文件 `+6706/-3745`；其中 v2.6.0 段 8 提交 / 37 文件 `+2509/-749`，2.6.1 dev 段 16 提交 / 192 文件 `+4223/-3022`（含 118 个文件的纯注释清理） |
| 是否需要适配 | **建议先同步 v2.6.0 前端**（纯前端、0 新命令、0 新类型、与我们补丁 0 冲突，风险低）；2.6.1 dev 的纯前端修复可选跟；两个大功能（代理链重做、Tailscale）需 ArkTS + 内核配合，单独评估；其余不跟 |
| 后端契约变化 | v2.6.0 段**无**新增/删除命令；2.6.1 dev 段新增 6 命令、删除 3 命令、新增 5 个类型 + 若干字段（见 §3） |
| 合并冲突预测 | 与我们的 35 个补丁文件：同步到 v2.6.0 → **0 冲突**；同步到 dev → **6 文件 7 处**（小冲突，见 §5） |
| 内核 | 上游 v2.6.1 要把 mihomo 升到 v1.19.36（我们是 v1.19.34）；Tailscale 需重编内核（见 §4 批次 3） |
| 版本号 | 上游 `package.json` 已到 `2.6.1`；我方 `AppScope/app.json5` 仍 `2.6.0`（是否跟版本号请主人定） |

---

## 1. 上游更新概况

```
c6ef6771 (12-06, 我方同步点) ── 43 ──► v2.6.0 (a5f58a7f, 12-15) ── 77 ──► dev 117bfb56 (12-29)
         │       8 个 src 提交 / 37 文件              │      16 个 src 提交 / 192 文件
```

- `v2.6.0` 已正式发布（`v2.6.0-rc` 也在）；`v2.6.1` 尚未发 tag，dev 上还在进。
- 这 120 个提交里大部分是 `chore(deps)` / CI / Rust 内部重构 / 文档 / 平台专属（Windows / macOS / Linux）修复。
- 真正碰前端 `src/` 的 24 个提交中，**v2.6.0 段 8 个全部是修复/性能/i18n（无新功能）**；**2.6.1 dev 段才是新功能**（代理链、Tailscale、连接页增强、core 按需下载）。

---

## 2. 用户可见变更清单

### 2.1 v2.6.0 段（`c6ef6771..v2.6.0`，8 个前端提交，我们**没跟**）

| 提交 | 日期 | 内容（用户视角） | 类型 | 是否建议跟 |
|---|---|---|---|---|
| `b6854b2f` | 12-08 | 订阅切换期间离开页面后，最后选择的订阅可能未生效 | 修复（新增 `services/profiles.ts`） | ✅ |
| `ab78f952` | 12-12 | 前端 listener / polling / storage 热点优化（连接页、sysproxy、日志、流量、可见性） | 性能 | ✅ |
| `b653334d` | 12-12 | 新增越南语 locale | i18n | ✅ |
| `ee8f770c` | 12-13 | 启动后「代理」页偶尔未选中任何代理模式 | 修复（新增 `clash-mode` 两个 hook） | ✅ |
| `0651ca2b` | 12-13 | 日语/繁体中文的 Day.js 相对时间显示英文 | 修复 | ✅ |
| `aa786ede` | 12-13 | DNS 编辑器切换模式时丢失未编辑的 override | 修复（dns-viewer） | ✅ |
| `ed1ec332` | 12-14 | 后端 WS 帧消费优化（Rust） | 性能（§4 说明） | ➖ 后端不适用（前端 hook 改动随同步带入） |
| `bc185b94` | 12-14 | 侧边栏彩色图标遮挡较长导航文字 | 修复（CSS/layout） | ✅ |

### 2.2 v2.6.1 dev 段（`v2.6.0..origin/dev`，16 个前端提交）

| 提交 | 日期 | 内容（用户视角） | 类型 | 是否建议跟 |
|---|---|---|---|---|
| `fc619270` | 12-15 | 「连接」页表格排序在切页/重启后保留 | 小功能（1 文件，localStorage） | ✅ |
| `b4bf71f3` | 12-15 | 「连接」页按代理组名/节点名搜索 | 小功能（1 文件，`conn.chains`） | ✅ |
| `58833f87` | 12-15 | 韩语剩余英文补翻译 | i18n | ✅ 顺手 |
| `c7019980` | 12-15 | knip 死代码清理（42 文件） | 清理 | ➖ 可跳过 |
| `0faba1a2` | 12-17 | **代理链按订阅/代理组保存、代理链概览、可切换/替换链中节点** | **大功能 + 契约变更** | ⚠️ 需 ArkTS 配合（§4 批次 3） |
| `70e55ee3` | 12-17 | 不再内置 Mihomo Alpha 内核，首次切换时下载（进度/取消） | 新功能 + 契约变更 | ❌ 不跟（我们内置单一内核），需 noop 兜底 |
| `04327247` | 12-25 | 默认 DNS 配置重复值移除（dns-viewer 1 行） | 修复 | ✅ |
| `1c668502` | 12-22 | 订阅的规则/代理组/节点编辑器保留草稿、异步操作竞态 | 修复（9 文件，新增 `use-sequence-draft.ts`） | ✅ |
| `c992396a` | 12-22 | 设置写入串行化 + UI 状态一致（provider 更新、WebDAV 等 24 文件） | 修复/重构（新增 `use-provider-updates.ts` 等） | ✅ |
| `59c42892` | 12-22 | 代理成员解析与延迟跟踪优化 | 性能（3 文件） | ✅ |
| `0aaec2e0` | 12-22 | 流量更新/日志处理去重优化 | 性能（7 文件） | ✅ |
| `b0a3d70c` | 12-22 | 删除过期注释（118 文件，纯注释） | 清理 | ➖ 建议跳过（噪声大） |
| `cdc07793` | 12-21 | **Tailscale 专网分流 / exit node 支持** | **大功能 + 契约变更** | ⚠️ 需 ArkTS + 重编内核（§4 批次 3） |
| `66e28d21` / `699f9f28` / `f38b0649` | — | agent 文档 / 脚本目录重构 | 文档/脚本 | ➖ |

**后端 / 内核相关（不进前端同步，但值得知道）**：

| 提交 | 内容 | 对我们的影响 |
|---|---|---|
| `5bd2320a` | Gemini 解锁 blocked 地区移除 HKG、MAC | ✅ 我们 `MediaUnlockService.checkGemini` 有同样列表（含 HKG/MAC），**1 行小改可跟** |
| `74031e0d` | 订阅下载上限 4 MiB → 8 MiB（Rust） | 我们本来没实现上限（UP-C 待办），若补建议直接按 8 MiB |
| `88c75658` | 后端保留订阅编辑/运行时资源处理修正 | Rust 专属，不适用 |
| `a8abad99` / `1ec5619c` / `78704e92` | profile 扩展脚本（JS）安全整数 / mapping 顺序 | ❌ 我们不跑扩展脚本 |
| `33aba375` | 订阅流量小数值解析 | 我们不解析订阅用量 → 不适用 |
| `b22195fe` / `119aa900` / `ed1ec332` | Rust 网络加固 / 配置模块重构 / WS 帧直读 | ❌ 我们后端是 ArkTS/Go，不适用 |
| `a5f58a7f` / `345227f0` | Release v2.6.0 / Dev v2.6.1（版本号） | 仅版本号 |

---

## 3. 契约变化（同步到 dev 才需要处理）

### 3.1 命令增删（`src/services/bindings.ts`）

新增（6）：

- `set_proxy_chain(profileUid, groupNames, action: ChainAction) → string[]`（删除/清理时返回被删的链名）
- `tailscale_route_conflicts(settings: TailscaleSettings) → string[]`
- `is_clash_core_installed(clashCore) → boolean`
- `download_clash_core(clashCore, onEvent: Channel<DownloadEvent>) → boolean`
- `cancel_clash_core_download() → void`
- `take_core_fallback_notice() → boolean`（另有新 notice `config_core::fallback`）

删除（3）：

- `get_runtime_proxy_chain_config`
- `update_proxy_chain_config_in_runtime`
- `record_selected_node`

### 3.2 新类型 / 字段

- 新类型：`ChainAction`（`{connect: string[]} | 'disconnect' | 'delete' | 'clearUnused'`）、`ProxyChain`、`TailscaleSettings`、`TailscaleExitMode`
- `ProxyNodeView` 新增 `dialerProxy?: string`（代理链 UI 用）
- `PrfItem` 新增 `proxy_chains?: { [group]: ProxyChain }`
- `IVerge` 新增 `tailscale?: TailscaleSettings`
- 删除类型：`YamlValue`

### 3.3 前端文件增删

- 新增 21 个：`proxy-chain-button.tsx`、`tailscale-viewer.tsx`、`tailscale-routing-help.tsx`、`clash-mode.ts`、`use-clash-mode-controller.ts`、`use-provider-updates.ts`、`use-sequence-draft.ts`、`grouped-items.ts`、`services/profiles.ts`、`services/tailscale.ts`、`locales/vi/*` 等
- 删除 2 个：`proxy-chain-model.ts`、`use-record-selection.ts`

---

## 4. 是否需要适配（分档建议）

### 批次 1（✅ 推荐先做）：前端同步到 **v2.6.0**

- 范围：37 个文件（8 个提交），`+2509/-749`。
- **0 新命令 / 0 新类型 / 与我们的 35 个补丁文件 0 冲突**（3-way merge 实测）。
- 收益：3 个真 bug 修复（订阅切换丢失、代理页启动后无选中模式、DNS 覆盖丢失）+ 日/繁中时间修复 + 侧边栏遮挡修复 + 越南语 + 前端性能优化。
- 步骤：以上游 `v2.6.0` 的 `src/` 覆盖 `webapp/src`（或按 8 个提交逐个取）→ 保留我们的 `ohos/shim.ts`、`services/pending-selection.ts` 及 33 个已改文件 → tsc / vitest / `build-web.sh` / `build-hap.sh` → 真机。
- 不涉及 ArkTS 改动；不需要重编内核。

### 批次 2（可选，2.6.1 dev 的纯前端修复）

- 可跟：`b4bf71f3`（连接搜索）、`fc619270`（排序持久化）、`1c668502`（编辑器草稿）、`c992396a`（设置写入串行化）、`04327247`（DNS 去重）、`59c42892` / `0aaec2e0`（性能）、`58833f87`（韩语）。
- ⚠️ 注意：这批和 2.6.1 的大功能**混在同一批文件里**（`use-render-list.ts`、`types/proxy-view.ts`、`cmds.ts`、`bindings.ts` 等被 chain 改动过）——**不能简单整取 dev 的 `src/`**，否则前端会调用 `set_proxy_chain` 等新命令，而我们的 ArkTS 没有，页面会报错。建议在批次 1 基础上**按需 cherry-pick / 小口合并**，跳过 `0faba1a2`、`cdc07793`、`70e55ee3` 相关改动；`cmds.ts` / `bindings.ts` 保持旧契约。

### 批次 3（⚠️ 大功能，需 ArkTS + 内核，按主人需要再说）

1. **代理链 per-profile（`0faba1a2`）**
   - 前端 53 文件（`proxy-chain.tsx` 重写、新增 `proxy-chain-button.tsx`、删 `proxy-chain-model.ts`/`use-record-selection.ts`）。
   - ArkTS 需重写我们现有的 `installProxyChain`：实现 `set_proxy_chain(profileUid, groupNames, action)`（保存/连接/断开/删除/清理，per-profile `proxy_chains`），删旧 3 个命令实现。
   - `buildProxyView` 需补 `dialerProxy` 与 Chain 节点（`🔗\u2009` 前缀）语义。
   - 预估：前端直接可取；ArkTS 是主要工作量（替换现有 200+ 行 proxy chain 实现）。
2. **Tailscale（`cdc07793`）**
   - 前端 26 文件（设置页 `tailscale-viewer.tsx` + `services/tailscale.ts` 监听 mihomo 日志）+ 后端生成 mihomo `type: tailscale` outbound / 规则 / DNS policy。
   - **内核前置**：`core/mihomo-1.19.34/adapter/outbound/tailscale.go` 的 build tag 是 `with_gvisor && !no_tailscale`；我们 `build-core.sh` 目前是 `-tags "no_tailscale no_zerotier no_easytier"` 且未加 `with_gvisor` → **必须去掉 `no_tailscale` 并加 `with_gvisor` 重编内核**（gvisor 代码会使 `.so` 明显变大）。
   - ArkTS 需补 `tailscale_route_conflicts` 命令 + `verge.tailscale` 字段 + runtime 配置生成。
   - 鸿蒙上是否可用还取决于 tsnet 在这个环境里能否跑（未实测）。

### ❌ 不跟 / 跳过

- `70e55ee3`：Mihomo Alpha 按需下载（我们内置 v1.19.34；同步 dev 时把 4 个 core 命令注册成 noop 即可，保留我们的 `clash-core-viewer` 隐藏逻辑）
- `ed1ec332`、`b22195fe`、`119aa900`、`88c75658`：Rust 后端专属
- `a8abad99`、`1ec5619c`、`78704e92`：扩展脚本（我们不跑脚本）
- `b0a3d70c`（118 文件纯注释）、`c7019980`（knip 清理）→ 噪声大，跳过
- `be21de3a` 等 deps / CI / macOS / Windows / Linux 平台修复

### 顺手小改（ArkTS，1 行，可与批次 1 一起）

- `entry/src/main/ets/core/MediaUnlockService.ets`：`checkGemini` 的 blocked 列表去掉 `'HKG'`、`'MAC'`（对齐 `5bd2320a`）。

---

## 5. 冲突预测与合并顺序

3-way merge 模拟（base=`c6ef6771`，ours=当前 `webapp/src`，theirs=新上游）：

| 目标 | 冲突文件数 | 冲突块 | 冲突文件 |
|---|---|---|---|
| v2.6.0 | **0** | 0 | — |
| origin/dev | 6 | 7 | `components/proxy/use-render-list.ts`(2)、`components/profile/profile-more.tsx`(1)、`components/setting/mods/controller-viewer.tsx`(1)、`components/setting/mods/layout-viewer.tsx`(1)、`components/setting/setting-system.tsx`(1)、`hooks/use-proxy-selection.ts`(1) |

> 冲突主要来自我们保留的鸿蒙专属补丁（`IS_OHOS` 门控、自动启动引导按钮、pending-selection、`saveProfileFile` isScript 等），解法都是「以我们补丁为准保留」。

合并顺序建议（若做批次 1）：先整取 v2.6.0 `src/` → 复查我们 35 个补丁文件 + 两个新增文件（`ohos/shim.ts`、`services/pending-selection.ts`）→ `tsc --noEmit` → `vitest` → `build-web.sh` → `build-hap.sh` → 真机冒烟。

---

## 6. 待主人拍板

1. **批次 1（同步 v2.6.0 前端）**：要不要做？（推荐，风险低）
2. **批次 2（2.6.1 纯前端修复 cherry-pick）**：要不要一起做？
3. **批次 3 大功能**：代理链重做 / Tailscale，做不做？（都需 ArkTS；Tailscale 还需重编内核）
4. **顺手改**：Gemini 解锁地区去掉 HKG/MAC（推荐）
5. **版本号**：是否把 `AppScope/app.json5` 跟到 2.6.1，还是保持 2.6.0？


---

## 7. 实施记录（2026-12-29 晚，主人拍板后）

主人决定：1 做、2 也做、3 尽量跟（困难则下几轮）、4 改、5 版本号跟上游 2.6.1。

| 批次 | 内容 | 提交 | 结果 |
|---|---|---|---|
| 批次 1 | 前端同步到上游 `v2.6.0`（8 提交 / 37 文件） | `7a0a2be` | ✅ 0 冲突（3-way）；`vendor/tauri-plugin-mihomo-api` 同步到上游 `43648f00`（新增 ConnectionFrame / addErrorListener）；tsc 0 / vitest 32 / vite build 276 文件 |
| 批次 2a | 2.6.1 dev 无冲突 4 项：`fc619270` 排序持久化、`b4bf71f3` 连接搜索、`58833f87` 韩语、`04327247` DNS 默认值去重 | `560fed4` | ✅ 直接 apply |
| 批次 2b | 性能：`59c42892` + `0aaec2e0` | `1c010fa` | ✅ 手工适配 3 处拒绝块（chain 相关 1 处跳过；clash-info-card 去 formattedUptime；use-traffic-monitor 整文件取上游） |
| 批次 2c | `c992396a` 设置写入串行化 + `1c668502` 订阅编辑器草稿 | `ab39064` | ✅ 23 个非冲突文件直取 dev；4 个我方补丁文件 3-way 合并（profile-more 1 处冲突：保留 isScript + 新返回语义）；`createMemberResolver` 手工移植；tsc 0 / vitest 32 |
| 4 | Gemini 解锁 blocked 列表去掉 `HKG`/`MAC`（`MediaUnlockService.ets`） | 随 HAP | ✅ |
| 5 | `AppScope/app.json5`：`versionName 2.6.1` / `versionCode 2610000`（2.6.0→2600000 的 ×10⁶ 规则） | 随 HAP | ✅ |
| 3a | 代理链 per-profile（`0faba1a2`） | — | ⏭ **推迟**：需 `set_proxy_chain` 语义（per-profile `proxy_chains` + 选链/断链/清理）+ `buildProxyView` 注入 Chain 虚拟节点 + 运行配置 YAML 生成链 hop（我们不做 YAML 解析）→ 工作量大 |
| 3b | Tailscale（`cdc07793`） | — | ⏭ **推迟**：需重编内核（去掉 `no_tailscale` + 加 `with_gvisor`）+ArkTS 生成 tailscale outbound/规则/DNS policy + `tailscale_route_conflicts` |
| 不跟 | `70e55ee3` core 按需下载、Rust 专属、profile-script、knip/注释清理、平台专属、deps | — | 跳过（旧命令契约保持：`get_runtime_proxy_chain_config` / `update_proxy_chain_config_in_runtime` / `record_selected_node` 仍由 ArkTS 实现） |

构建：`sh scripts/build-web.sh` ✅（276 文件）；`sh scripts/build-hap.sh` ✅ BUILD SUCCESSFUL；
HAP signed `76,445,561 B`（md5 `e19499a9…`，sha256 `18d3772c…`）/ unsigned `76,062,202 B`（md5 `e8b8c0e6…`）；HAP 内 versionName `2.6.1` / versionCode `2610000`；真机 ❓。
