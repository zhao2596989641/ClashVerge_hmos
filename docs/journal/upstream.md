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

## 2026-12-07 12:35 · 出上游跟进交接 + 废弃 .workbuddy

- 目标（主人当日指示）：
  1. 上游内容**只要不是鸿蒙硬限制能跟就跟**，据此重做分工规划；
  2. 写一份交接给 Bug 修复对话，双方配合实施，本轮只探查不写业务代码；
  3. 废弃 `.workbuddy/`，有价值的内容按规定归档进 docs，其余删除；
     此后只维护 `journal/` 与 `docs/`。
- 结论：
  - 按「能跟就跟」重定标准后，**不跟的只剩 5 类**：鸿蒙无对应能力、Windows/macOS/Linux 平台专属、
    Rust 后端重构（我们是 ArkTS + Go bridge）、主人明确要求的产品差异、我们不解析 YAML（REALITY short-id）。
    之前评估稿里标「可跟可不跟」的（O5 节点卡沿规则链）一律转为「跟」。
  - 分工：Bug 对话负责 `webapp/src` + ArkTS 实现 + 构建 + 真机；我负责上游 clone、补丁清单核对、
    冲突裁决与 N2（自动跟随父组）这类复杂语义，并复核每一批的 diff。
  - 分批重定为 **A（纯前端整取）/ B（12 个手工合并）/ C（ArkTS 8 项）/ D（N1+N2+框架级）**，
    A+B 合并出 HAP，C、D 各自出。
  - 已确认的只读事实（本轮核实，未改业务代码）：
    - 我们改过的 **31 个前端文件**，其中 **9 个上游完全没动**（零冲突）；
    - 上游命令表 **89 → 89，无新增/无删除**（`bindings.ts` 只有类型变化）；
    - `IVerge` 只新增 `auto_switch_selector_group` 一个字段；
    - `NoticeStatus` 删掉了 `'info'`，但我们只发前端定义的 notice 码，**无影响**；
    - 上游 `4 MiB` 限制在 `utils/network.rs` 的 `Limited::new(body, 4*1024*1024)`；
    - HarmonyOS `@ohos.net.http` API 23+ 默认 50 MB，**无需设 maxLimit**，
      4 MiB 限制在拿到 body 后判断即可；
    - `/configs` 的 `authentication` 是 `[]string`，mihomo 源码 `parseAuthentication` 不脱敏 →
      我们可直接解析 `user:pass`，**不需要上游那套反查**（待真机确认 Q3b）；
    - 我们 `checkMuse` 与上游修复前**完全一致**（先查 cloudflare trace），按上游删掉 region 即可；
    - `plugin-http@2.8.3` 的 `Proxy` 形状已从本地 `dist-js/index.d.ts` 核实。
- 改动：
  - 新增 `docs/HANDOFF-UPSTREAM-2026-12-07.md`（797 行，可执行分工方案）；
  - `docs/LESSONS.md`：新增 §0 工具脚本、§1.6–1.9（.so 未定义符号、musl 静态 TLS、SDK 版本写法、素材工具）、
    §3.6–3.9（Web src 时效、HttpProxy.exclusionList、ARRAY_BUFFER、托盘字阶）、§6.6–6.7（BlurStyle、主题双状态）、
    §7.5–7.6（截图换算、hdc 为何连不上）；
  - `docs/ENV.md`：新增 §7「辅助脚本与外部技能」，记录 imgtools 与官方 skills 的获取方式；
  - **新增 `codes/ClashVerge_OHOS/scripts/imgtools/`**：从 `logs/tools/` 迁入 6 个纯 zlib 工具
    （`pnglib/pngcrop/pngsample/pngscale/svgcat/logogen`），`svgcat.py` 的绝对路径改为相对导入，冒烟通过；
  - **删除 `.workbuddy/`**（memory 10 篇 + skills 12 个）：经验已进 LESSONS、官方 skills 改为文档记录获取方式；
  - `.gitignore`：移除 `/.workbuddy/`，新增 `__pycache__/`、`*.pyc`；
  - 注释去品牌化：`build-web.sh` 与 `RuntimeConfig.ets` 的注释不再提 WorkBuddy 产品名（逻辑一行未动）。
- 验证：
  - HAP 编译 ✅ `76,091,525 B`（2026-12-07 12:40，仅注释改动，ArkTS 编译 7s）；
  - imgtools 迁移后冒烟：`pngcrop` 裁剪、`svgcat` 光栅化、`pngsample` 取色全部正常；
  - docs 相对链接 0 缺失；敏感扫描（个人绝对路径 / git user）0 命中。
- 未做 / 阻塞：
  - **本轮没有写任何业务代码**：批次 A/B/C/D 全部等主人拍板 + Bug 对话核验 Q2–Q8 后开工；
  - `docs/UPSTREAM.md` 的基线数字（110 提交）已是最新，无需再改。
- 交接：Bug 对话从 `docs/HANDOFF-UPSTREAM-2026-12-07.md` 读起，
  先回 §8 的 Q2/Q3b/Q5/Q6/Q8（Q4 已由本轮文档核实：API 23+ 默认 50 MB，够用）。

## 2026-12-07 12:50 · 建讨论板：技术选择改成双方商定

- 目标：主人说「这些我不是很清楚，按能跟就跟，你俩商量着来」——
  即**技术细节不要逐条问他**，由我和 Bug 对话定。
- 结论：
  - 之前我在对话末尾问主人的 3 件事（plugin-http 升不升 / YAML 检查走哪条路 / 三个大功能顺序），
    全部改成讨论板里的「我推荐 + 理由 + 需要对方做什么」，两边一致就执行。
  - 顺手核实了一条**硬伤**：`ProfileStore.writeContent()` 用的是 `FsUtil.writeText`（不备份），
    而不是 `writeTextSafely`（带 `.bak`）。所以**用户手改订阅 YAML 时没有任何备份**，
    改坏了原件就没了。其他配置（profiles.json / verge.json）都有备份，唯独最容易被改坏的没有。
  - 调用点只有 1 处是用户手写（`AppBridge.ets:2100 save_profile_file`），
    其余 4 处是系统写入 → 建议 `writeContent(uid, content, safe = false)` 加参数，只让用户路径传 `true`。
- 改动：
  - 新增 `docs/UPSTREAM-DISCUSSION.md`（讨论板，3 项开放 / 0 项已定）；
  - `HANDOFF-UPSTREAM-2026-12-07.md` 新增 §9.5 指向讨论板，并写清升级给主人的三条标准；
  - `README.md` 导航补两行；`TASKS.md` 新增 `DOC-005`。
- 验证：`writeContent` / `writeTextSafely` 源码逐行核对；5 个调用点全部列出；
  docs 相对链接 0 缺失。
- 未做 / 阻塞：三项等 Bug 对话在讨论板回填意见；**本轮仍未改任何业务代码**。
- 交接：Bug 对话先读 `HANDOFF-UPSTREAM-2026-12-07.md`，再看 `UPSTREAM-DISCUSSION.md` 三项，
  能定的直接定，不能定的写理由。

## 2026-12-07 15:20 · 复核 Bug 回执：4 条阻断全部成立（我错了 4 处），前置修复已落地

- 目标：主人说 Bug 对话写完了、验证没问题就开干。复核其回执
  （HANDOFF-UPSTREAM-REPLY-2026-12-07.md，380 行）并落地前置修复。
- 复核方法：**逐条独立验证，不采信**。用 `git archive b3da333b` + 逐文件 `cmp` 重算分类、
  读 mihomo 源码三层证据、读 SDK `.d.ts`、跑构建。
- 结论：**4 条阻断全部成立，我此前的交接有 4 处实质性错误**：
  1. 批次 A 漏 53 个文件——重算 140 = 115 SAME + 22 CONFLICT + 3 NEW；应整取 118 个，我只列 26 个
     （教训：**文件集合必须脚本算，不能手写**）；
  2. `useProxiesData(true)` 写反——上游签名 `(active = true)` 默认即轮询，只有传 false 才停；
  3. `authentication` 结论错——mihomo `Users()` 只返回 usernames（auth.go:28），
     密码在 storage map 不导出；我说的「返回 user:pass」错；
  4. `HttpProxy.username/password` API 12 就有（SDK `.d.ts:2313/2322` 已确认），
     我写「必须手拼 Proxy-Authorization」过时。
  另确认 Q14（端口漂移）是**真实风险**：`start(45123, 16)` 会漂到 45124，
  ArkWeb localStorage 按 origin 隔离（WebStorage.getOrigins 按 origin 列出）→ origin 变即全丢。
- 已落地（提交 `33dd5df`，均按回执方案）：
  1. **Q14 修复**：`LocalServer.start` 默认不漂移（fallbackAttempts=0 直接报错）；EntryAbility 传 0；
  2. **A' 校验**：`writeContent` 加 `safe` 参数（`save_profile_file` + `download` 传 true）；
     新增 `restoreContentBackup`；`save_profile_file` 重写（相同即返回 valid → safe 写盘 →
     `profileAffectsRuntime` 判定才 reload → `reloadAndCheck` 轮询 status.json → 失败回滚 .bak 再 reload）；
     前端 `cmds.saveProfileFile` 加 js-yaml 预检（*.js 跳过）+ invalid 时透传内核 message；
  3. `validationOutcome`/`profileAffectsRuntime`/`touchProfileUpdated`/`reloadAndCheck` 四个辅助方法。
- 验证：ArkTS 编译 ✅（48s）；vite build ✅（14621 模块，42s，274 assets）；
  HAP ✅ `76,099,475 B`（15:08）；tsc 对 cmds.ts 0 错误（其余 TS 报错为存量 vendor 别名问题）；
  推送并活查两远端 `33dd5df` ✅。
- 未做 / 阻塞：批次 A/B 的前端整取与手合**未开始**（属 Bug 对话范围，且按回执须用脚本生成清单）；
  真机 ❓：改坏 YAML 应弹 js-yaml 行列号错误、正常保存 valid、非当前订阅伴生不触发 reload、
  45123 被占应启动报错。
- 交接：Bug 对话现在可以按回执开工批次 A/B（清单用脚本生成）；
  C1(c) 改 `HttpProxy.username/password` + 从 `get_runtime_yaml` 反查密码（`get_runtime_yaml` 已有，`cmds.getRuntimeYaml` 存在但无人调用）；
  D2 拆两步：先 C4（GLOBAL 离 DIRECT，`clash.rs:leave_default_global_exit` 的语义，ArkTS 侧实现）再 D2b（完整 follow_group_selection）。
- 文档：讨论板标「3 项已商定 + 裁定摘要」；交接文档顶部加修正横幅指向回执。

## 2026-12-07 15:45 · 第三方抽查揪出 P0，已修复（e03f7da）

- 目标：audit-verify 独立抽查回执结论 + 我的 33dd5df 实现，防止"验证者和实现者都是我"的盲区。
- 抽查结论：
  - 回执 4 条阻断、H1 分类数字（115/22/3）、H3 三层证据、HttpProxy @since 12、
    Q14 端口漂移——**全部独立成立**（第三方用同样的脚本/源码/SDK 路径复算）；
  - 但发现我 33dd5df 的实现有 **1 个 P0 + 若干语义 bug**。
- P0（已修）：`reloadAndCheck` **永远看不到内核 load 失败**。
  - 根因：child.go:283 的 `childReady` 置 true 后不再变化，reload 失败只写
    `phase=load-failed`；而 `waitReady` 第一判据就是 `ready` → reload 前读到旧 ready
    立即返回成功。我的"内核校验"链路实际失效，语义级错误照样假成功。
  - 修法：`CoreHost.applyConfigAndWait`——用 status.json 的 `config` 字段做握手
    （子进程 load 成功才把 childConfig 置为本次 path，child.go:161），轮询到
    config==path 即成功；phase 含 failed 即失败；外加心跳 >5s 判进程死亡。
- 其余修复（同提交）：
  - `reloadAndCheck` 返回 `SKIP:` 前缀区分「配置未就绪」（不回滚）与「内核拒绝」（回滚）；
  - 回滚分支对齐上游 restore_original：无备份且原文为空时**删除文件**（原来留空文件）；
  - 前端 `.js` 内容后缀判断不可靠 → `saveProfileFile` 加显式 `isScript` 参数，
    两处 script 调用点传 true。
- 记录但未改（与上游合并无冲突，等 bugfix 批次顺带）：
  - `touchProfileUpdated` 会顺延 remote 订阅自动更新倒计时（上游同样 updated=now，可接受）；
  - `profileAffectsRuntime` 与上游 validator 语义差异（上游每个文件都跑 CoreConfigValidator）；
  - Q14 残留：老版本已漂到 45124 的用户，旧 origin 的 localStorage 不会自动迁移；
  - LocalServer fallback 分支为死路径（唯一调用方传 0）；LESSONS §3.10 引用不存在。
- 验证：vite build ✅（2m12s）；HAP ✅ `76,109,706 B`（15:42）；
  推送并活查两远端 `e03f7da` ✅（gitcode 第一次被断连，重试成功）。
- 未做 / 阻塞：批次 A/B 前端整取与手合仍未开始（Bug 对话按回执用脚本生成清单开工）；
  真机 ❓ 清单在 33dd5df 提交信息里。
- 交接：P0 修复后，A' 校验链路（js-yaml 语法预检 → safe 写盘 → affectsRuntime 判定 →
  applyConfigAndWait 握手 → 失败回滚）才算真正闭环。

## 2026-12-07 21:20 · 冷启动「10s+ 空数据」根因定位与修复

- 目标：主人反馈冷启动要 10 多秒才能看到订阅/节点/IP 信息（gather-logs.sh 抓到完整现场）。
- 日志还原（export-20261207-202624）：
  - 进程孵化/UI/内核都不慢：appspawn 45.9s → onCreate 46.0 → 首帧 47.5 → 内核 REST 47.68 → boot ok 47.88，全程 ~1.9s；
  - 真正的空窗在**前端数据自愈**：首波 /configs /proxies /rules 在 47.22 打出（内核 47.68 才监听），SWR `retry:3 + retryDelay:100ms` 约 1 秒内打完即放弃；
  - `getProxyView` 轮询 15s 一次、且 `refetchIntervalInBackground:false`；IP 卡片 `staleTime:Infinity + retryDelay:30s`——首拉失败的卡片基本卡死到手动刷新；`verge://run-state-changed` 在 ArkTS 侧没有发射者，30s store 兜底轮询形同虚设 → 三者叠加 = 10s+ 空数据 + IP 红色报错。
- 修复（5 文件，frontend 4 + ArkTS 1）：
  - `AppBridge.bootCore()`：boot ok 后主动 emit `verge://refresh-clash-config`（对齐上游 Tauri 内核就绪发事件的行为）；
  - `AppBridge.emptyProxyView()`：providerState 从恒 'ready' 改 'unavailable'（内核没起来/没应答时如实上报）；
  - `app-data-provider`：proxyView 换 SWR 函数式 `refetchInterval`——错误或 unavailable 时 1s 快重试，就绪后回 15s 常规，无消费者停轮询（原 `proxyViewConsumers>0?15000:false` 语义保留）；
  - `query-client.ts`：`refetchInterval` 类型放宽为 `number|false|fn(latestData)` 并透传 SWR；
  - `ip-info-card`：`retryDelay` 30s→5s + 失败态 5s 轮询自救（成功后仍走卡片内 300s 倒计时）。
- 顺手修：`pending-selection.ts` 的 `window.setTimeout` → `globalThis.setTimeout`（node 测试环境无 window，use-proxy-selection.test 历史必挂）。
- 验证：tsc --noEmit ✅；vitest 9 文件 32/32 ✅；vite build ✅（rawfile 276 文件）；HAP ✅ `76,429,124 B`（21:16，md5 `97982c5f`）。
- 预期效果：冷启动节点列表/订阅信息应在内核就绪后 1–2s 内出现（boot ok 即广播 + unavailable 1s 快重试双保险），IP 卡片红色报错最多 5–6s 自愈。
- 未做：ArkTS 侧 run-state-changed 发射者仍缺（涉及 RunStateView 序列化，留给批次 C）；Motrix r48 式并行预热对本项目收益有限（孵化 0.13s + UI 2s 已达标）。
- 交接：主人真机装 `97982c5f` 复测冷启动；bugfix 批次 C 顺带评估补 run-state 事件发射。

## 2026-12-07 23:00 · 冷启动修复真机验证通过

- 主人真机装 `97982c5f`（76,429,124 B）后复测：「现在看起来正常了」。
- 判定：`2b677c3` 的「boot ok 广播 + unavailable 1s 快重试 + IP 卡 5s 自救」三件套生效，冷启动 10s+ 空数据问题闭环。
- 结论沉淀：本项目启动性能瓶颈**不在进程孵化/UI/内核**（实测 ~1.9s），而在**前端首拉撞上内核监听前的竞态 + 退避过长**。以后遇到「启动后数据迟迟不出来」，先查前端查询的重试/轮询配置，不要先怀疑内核。
- 未做（不阻塞）：ArkTS 侧 `verge://run-state-changed` 仍无发射者（前端靠 30s store 兜底轮询），留给批次 C。

## 2026-12-27 18:2x · GitCode 发行版 v2.6.0（首次发布 signed/unsigned）

- 目标：按主人要求，参考哔哩哔哩新项目（`bilibili_PC/docs/PLAYBOOK.md` §七）的 GitCode 发行版流程，把当前项目最新安装包上传到 GitCode 发行版，按版本号命名（2.6.0）。
- 产物：tag `v2.6.0`（指向 `332506c`）；发行版 `v2.6.0`，标题 **`2.6.0`**；附件
  `2.6.0-signed.hap`（76,445,555 B / sha256 `7b3458ae…` / asset 499402）与
  `2.6.0-unsigned.hap`（76,062,170 B / sha256 `20f04e66…` / asset 499400）——源文件为
  2026-12-27 12:14 构建的 `entry-default-signed/unsigned.hap`（BUG-201 修复版）。
- 验证：Release API 返回的 size/digest 与本地一致；带 token 的 attach 下载 206。
- ⚠️ 发现：`ClashVerge_hmos` 仓库对**匿名访问**返回 404（仓库页）/ 403（发行版直链）/
  404（匿名 Release API），而 `BilibiliPC_hmos` / `Motrix_hmos` 等其他仓库匿名 200 正常。
  疑 GitCode 平台侧对该仓库做了限制/隐藏（Clash 属代理类内容）；待主人网页端确认。
- 未做：未改业务代码。

## 2026-12-29 20:3x · 隐私/密钥/订阅地址检查（仓库 + 发行版 HAP）

- 范围：git 当前全部跟踪文件（1660 个）、非 vendor 路径全部历史、两远端 refs、发行版 v2.6.0 的 signed/unsigned HAP。
- 结论：
  - 当前跟踪文件：无 GitCode token、无 SSH/签名私钥、无个人代理订阅 URL、无节点/机场名、无真实姓名/邮箱；
    只有 docs/ENV.md 的通用路径 `/storage/Users/currentUser/.ssh/id_ed25519`（仅路径）与 GitHub 用户名
    `zhao2596989641`（公开仓库 owner）。
  - HAP（各 299 条目）：无 profiles.json / clash-verge.yaml / core-secret.txt / 运行日志等数据文件；
    全量扫描无个人字符串、无订阅 URL / vless/vmess/trojan 链接、无本机路径；只有公开常量
    （媒体解锁检测端点、上游 Disney 公开 Bearer、geo 数据源、示例 IP）。
  - 未跟踪的 `codes/ClashVerge_OHOS/logs/`（含真机日志）被 .gitignore 忽略、从未入库。
- ⚠️ 历史残留：首个公开快照 3310107 的 RuntimeConfig.ets 注释提到订阅分组名 `良心云`
  （已在 ab5cd06 从当前树删除，但旧 commit 仍在两远端 main 历史中可达）；无订阅 URL、无 key。
  2026-12-29 主人决定**保持现状**（不重写历史：只是一个分组名，不含 key/订阅 URL，重写成本与风险更高）。

## 2026-12-29 21:5x · 上游更新评估：dev 117bfb56 / v2.6.0 已发布

- 目标：主人问「上游有什么更新、是否需要适配」。
- 结果：自 `c6ef6771` 起 120 提交（v2.6.0 段 43 + 2.6.1 dev 段 77）；碰前端 `src/` 24 提交 / 208 文件
  （+6706/-3745）。`v2.6.0` 已于 12-15 发布（`a5f58a7f`）；dev 已到 2.6.1（`117bfb56`）。
- 建议分档（详见 `docs/UPSTREAM-ASSESSMENT-2026-12-29.md`）：
  1. 批次 1：同步 **v2.6.0 前端**——8 提交 / 37 文件，纯前端、0 新命令/类型、与 35 个补丁 0 冲突；含
     订阅切换丢失 / 代理页启动后无选中模式 / DNS override 丢失 / 日繁中时间 / 侧边栏遮挡 / 越南语 / 前端性能。
  2. 批次 2：2.6.1 dev 的纯前端修复（连接搜索、排序持久化、编辑器草稿、设置写入串行化、DNS 去重、性能、韩语）
     ——与两个大功能混在相同文件，不能整取 dev，需 cherry-pick；跳过 0faba1a2/cdc07793/70e55ee3。
  3. 批次 3：代理链 per-profile（0faba1a2）需重写 ArkTS `installProxyChain`/`set_proxy_chain`；
     Tailscale（cdc07793）需重编内核（去掉 `no_tailscale` + 加 `with_gvisor`）+ ArkTS 配置生成。
  4. 不跟：core Alpha 按需下载、Rust 内部/性能、profile-script、knip/注释清理、平台专属、deps。
- 顺手：`MediaUnlockService.checkGemini` 的 blocked 列表去掉 HKG/MAC（对齐 `5bd2320a`）。
- 冲突模拟：v2.6.0 → 0 冲突；dev → 6 文件 7 处（都是小冲突）。
- 状态：待主人拍板，未动代码。

## 2026-12-29 22:3x · 上游跟进实施：批次 1 + 2（纯前端）+ Gemini + 版本 2.6.1

- 主人拍板：1 做、2 也做、3 尽量跟（困难则下几轮）、4 改、5 版本号跟上游 2.6.1。
- 批次 1（`7a0a2be`）：前端同步 `c6ef6771→v2.6.0`（8 提交 37 文件，3-way 0 冲突）+ vendor
  `tauri-plugin-mihomo-api` 升到上游引用的 `43648f00`。tsc 0 / vitest 32 / vite build 276 文件。
- 批次 2a（`560fed4`）：`fc619270` 连接排序持久化、`b4bf71f3` 连接搜索、`58833f87` 韩语、`04327247` DNS 默认值去重。
- 批次 2b（`1c010fa`）：`59c42892` 延迟性能（chain 部分跳过）、`0aaec2e0` 流量/日志性能（3 处手工适配）。
- 批次 2c（`ab39064`）：`c992396a` 设置写入串行化 + `1c668502` 订阅编辑器草稿 —— 23 文件直取 dev，
  4 个我方补丁文件 3-way 合并，`profile-more` 1 处冲突（保留 `isScript` + 新返回语义），
  `createMemberResolver` 手工移植；tsc 0 / vitest 32。
- Gemini：`MediaUnlockService.checkGemini` blocked 去掉 `HKG`/`MAC`（对齐 `5bd2320a`）。
- 版本：`AppScope/app.json5` → `2.6.1` / `versionCode 2610000`（2.6.0→2600000 同一 ×10⁶ 规则）。
- 构建：web ✅ 276 文件；HAP ✅ 76,445,561 B（22:29，md5 `e19499a9…`，sha256 `18d3772c…`），unsigned 76,062,202 B。
- 推迟（批次 3）：代理链 per-profile（0faba1a2）需 set_proxy_chain/ProxyView Chain 注入/YAML 链 hop 生成；
  Tailscale（cdc07793）需重编内核 with_gvisor+去 no_tailscale + ArkTS 配置生成。计划下轮做。
- 旧命令契约保持（get_runtime_proxy_chain_config / update_proxy_chain_config_in_runtime / record_selected_node），
  故前端仍是「旧代理链」实现；上游 dev 的 chain/tailscale UI 未取。
