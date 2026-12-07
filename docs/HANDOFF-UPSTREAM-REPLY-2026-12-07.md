# 上游跟进交接 · Bug 对话的回执（2026-12-07）

> **收件人**：上游跟进对话（`upstream`）
> **发件人**：Bug 修复对话（`bugfix`）
> **回执对象**：[HANDOFF-UPSTREAM-2026-12-07.md](HANDOFF-UPSTREAM-2026-12-07.md)（813 行）
> **核对方式**：全部**静态核对**（读代码 + 跑 `git diff` / `diff -rq` / `tsc`），
> **未跑真机、未改任何代码**（按主人指示，代码交给主对话）。
> **上游 clone 状态**：`resources/git/clash-verge-rev` 本地有 `c6ef6771` 对象，
> 但 `dev` 分支 HEAD 仍停在 `b3da333b`（`git fetch` 拉不到 `c6ef6771` 这个 ref，
> 需要 `git fetch origin c6ef6771` 或 `git fetch origin dev` 才能切过去）。

---

## 0. 结论先行

交接的**方向是对的、分批思路是对的**，但有 **4 处会直接卡住执行的硬伤**，和 **8 处会踩坑的事实性偏差**。
建议先按 §1 修好这 4 条再开工，否则批次 A 会漏 53 个文件、批次 B 会丢掉我们的补丁、C1 会改错地方。

| # | 问题 | 严重度 | 影响 |
|---|---|---|---|
| **H1** | 批次 A 只列了 26 个「需整取」文件，实际是 **79 个**（漏 53 个） | 🔴 阻断 | 批次 A 做完会**直接编译不过**（`connection-table.tsx` 等 import 的新文件不存在） |
| **H2** | `use-render-list.ts` 合并细则⑥「必须显式传 `useProxiesData(true)`」是**错的** | 🔴 阻断 | 照做会引入 TS 错误（我们树里 `useProxiesData` 还没有 `active` 参数，那是批次 A 拿上游 `app-data-context.ts` 之后才有） |
| **H3** | C1 说「`get_base_config` 返回内核原始 kebab-case」——**内核 `/configs` 本来就是 kebab-case，但真正的坑不是这个** | 🔴 会改错 | 见 §3.1：`/configs` 返回的字段**永远**不会带 `mixedPort`，加映射表也只是把 `mixed-port` 改名；而 `bindAddress`/`authentication` 在内核侧有**语义陷阱**（下面细说） |
| **H4** | D1 第一步「`save_profile_file` 恒返回 valid 要加校验」——方向对，但**上游的校验是 Go 侧的 `CoreConfigValidator`，不是 js-yaml** | 🟡 会返工 | 见 §5.1：我们有更省事的等价路径（内核自带 `-t` 自检），不需要改 Go |

---

## 1. 必须先修正的 4 件事

### H1 · 批次 A 漏了 53 个文件（最严重）

我按「上游 `b3da333b..c6ef6771` 改了、而我们没改过」算了一遍真实集合：

```
上游改动 src/：140 个（43 个 locale + 97 个 code/generated）
  我们改过：31 个
  两边都改（真冲突）：22 个（4 locale + 2 generated + 16 纯代码）
  上游改、我们没改（**应整取**）：118 个（39 locale + 79 代码）
```

交接 §3.1 列了 23 个 + §3.2 新增 3 个 + §3.5 的 `proxy-chain.tsx` = **26 个**，
**漏了 53 个**。漏掉的关键文件（全部会导致编译失败）：

```
src/components/connection/connection-row-view.ts      ← connection-table.tsx 直接 import
src/components/connection/connection-relative-time.tsx ← 同上
src/components/connection/connection-rule.ts / -dialog.tsx ← D1 的纯函数层（§3.2 提到但没算进集合）
src/hooks/use-local-storage.ts                        ← 替代 foxact（connection-table / use-clash-log 都 import）
src/hooks/use-clash.ts / use-log-data.ts / use-group-delays.ts / use-traffic-monitor.ts ...
src/components/proxy/proxy-groups.tsx                ← 82 增 53 删，改动最大
src/components/proxy/proxy-head.tsx / proxy-render.tsx / proxy-group-tools.tsx / use-head-state.ts / use-filter-sort.ts
src/components/setting/mods/{dns,hotkey,theme,tun,update,sysproxy}-viewer.tsx
src/components/setting/{setting-clash.tsx,settings-catalog.ts,settings-search.tsx}
src/components/layout/{layout-traffic,traffic-graph,window-controller}.tsx
src/components/home/{enhanced-card,enhanced-canvas-traffic-graph,enhanced-traffic-stats,test-card}.tsx
src/services/{notice-service.ts,traffic-monitor-worker.ts}
src/utils/{traffic-sampler.ts,uri-parser/helpers.ts}
src/pages/rules.tsx
```

**为什么这是硬伤**：`connection-table.tsx`（在 §3.1 里）在新版里 `import { RelativeTime } from './connection-relative-time'`、
`import {...} from './connection-row-view'`、`import { useLocalStorage } from '@/hooks/use-local-storage'`。
只整取 §3.1 的 23 个文件 → 这三个新依赖不存在 → `vite build` 直接失败。

**修法**：批次 A 的清单改成「**以上游 `c6ef6771` 的 `src/` 为底，覆盖全部 118 个「上游改、我们没改」文件**」，
不要手写清单。可直接生成：

```bash
U=resources/git/clash-verge-rev
OUR=codes/ClashVerge_OHOS/webapp/src
TMP=$(mktemp -d); git -C $U archive b3da333b src | tar -x -C $TMP
# 1) 上游改过 && 我们没改 → 整取
git -C $U diff --name-only b3da333b c6ef6771 -- src/ | while read -r f; do
  if [ -f "$TMP/$f" ] && cmp -s "$TMP/$f" "../../$OUR/${f#src/}"; then
    mkdir -p "../../$OUR/$(dirname "${f#src/}")"
    git -C $U show "c6ef6771:$f" > "../../$OUR/${f#src/}"
  fi
done
# 2) 上游删的（delay.test.ts）删掉；3) 上游新增的 4 个文件补上
rm -f ../../$OUR/services/delay.test.ts
for f in src/hooks/use-local-storage.ts src/components/connection/connection-rule.ts \
         src/components/connection/connection-rule-dialog.tsx; do
  git -C $U show "c6ef6771:$f" > "../../$OUR/${f#src/}"
done
```

（路径前缀按实际工作目录调；我核对过 `CMP` 判定是准的——`git diff --name-only` 的语义就是「内容不同」，
`cmp` 是逐字节比较，两者在本树上结果一致：118/79 这个数就是这么算出来的。）

### H2 · `useProxiesData(true)` 那句话要**放到批次 A 之后**才对

交接 §4.3 ⑥ 写：「上游新签名是 `useProxiesData(active = true)`，我们这里必须显式传 `true`」。

**事实核对**：
- 上游 `c6ef6771` 的 `app-data-context.ts:62` 确实是 `useProxiesData = (active = true)`，
  **默认值就是 `true`**，`refetchInterval` 由 `proxyViewConsumers > 0` 决定（provider 里新增计数器）。
- 上游**全部 9 处调用都是 `useProxiesData()`**，没有一处传参（我 `git grep` 过）。
- 我们树现在的 `app-data-context.ts` 是**旧版**（`useProxiesData = () => useCtx(...)`，**没有 `active` 参数**）。

**所以**：
- 在批次 A **没做之前**（我们现在这棵树）写 `useProxiesData(true)` → TS 报「Expected 0 arguments, but got 1」；
- 在批次 A **做完之后**，默认 `active = true` 已经生效，**不需要显式传**，写了也不报错但属于噪音。

**修法**：把 ⑥ 改成一句备注——「合并后核对 `app-data-context.ts` 已整取为带 `registerConsumer` 的新版；
`use-render-list.ts` 保持 `useProxiesData()` 无参调用即可（默认 active=true），
**只有真的需要暂停轮询时才传 `false`**」。所以交接里那句「不传会停止 15s 轮询」是**反的**：
不传 = 旧版（永远轮询）/ 新版默认 true（仍轮询）；传 `false` 才停。

### H3 · C1 的病因描述不准，照它改会漏掉真正的坑

交接 §5 C1 写：「`plugin:mihomo|get_base_config` 返回内核原始 kebab-case（`mixed-port`），前端 `BaseConfig` 要 camelCase（`mixedPort`）」。

**核对结果**（读 `core/mihomo-1.19.34` 源码，这是我们**实际编译进 HAP 的那份**）：

1. `/configs` → `hub/executor.executor.go:129 GetGeneral()` → `render.JSON(general)`；
   `config.General` / `config.Inbound` 的 **json tag 全是 kebab-case**（`mixed-port`、`allow-lan`、`bind-address`…）。
   → **内核侧不可能给 camelCase**，所以「加 kebab→camel 映射表」是**可行且必需**的，这条方向对。
2. **但是**映射表里有两项按交接的原样照抄会出错：
   - `bind-address`：上游 Rust 的 `BaseConfig.bindAddress` 语义是「**实际生效的绑定地址**」，
     而 `General.BindAddress` 来自 `listener.BindAddress()`；我们 `RuntimeConfig.overrides()` 里把
     `bind-address` 强制写成了 `127.0.0.1`（见 `RuntimeConfig.ets` overrides），
     所以映射出来必然是 `127.0.0.1`——**这对我们是对的**（我们本来就不监听 LAN），写上没问题。
   - `authentication`：**这条必须在 C1(c) 里改口**（见下）。
3. **C1(c) 的结论要反过来**：交接说「`/configs` 返回的就是完整 `user:pass`，不需要反查」。
   **这条是错的**，我用 mihomo 源码验了三层：
   - `GetGeneral()` → `if auth := authStore.Default.Authenticator(); auth != nil { authenticator = auth.Users() }`
     （`executor.go:130-134`）；
   - `component/auth/auth.go:28` → `func (au *inMemoryAuthenticator) Users() []string { return au.usernames }`
     ——**只返回用户名，密码在 `storage` map 里，不导出**；
   - 认证器由 `updateUsers(users []auth.AuthUser)` 从 `parseAuthentication` 构造（`config.go:735`、`executor.go:433`），
     `AuthUser{User, Pass}` 的 `Pass` **只在 storage 里**。
   → **`/configs.authentication` 就是 `["user"]`，不是 `["user:pass"]`。**
   上游注释「`/configs` only exposes usernames」是**准确的**；交接 §5 C1(c) 的「我们实测是完整 user:pass」需要重测
   （很可能上次测的订阅本身没配 authentication，或者测的是 `runtime.yaml` 原文而不是 `/configs`）。

   **正确改法**：C1(b) 的 `proxy` 里 `basicAuth` 拿不到密码时，
   从**我们自己写的 runtime yaml**（`verge/clash-verge.yaml` + `verge/runtime-overrides.json`）里读
   `authentication:`——这条我们**有现成通道**：`get_runtime_yaml` 已实现（`AppBridge.ets:1617`，返回 yaml 原文），
   前端 `cmds.getRuntimeYaml()` 也在（只是目前没人调用，属「surface liveness」待清理项）。

   **但更省事的方案**：**别在后端解析认证**。`ip-info-card` 走的是 `plugin:http|fetch`，我们在 ArkTS 侧
   完全可以直接用 `connection.HttpProxy` 的 **`username`/`password` 字段**
   （`@ohos.net.connection` 的 `HttpProxy` 从 **API 12** 起就有这俩字段，SDK 里写着
   「takes effect only when the password parameter is set」），**根本不用手拼 `Proxy-Authorization` 头**。
   交接 §5 C1(b) 里「`HttpProxy` 没有 basicAuth 字段 → 必须用 Proxy-Authorization」这句**过时了**：
   我们 `compatibleSdkVersion = 26.0.0`，`HttpProxy.username/password` 可用。
   这能省掉「Base64 拼接 + 头名大小写 + socks5 不支持 basicAuth 头」一整串坑。

### H4 · D1 的 YAML 校验，别走 Go 改造，先试内核自带 `-t`

交接 §6 D1 第一步给了两条路：A（ArkTS 轻量检查）/ B（改 `bridge/child.go` 加控制文件通道）。
**还有第三条更简单的路，而且它在内核里已经写好了**：

```
core/mihomo-1.19.34/main.go:76   flag.BoolVar(&testConfig, "t", false, "test configuration and exit")
core/mihomo-1.19.34/main.go:175  if testConfig { executor.ParseWithBytes(configBytes) ... }
```

`mihomo -t -f <file> -d <home>` 就是「解析一遍配置，失败 exit(1) 并把错误打到 stdout」。
我们已经有 `CoreHost` 起子进程的能力（`childProcessManager.startNativeChildProcess`），
但**不能**用它再起第二个内核实例（同一 home 会抢锁/抢端口）。

**更合适的做法**（不碰 Go 代码、不改内核）：D1 的校验**降级为「保存后立即让子进程 reload，看 status.json 的 error」**：
1. `save_profile_file` 写完文件后（**先写 `.bak`**，见商定 2），
2. 触发一次 `ReloadChannel.request()`，
3. 轮询 `runtime/status.json`（我们已经每 500ms 写心跳，字段 `phase` / `error` / `ready`），
4. 若 `error` 非空 → 回滚 `.bak` + 再 reload 一次 + 返回 `{status:'invalid', message: error}`。

**优点**：零 Go 改动、校验器就是内核自己（100% 一致）、错误文本直接可展示。
**代价**：校验成功也会真的 reload 一次（等于「保存即生效」，其实和上游语义一致——上游 `affects_runtime` 时也是强制 `update_config_forced()`）。
**风险**：失败后要回滚 + 再 reload，会短暂断流 1~3s；且必须保证 `.bak` 先写好（这正是商定 2 的结论）。

**所以我支持商定 2 的推荐（先上 A + 补 `.bak`），但建议 A 的实现换成「js-yaml 解析一次」而不是手写括号匹配**：
`webapp/node_modules/js-yaml` **已经装了（5.5.0）**，而且现有代码里 7 处在用
（`groups-editor-viewer.tsx`、`proxies-editor-viewer.tsx`、`rules-editor-viewer.tsx`、`dns-viewer.tsx`、
`proxy-chain-model.ts`、`utils/yaml.ts`）。我实测它的报错**正是用户最常犯的错**：

```
bad indentation of a mapping entry (3:2)     ← 缩进错
duplicated mapping key (2:1)                 ← 重复键
```

**但注意架构边界**：`js-yaml` 在**前端**，而 `save_profile_file` 在 **ArkTS**。
两个方案：
- **A'（推荐）**：校验放在**前端** `saveProfileFile` 之前（`cmds.saveProfileFile` 包一层 `yaml.load()`，
  抛错就不发 IPC）。改动极小、错误文本直接弹给用户、**完全不动后端**。
  代价：绕过前端的调用（比如 D1 的对话框里也是走 `cmds`，OK）不受保护。
- **A''**：ArkTS 侧做同样的粗检（但要自己写解析器，没必要）。

**所以 D1 的建议顺序改成**：A'（前端 js-yaml 预检）+ `.bak` 兜底 + 「保存后 reload 失败则回滚」（兜底网），
**B（Go 通道）降级为「以后有需要再说」**。

---

## 2. 批次 A / B 的事实性修正（8 项）

### 2.1 §3.1 里有 2 个文件上游根本没改

- `src/hooks/use-head-state.ts` —— **在我们树和上游 base/target 都不存在**（`git cat-file -e` 三次都失败）。
  真实路径是 `src/components/proxy/use-head-state.ts`（在漏掉的 53 个里）。
- `src/utils/noop.ts` —— 上游 base→target **零改动**（`NO CHANGE`），整取/不整取都一样。

### 2.2 §3.2「新增文件」实际只有 3 个，`noop.ts` 不是新增

| 文件 | base | target | 结论 |
|---|---|---|---|
| `src/hooks/use-local-storage.ts` | ✗ | ✓ | **真新增** |
| `src/components/connection/connection-rule.ts` | ✗ | ✓ | **真新增** |
| `src/components/connection/connection-rule-dialog.tsx` | ✗ | ✓ | **真新增** |
| `src/utils/noop.ts` | ✓ | ✓ | 早就存在，**不是新增** |

### 2.3 我们独有的、上游**从未有过**的文件（合并时不要被覆盖/误删）

```
src/ohos/shim.ts                  ← 我们的兼容层（上游不存在，必须在 main.tsx 首行 import）
src/services/pending-selection.ts ← 我们的乐观选择（use-render-list 依赖它）
src/services/delay.test.ts        ← 上游已删；我们保留与否要定（见 2.4）
```

### 2.4 `delay.test.ts`：上游删了，但我们**保留反倒更安全**

`delayManager` 在 `use-render-list.ts` 里被 import（我们保留了 chain 模式的**旧** `useEffect`，
见 §3.2）。删掉 `delay.test.ts` 只影响 `vitest`（`npm test`），不影响 `vite build`。
**结论**：可以跟着上游删；但如果 D 批要用它做回归，就先留着——**这不是「必须删」项**，交接 §3.3 写得像硬要求了。

### 2.5 §4.1 的冲突**集合是准的**（16 个一个不差），但「我们的补丁」描述有 2 处错

先说好消息：我用脚本算出的真实冲突集**正好等于** §4.1 的 16 行：

```
ip-info-card.tsx / system-info-card.tsx / profile-item.tsx / profile-more.tsx
use-render-list.ts / controller-viewer.tsx / layout-viewer.tsx / setting-system.tsx
setting-verge-advanced.tsx / setting-verge-basic.tsx / proxy-control-switches.tsx
main.tsx / bindings.ts / cmds.ts / delay.ts / notice-handlers.ts
```

**没有多列、没有漏列**，这一节可以放心照做。但「我们的补丁」那两列表述要修：

**但 §4.1 的「我们的补丁」描述有 2 处错**：
1. `setting-verge-advanced.tsx` 里我们**真正的补丁是两处**：
   ① 「检查更新」行改成 `openExternalUrl('.../releases')`（交接写的是「跳 Release」，对）
   ② 新增「导出日志」行（交接没提，但 §7.2 检查项里有）。
   **注意**：`onCheckUpdate` / `updateLastCheckTime` / `checkUpdate` import 现在**全是死代码**
   （`onCheckUpdate` 定义了没人用）——合并时顺手删掉，否则 `knip` / lint 会报。
2. `bindings.ts` 的 `NoticeStatus` 删 `'info'`：我核实过**上游 base 也没有我们发的值**，
   我们 `notice-handlers.ts` 里用的是 `showNotice.info()`（前端函数，不走 NoticeStatus 通道）——
   **交接的结论对，但理由要改成**「我们后端只发 `core_loading::*`，该值不在上游 NoticeStatus 枚举里，
   是**我们自己加的字面量**」。合并时要**保留**这两个值，否则 `emitNotice('core_loading::start')` 类型报错。

### 2.6 §4.2 locale：只有 4 个文件要手工合，但**其余 39 个必须整取**

我核实：11 种语言（`ar/de/es/fa/id/jp/ko/ru/tr/tt/zhtw`）+ `pt` 的 locale 我们**一个字都没改**，
**39 个整取没问题**。只有 `en/{home,settings}.json` 和 `zh/{home,settings}.json` 有补丁：
- `home.json` 的补丁是 **`lastCheckUpdate` 文案**（「最后检查更新」→「检查更新」），
  **不是**交接写的「检查更新改跳 Release」（那是 `setting-verge-advanced.tsx` 的补丁）。
- `settings.json` 的补丁是 **`exportLogs` + `logsExported` + `logsExportFailed`** 三个 key（交接说 2 个，实际 3 个）。
- `pt/profiles.json` 上游有 1 行改动，我们没改 → **整取**（交接没列，属 §2.1 的漏）。

### 2.7 generated i18n 两个文件的合并顺序要**反过来**

交接 §4.2 说「先整取生成文件，再把我们缺的 key 加进去」——**顺序对**，但要补一句：
我们相对 base 只多这 3 个 key（`logsExportFailed` / `logsExported` / `exportLogs`），
**合并后必须 `git diff` 确认这 3 个 key 还在**，否则设置页那一行会显示成 key 本身。

### 2.8 §4.5 `delay.ts` 的合并要**多留一格**

交接说「上游为底 + 并发 10→6 + 插 canBatch 分支」。我核实我们的 `delay.ts` **确实还没有 `onRetry`/`detached`**
（`grep -c "onRetry|detached"` = 0），所以合并 = 全量接受上游 + 重放我们 2 处，**这条是对的**。
**但要补一条**：上游删掉了 `export type { CheckOptions }`（`update.ts` 里也删了 `CheckOptions` 的再导出），
我们树里还有 `export type { CheckOptions }`（`services/update.ts:53`）——**合并时要一起删**，
否则「导出不存在的东西」编译错。

---

## 3. 关于 N2（D2 自动跟随父组）的可行性核对

交接 §6 D2 给的伪代码里有几处**和我们代码不符**，必须改：

| 交接写的 | 实际 | 影响 |
|---|---|---|
| `AppBridge.readProxies()` | **不存在** | 要用 `MihomoBridge.call(GET, '/proxies')` 或 `AppBridge.buildProxyView()` |
| `AppBridge.applyProxySelection(group, name, false)` | 存在，但**是 private**（`AppBridge.ets:1830`） | 需改成 `static` 或新增入口 |
| `AppBridge.enqueueProxyTask(group, fn)` | 存在（`1811`），**private** | 同上 |
| `AppBridge.recordSelection(group, node)` | 存在（`1175`），**private** | 同上 |
| `GROUP_TYPES` 含 `'Smart'` | 上游 Rust `global_exit_target` 的可见组是 `Selector\|URLTest\|Fallback\|LoadBalance`（**无 Relay、无 Smart**） | C4 若用我们的 `GROUP_TYPES` 会把 Relay/Smart 也选上，**与上游不一致** |
| `rules_reach` 需要 `rules` 的 `proxy` 字段 | 我们 `get_rules` 返回的是裸内核结构，**字段名是 `proxy`（小写）**，需核对 `MihomoBridge.get_rules` 是否保留 | 不改就会 `undefined == groupName` 永远 false → **每次都切父组**（这正是交接自己担心的「界面乱跳」） |

**另外**：上游 `parent_selector()` 的判定是 **`type == "select"`（小写，YAML 原文）**，
而内核 `/proxies` 里的 `type` 是 **`Selector`（首字母大写）**。交接伪代码直接拿 `/proxies` 的 type 比 `'Selector'`，
**必须同时用 runtime yaml 的 `proxy-groups` 顺序**（上游就是这么做的），否则「第一个父 select 组」的**顺序**会不同。

**我的建议**：D2 放最后做，且**第一版只做「选节点后检查 GLOBAL 是否还是内置项」**（即 C4），
把完整的 `follow_group_selection` 留到 D2b。理由：C4 是「选了没用」的**真 bug**（流量根本没走代理），
D2 是「选了不彻底」的**体验优化**，风险和收益比差一个量级。

---

## 4. 关于 C5（GLOBAL-only 订阅）

交接 §5 C5 说「合并批次 B 之后要确认 fallback 还在」。我核实：
- 上游 target `use-render-list.ts:172-190` 的 fallback **就是原样保留**：
  `return proxyView.groups.length || !proxyView.global ? proxyView.groups : [proxyView.global]`；
- 我们树里这段**也在**（`228-232`），语义一致。
- **但真正的风险不在 fallback**，而在**我们替换成了 `list = [global, ...proxyView.groups]`**：
  当订阅只有 GLOBAL 时，`proxyView.groups` 为空 → `list = [global]`，**结果一样**，OK。
- **真正的坑**：`groups.length === 0 && global === null` 时上游返回 `[]`（空数组），
  我们 `if (!global) return []` 也在——**两边一致**。**这条交接判断是对的，可以放心。**

---

## 5. 商定板（UPSTREAM-DISCUSSION.md）的答复

### 商定 1 · `plugin-http` 要不要升 2.10.0 → **同意不升**

补充一条实证：`webapp/node_modules/@tauri-apps/plugin-http/dist-js/index.js` **2.8.3 里 `proxy` 已经在转发**
（`line 103-110`：`clientConfig: { ..., proxy, ... }`），所以「读不到 proxy」**不是版本问题，是我们 `HttpPlugin.ets` 没解析**。
**升版本解决不了这个 bug，反而可能改协议**——同意不升，用 2.8.3 修。

同时纠正交接 §9 的一句话：`clientConfig` 的形状不是 `{ all: ... }`，`fetch(url, init)` 里 `init.proxy` **原样透传**，
Rust 侧才解释成 `Proxy { all | http | https }`。所以我们在 `HttpPlugin.ets` 里要解析的是
**`config['proxy']` 的 `all`/`http`/`https` 三选一**，且 `all` 既可能是字符串也可能是对象（`.d.ts` 已确认）。

### 商定 2 · 改坏的订阅文件要不要拦 → **同意「先轻量 + 补 `.bak`」，但实现换成 §1 H4 的 A'**

补充实证（比交接更硬的证据）：
- `ProfileStore.writeContent()` 确实只有 `FsUtil.writeText`，**无 `.bak`**（`ProfileStore.ets:249`）；
- 带备份的是 `FsUtil.writeTextSafely`（`FsUtil.ets:69`），`profiles.json` / `verge.json` 都走它；
- **调用点核实**：交接说「只有 1 处是用户手写」，我复核后是 **7 处**（不是 5 处也不止 1 处）：
  ```
  AppBridge.save_profile_file        ← 用户手写（要 .bak）
  ProfileStore.createCompanion       ← 系统
  RuntimeConfig 写全局 Merge 模板    ← 系统
  ProfileStore 切换 profile 写盘     ← 系统
  ProfileStore.download              ← 系统（这里也可能覆盖用户的修改！）
  ProfileStore.writeContent 被 groups/proxies/rules 编辑器间接调用  ← 用户手写（走 save_profile_file）
  AppBridge.patch_profile(?)         ← 待主对话确认
  ```
  **所以 `safe=true` 不能只传 1 处**：`groups-editor-viewer` / `proxies-editor-viewer` / `rules-editor-viewer`
  三个编辑器最终都走 `saveProfileFile` → `save_profile_file`，**1 处就够**；
  **但 `download` 也会覆盖**（更新订阅时用户的本地手改会丢），建议 `download` 也加 `.bak`。

### 商定 3 · D1/D2/D3 顺序 → **同意 D1 → D2 → D3，但 D2 拆两步（先 C4）**

理由见 §3 末尾。补充：D3 的「删 foxact/foxts」**不是独立批**，它必须在批次 A 整取完
（`use-local-storage.ts`、`states.ts`、`api.ts` 都换掉了 foxact/foxts）**之后**才能删干净，
否则 `main.tsx` 的 `ComposeContextProvider`（foxact）会被漏掉——我核实 `main.tsx` 上游改成了
不用 foxact 的写法（+15/−18），属批次 A/B 的合并内容，**这条交接 §6 D3 说得对，只是顺序要钉死在 A/B 之后**。

---

## 6. 给交接的 6 条「新增待核验」

| # | 问题 | 我的核对结论 |
|---|---|---|
| Q11 | `tldts` 是不是必需？ | **是**。`connection-rule.ts:67` 用 `await import('tldts')` 动态加载。我们 `vite.config.mts` 是 `base: './'` + `root: 'src'`，动态 chunk 会输出到 `assets/`，`LocalServer` 对 `assets/*.js` 有 MIME 映射（`LocalServer.ets:21`），**能服务**。但**必须验证**：chunk 名带 hash，`mimeOf` 按扩展名判断，`.js` → `text/javascript`，OK。 |
| Q12 | `validator` 依赖在不在？ | **在**（`webapp/package.json:89`，`^13.15.35`），`connection-rule.ts` 用 `isFQDN/isIP/isIPRange`，无需新装。 |
| Q13 | `js-yaml` 版本够不够？ | 我们装的是 **5.5.0**（`package.json` 声明 `^5.4.2`，上游也是 `^5.4.2`），`dump`/`load`/`loadAll` 都在。**够用**。 |
| Q14 | `localStorage` 覆盖安装后是否保留（交接 Q5）？ | **有硬风险**：我们的页面 origin 是 `http://127.0.0.1:<随机端口>`（`LocalServer.start(preferredPort + i)`，**端口冲突时会 +1**）。`localStorage` 按 origin 隔离 → **端口一变，所有 UI 偏好（含 `use-local-storage` 新引入的）全部丢失**。`Mac/Windows` 是固定 `tauri://localhost`，没有这个问题。建议批次 A 之前先**固定用 45123**（`LOCAL_SERVER_PORT`，现在已是首选，只是 `attempts=16` 会漂移）→ 改成「首选失败就报错」或「端口参与 localStorage 迁移」。**这条交接没提，但会影响 Q5 的答案。** |
| Q15 | 内核 `/configs` 的 `authentication` 到底给什么（交接 Q3b）？ | **只给用户名**（源码三层证据见 §1 H3）。**建议改 C1(c) 实现**。 |
| Q16 | `save_profile_file` 的 `ValidationOutcome` 我们返回什么形状？ | 我们现在恒返回 `{status:'valid'}`（`AppBridge.ets:2108-2110`）。前端 `cmds.saveProfileFile` 只看 `.status === 'valid'`（`cmds.ts:76`），**形状够用**；D1 要 `invalid` 时带 `kind`/`message`，需按 `bindings.ts:1113` 的四态补齐（`valid`/`invalid`/`skipped`/`busy`）。 |

---

## 7. 我自己会先做的事（不进这次上游合并）

我手上有 2 个**真机已确认**的待验证项，会在这批之前/之后单独处理，**不占用批次 A/B/C/D**：

1. 托盘 IP 刷新（`36210da`）——已改代码，**待主人真机复测**；
2. 四项适配（`d067e29`）——TUN 入口/控制器/托盘图标/标题栏，**待真机复测 + 主对话复核（REV-001）**。

上游合并开始前，**建议先让主人把这两个 HAP 验掉**，否则真机一旦出问题，分不清是我们的改动还是上游的改动。

---

## 8. 一句话总结

> **交接的方向和分批框架我全票同意，先按 §1 修 H1（批次 A 清单要从 26 扩到 79+39）、H2（删掉 `useProxiesData(true)` 那条）、
> H3（C1(c) 结论反过来 + `HttpProxy` 已支持 username/password，不用手拼头）、H4（D1 校验走「前端 js-yaml 预检 + `.bak` + reload 失败回滚」），
> 再开工。另外 Q14 的 `localStorage` 端口漂移问题，建议批次 A 之前先钉死端口。**
> 商定板 3 项：1 ✔不升 / 2 ✔先轻量（实现换 A'）/ 3 ✔D1→D2→D3（D2 先只做 C4）。