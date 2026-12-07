# 上游跟进交接（2026-12-07）

> **收件人**：Bug 修复对话
> **发件人**：上游跟进对话（`upstream`）
> **上游目标**：`clash-verge-rev/clash-verge-rev` `dev` = `c6ef6771`（`v2.5.10-175`，2026-12-06）
> **我方基线**：`b3da333b`（`v2.5.10-65`，2026-11-13）
> **总差距**：110 个提交，其中 35 个碰前端 `src/`
>
> 前置文档：[UPSTREAM-ASSESSMENT-2026-12-06.md](UPSTREAM-ASSESSMENT-2026-12-06.md)（评估稿，含逐条分析）
> 本文是**可执行的分工方案**，评估稿是**依据**。

---

## ⚠️ 本文的修正版已出，先读回执再开工

Bug 对话对本交接做了逐条核对，**发现 4 条阻断级硬伤**（批次 A 漏 53 个文件、
`useProxiesData(true)` 写反、C1 病因不准、D1 校验路线）和 8 处事实偏差。
我已逐条独立验证并**全部确认成立**，见
[HANDOFF-UPSTREAM-REPLY-2026-12-07.md](HANDOFF-UPSTREAM-REPLY-2026-12-07.md)。

**开工前必须按回执执行**：
- 批次 A 清单改用回执 §1 H1 的**脚本生成**（115 整取 + 3 新增），不要手写清单；
- 批次 B 删掉「显式传 `useProxiesData(true)`」（回执 §1 H2）；
- C1(c) 认证改走 `HttpProxy.username/password`（API 12+，SDK 已确认），
  密码从 `get_runtime_yaml` 反查——`/configs` 只给用户名（回执 §1 H3，mihomo 源码三层证据）；
- D1 校验走 A'（前端 js-yaml 预检 + `.bak` + reload 失败回滚），**✅ 已实现**（`33dd5df`）；
- 批次 A 之前先钉死 LocalServer 端口（Q14，✅ 已实现：`33dd5df`）。

其余事实修正（use-head-state 真实路径、noop.ts 非新增、locale 39 个整取、
generated i18n 合并后必须 diff 确认 3 个 key、delay.ts 合并删 `CheckOptions` 再导出等）
照回执 §2 执行。

## 0. 指导原则（主人 2026-12-07 定）

> **上游的内容，如果不是鸿蒙的硬限制，能跟就跟。**

据此得出的判定标准，只有下面这些算「不跟」：

| 不跟的理由 | 具体项 |
|---|---|
| **鸿蒙没有对应能力** | 系统代理、开机自启、静默启动、应用内更新、服务模式、启动脚本、DevTools、内核在线升级 |
| **平台专属** | Windows 服务/NSIS、macOS 签名/标题栏、Linux OpenRC/托盘 |
| **我们的架构不是 Rust** | 所有 `src-tauri/` 下的 Rust 重构（我们是 ArkTS + Go bridge） |
| **主人明确要求的产品差异** | 全局模式「GLOBAL + 所有组」、TUN 固定 mips/MTU 1400、测速 ≤24/并发 6、切节点乐观上屏 |
| **我们不解析 YAML** | REALITY short-id 数字误读（YAML 由 mihomo Go 侧解析） |

**除此之外全部跟。** 包括之前评估稿里标「可跟可不跟」的，按主人这次的指示一律归入「跟」。

---

## 1. 工作分工

| 角色 | 负责 | 不负责 |
|---|---|---|
| **Bug 修复对话** | `webapp/src` 全部前端改动、ArkTS 侧实现、构建、真机验证 | 不改上游基线引用、不动 `webapp/package.json` 之外的依赖 |
| **上游跟进对话（我）** | 上游 clone 维护、补丁清单核对、冲突裁决、复杂 ArkTS 语义（N2 自动跟随组） | 不重复做前端逐文件拷贝（避免两边同时改同一文件） |

**协作方式**：

1. Bug 对话按本文分批执行，每批完成后在 `journal/bugfix.md` 留记录；
2. 遇到**冲突裁决不了**或**改法不确定**，直接问我，不要自己猜；
3. 每批完成后我复核一遍 diff（重点看有没有把我们的补丁弄丢）；
4. 每批都出 HAP，交主人真机验证。

**文件写作用域**：同一批内，`webapp/src/**` 归 Bug 对话独占；我先不动，只在复核时读。

---

## 2. 分批计划总览

| 批次 | 内容 | 风险 | 预估 | 交付 |
|---|---|---|---|---|
| **A** | 纯前端整取（我们没改过的文件）+ 3 个新文件 | 低 | 0.5 天 | HAP-A |
| **B** | 我们改过的 12 个文件手工合并 | **中高** | 1 天 | HAP-B |
| **C** | ArkTS 侧 8 项实现（IP 卡片、订阅限制、全局模式、Muse AI 等） | 中 | 2 天 | HAP-C |
| **D** | 大功能：连接详情配规则（N1）+ 自动跟随父组（N2）+ 框架级（去 foxact/性能） | **高** | 3–4 天 | HAP-D |

**建议节奏**：A+B 一起做（都是前端，出 HAP 后主人能看到大部分变化），
C 单独一批（要改 ArkTS，需重编内核的可能没有，主要是 ArkTS 编译），
D 拆成 D1（N1 连接规则）/ D2（N2 自动跟随）/ D3（框架级）三个小批。

---

## 3. 批次 A：纯前端整取（低风险）

### 3.1 直接覆盖的文件（我们从未改过，`git diff` 已确认 SAME）

从上游 `c6ef6771` 整文件取：

```
src/services/api.ts
src/services/states.ts
src/services/preload.ts
src/services/i18n.ts
src/services/update.ts
src/hooks/use-clash-log.ts
src/hooks/use-connection-setting.ts
src/hooks/use-editor-document.ts
src/hooks/use-head-state.ts
src/utils/noop.ts
src/providers/app-data-context.ts
src/providers/app-data-provider.tsx
src/types/proxy-view.ts
src/components/connection/connection-detail.tsx
src/components/connection/connection-row-item.tsx
src/components/connection/connection-table.tsx
src/pages/connections.tsx
src/pages/logs.tsx
src/pages/profiles.tsx
src/components/home/current-proxy-card.tsx
src/components/profile/groups-editor-viewer.tsx
src/components/setting/mods/misc-viewer.tsx
src/components/setting/mods/tunnels-viewer.tsx
```

### 3.2 新增文件（上游新加，我们直接拿）

```
src/hooks/use-local-storage.ts        ← 替代 foxact/use-local-storage（148 行）
src/utils/noop.ts                     ← 替代 foxts（若上游 baseline 已有则不用）
src/components/connection/connection-rule.ts        ← N1 的纯函数层（163 行）
src/components/connection/connection-rule-dialog.tsx ← N1 的对话框（525 行）
```

### 3.3 需要删的文件

```
src/services/delay.test.ts            ← 上游删了（3eb6883e）
```

### 3.4 i18n 与 locales

上游新增了 `connections.ruleDialog.*`（14 种语言各 36 行）和
`home.components.currentProxy.*`（各 3 行）。**全部整文件覆盖**：

```
src/locales/*/connections.json     （14 个文件，新增 ruleDialog 段）
src/locales/*/home.json            （14 个文件，新增节点卡文案）
src/locales/*/settings.json        （14 个文件，少数改动）
src/types/generated/i18n-keys.ts
src/types/generated/i18n-resources.ts
```

> ⚠️ 注意：我们的 `src/locales/{en,zh}/home.json` 有补丁（「检查更新」文案），
> `{en,zh}/settings.json` 有补丁（「导出日志」按钮）。
> 这四个文件**不能整取**，见 §4.2。

### 3.5 其它纯前端修复（随上面文件一起带进来）

| 项 | 落在哪个文件 |
|---|---|
| F9 窄窗节点名挤压 | `current-proxy-card.tsx` |
| F10 断开链式代理保留选择 | `proxy-chain.tsx`（**注意**：这个我们没改过，整取） |
| F11 连接表头换行 | `connection-table.tsx` |
| F13 详情按钮偏移 | `connection-detail.tsx` |
| F14 链式代理顺序 | `types/proxy-view.ts` |
| O2 筛选条件保留 | 基线已有 |
| O4 hover 高亮 | 多个 setting 组件（整取） |
| O5 节点卡沿规则链 | `current-proxy-card.tsx` |
| P1 日志页倒序不 reverse | `pages/logs.tsx` |
| P2 连接页按需构建行视图 | `connection-*.tsx` |

### 3.6 批次 A 的验收

```bash
cd codes/ClashVerge_OHOS
sh scripts/build-web.sh        # 必须前台，产物 275 文件左右
sh scripts/build-hap.sh
```

- 前端构建通过；
- HAP 构建通过；
- **重点回归**：首页、代理页、订阅页、连接页、日志页、设置页能打开不白屏。

> ⚠️ 批次 A 做完**先不要跑真机**，因为 `useProxiesData(active)` 的新签名会影响批次 B 的
> `use-render-list.ts`；两批一起出 HAP 更省事。

---

## 4. 批次 B：手工合并我们改过的 12 个文件（高风险）

### 4.1 冲突严重度排序（按上游改动量）

| 严重度 | 文件 | 上游改动 | 我们的补丁 | 合并策略 |
|---|---|---|---|---|
| 🔴 **最高** | `services/delay.ts` | +30（超时重测 + 槽位释放） | +40（整组测速 + 并发 6） | 以上游为底，重放我们 2 处 |
| 🔴 **最高** | `components/proxy/use-render-list.ts` | +114/−72（4 个提交） | +26（GLOBAL 列表 + 乐观选择） | 手工合并，见 §4.3 |
| 🔴 **高** | `profile/profile-item.tsx` | +194/−186（几乎重排全文） | 2 处 `IS_OHOS` 提示 | 以上游为底，重加 2 处 |
| 🟡 中 | `services/bindings.ts` | +16/−4 | 命令名对齐 | 手工合，见 §4.4 |
| 🟡 中 | `setting/mods/layout-viewer.tsx` | +27（图标延迟加载） | `prefer_system_titlebar` | 手工合 |
| 🟡 中 | `setting/mods/controller-viewer.tsx` | +22（复制提示计时器） | 隐藏开关 + 真配置 | 手工合 |
| 🟢 低 | `main.tsx` | +15（Provider 重写） | 首行 `import './ohos/shim'` | 手工合（1 行） |
| 🟢 低 | `home/ip-info-card.tsx` | +22（去 foxact） | `staleTime` 30s | 手工合（3 行） |
| 🟢 低 | `services/cmds.ts` | +6/−4（日志正则提常量） | `copyClashEnv` 等 | 手工合 |
| 🟢 低 | `services/notice-handlers.ts` | −3 | `core_loading` 提示 | 手工合 |
| 🟢 低 | `setting-verge-basic.tsx` | +1/−1 | ENV_OPTIONS 扁平化 | 手工合 |
| 🟢 低 | `setting-verge-advanced.tsx` | +4/−4 | 检查更新跳 Release | 手工合 |
| 🟢 低 | `setting-system.tsx` | +4/−9 | `IS_OHOS` 系统代理置灰 | 手工合 |
| 🟢 低 | `shared/proxy-control-switches.tsx` | +1/−1 | 隐藏 TUN 齿轮 | 手工合 |
| 🟢 低 | `profile/profile-more.tsx` | +5/−2 | `IS_OHOS` 脚本提示 | 手工合 |
| 🟢 低 | `home/system-info-card.tsx` | +1/−1 | 检查更新行 | 手工合 |

### 4.2 不能整取的 4 个 locale 文件

| 文件 | 上游改动 | 我们的补丁 | 处理 |
|---|---|---|---|
| `locales/en/home.json` | +3（节点卡文案） | 「检查更新」改跳 Release | 以上游为底，把我们那条文案加回去 |
| `locales/zh/home.json` | 同上 | 同上 | 同上 |
| `locales/en/settings.json` | +2/−1 | 「导出日志」按钮 + 提示 | 以上游为底，加回 2 个 key |
| `locales/zh/settings.json` | 同上 | 同上 | 同上 |

> 这两个 key 的名字在 `types/generated/i18n-keys.ts` 里也要同步补——
> 但上游生成文件我们拿的是整份完整的，所以**先整取生成文件，再把我们缺的 key 加进去**。

### 4.3 `use-render-list.ts` 合并细则（最麻烦的一个）

**上游改了什么**（4 个提交，+114/−72）：

1. `39ea2cee`：**删掉整段 chain 模式自动测速**（`chainOccurrencesRef` + `useEffect` + `CHAIN_DELAY_GROUP` 相关）；
2. `9f7b390c` / `1b212f9a` / `48eab2c2`：性能优化 —— `GroupCache` 增加 `group` / `occurrences` / `projected` 缓存，
   延迟按快照身份比较而不是值比较。

**我们改了什么**（+26）：

1. 全局模式渲染 `[GLOBAL, ...proxyView.groups]`（而非上游的 `[GLOBAL, 当前组]`）；
2. GLOBAL 在全局模式下可折叠（`isFlat` 判断加了 `mode !== 'global'`）；
3. 接入乐观选择 `pending-selection`（`useSyncExternalStore` + `getPendingSelection`）。

**合并步骤**：

```
① 以上游 c6ef6771 版本为底（它已经删掉了自动测速，我们也不用保留）
② 加回 useSyncExternalStore + pending-selection 的 import
③ 在 selectRenderGroups 的 useMemo 里：
   - 保留我们的 list 逻辑（global 模式 → [global, ...groups]）
   - 末尾加 pending 覆盖：return list.map(group => { ...now: pendingName })
   - deps 加 pendingVersion
④ isFlat 判断保留我们的：group.name === global?.name && mode !== 'global'
⑤ 删除 chainOccurrencesRef / chainDelayGroup / chainDelayKey / 那个 useEffect
   （上游已删，我们也跟着删 —— 这个自动测速本来就是上游修掉的卡顿源）
⑥ 检查 useProxiesData() 调用：上游新签名是 useProxiesData(active = true)，
   我们这里必须显式传 true（否则不注册消费者 → 代理页停止 15s 刷新）
```

**关键判据**：
- 全局模式下代理页必须显示 `GLOBAL` + **所有组**（主人的硬要求）；
- GLOBAL 在全局模式下能折叠；
- 点节点立即上屏（乐观选择生效）；
- 代理页的延迟数字会持续更新（说明 `useProxiesData(true)` 生效）。

### 4.4 `bindings.ts` 合并细则

上游改动只有 3 处：

1. `DownloadEvent` 增加 `'Installing'` 事件（3 处类型联合）—— 整取；
2. `IVerge` 增加 `auto_switch_selector_group: boolean | null` —— 整取；
3. `NoticeStatus` **删掉 `'info'`** —— ⚠️ **需要检查我们有没有发 `'info'`**。

> 检查结果：我们 `AppBridge.emitNotice(status)` 只发前端定义过的 notice 码，
> `showNotice.info()` 是前端自己调的（不走 notice 通道），所以删掉 `'info'` 对我们**无影响**。
> 但合并后要 `rg "'info'" webapp/src` 确认一遍。

**我们的补丁**：命令名对齐 ArkTS 实现。上游命令表**没有新增也没有删除**（89 → 89，已核实），
所以这块合并不冲突，保留我们的版本即可。

### 4.5 `delay.ts` 合并细则

**上游改了什么**（`3eb6883e`）：

```ts
// measureDelay 内部：超时则重试一次
const attempt = () => Promise.race([this.unifiedDelayCheck(...), timeoutPromise])
let result = await attempt()
if (classifyDelay(result.delay, timeout) === 'timeout') {
  onRetry?.()
  result = await attempt()
}

// checkListDelay：重试会释放槽位
let detached = 0
await this.measureDelay(currMember, group, timeout, () => {
  if (detached >= actualConcurrency) return
  detached++
  next = help()
})
if (next) detached--
return next ?? help()
```

**我们改了什么**：

1. `actualConcurrency` 从 `Math.min(..., 10)` → `Math.min(..., 6)`；
2. `canBatch` 分支：成员全是节点、≤24 个、非 chain 组时走 `delayGroup(group, url, timeout)`。

**合并**（两处不冲突）：

```
① 以上游为底
② 改 actualConcurrency 的 10 → 6（一行）
③ 在 `try {` 之后、`const promiseList` 之前插入 canBatch 分支（原样搬我们的代码）
④ 确认 detached 计数：整组分支直接 return，走不到 detached 逻辑，无冲突
```

**验证**：真机上切节点必须跟手（<500ms 响应），大组测速不能让内核卡死。

### 4.6 `profile-item.tsx` 合并细则

上游 `b0d0b9a9` 把整个文件重排了（+194/−186），但**语义改动很小**（主要是
`setState` 改函数式、`useCallback` 稳定身份）。

**我们的补丁只有 2 处**：

```tsx
// 位置 1：菜单项定义（有两处几乎一样的代码块）
{
  label: menuLabels.extendScript,
  handler: IS_OHOS ? onScriptUnsupported : onEditScript,
  disabled: IS_OHOS ? false : !option?.script,
}

// 位置 2：新增函数
const onScriptUnsupported = () => {
  setAnchorEl(null)
  showNotice.info('鸿蒙暂不支持执行扩展脚本（本机没有 JS 引擎）...')
}
```

**合并方法**：以上游为底，用 `rg -n "extendScript"` 找到两处，按上面替换；
再把 `onScriptUnsupported` 函数加进去（放在 `onEditScript` 附近）。

### 4.7 批次 B 的验收

```bash
sh scripts/build-web.sh && sh scripts/build-hap.sh
```

- 构建通过；
- `rg 'ohos/shim' src/main.tsx` 第一行；
- 代理页全局模式显示正确；
- 订阅页「更多」菜单的「扩展脚本」点击有提示（不是灰的）；
- 设置页「检查更新」跳 Release；
- 设置页「导出日志」按钮还在。

---

## 5. 批次 C：ArkTS 侧实现（8 项）

> 这一批要改 `entry/src/main/ets/**`，**不涉及内核重编**（除非 D1 用 Go 校验）。

### C1 【F16】首页 IP 卡片走真实出口（**优先级最高**）

**问题**（两个既有 bug 叠加，真机上 IP 显示的是直连地址而不是节点出口）：

1. `MihomoBridge.ets:334` 的 `plugin:mihomo|get_base_config` 返回**内核原始 kebab-case**
   （`mixed-port`），前端 `BaseConfig` 类型要 camelCase（`mixedPort`）→ `mixedPort` 恒 `undefined`；
2. `HttpPlugin.ets:56-86` 的 `plugin:http|fetch` **完全不读 `clientConfig.proxy`** → 请求走直连。

**改法**：

**(a) `MihomoBridge.ets` 的 `get_base_config` 加 kebab→camel 归一化**

```ts
private static readonly BASE_CONFIG_KEYS: Record<string, string> = {
  'port': 'port', 'socks-port': 'socksPort', 'redir-port': 'redirPort',
  'tproxy-port': 'tproxyPort', 'mixed-port': 'mixedPort',
  'allow-lan': 'allowLan', 'bind-address': 'bindAddress',
  'log-level': 'logLevel', 'unified-delay': 'unifiedDelay',
  'interface-name': 'interfaceName', 'routing-mark': 'routingMark',
  'tcp-concurrent': 'tcpConcurrent', 'find-process-mode': 'findProcessMode',
  'geodata-loader': 'geodataLoader', 'geosite-matcher': 'geositeMatcher',
  'global-ua': 'globalUa', 'etag-support': 'etagSupport',
  'keep-alive-interval': 'keepAliveInterval', 'keep-alive-idle': 'keepAliveIdle',
  'disable-keep-alive': 'disableKeepAlive', 'inbound-tfo': 'inboundTfo',
  'inbound-mptcp': 'inboundMptcp', 'geo-auto-update': 'geoAutoUpdate',
  'geo-update-interval': 'geoUpdateInterval', 'geodata-mode': 'geodataMode',
  'authentication': 'authentication', 'tun': 'tun', 'mode': 'mode',
  'ipv6': 'ipv6', 'sniffing': 'sniffing',
  // …其余字段不在此表里就原样透传
};
```
遍历 `/configs` 返回的对象，按表映射 key；表里没有的保持原名。
`fallback` 分支也改成 camelCase。

**(b) `HttpPlugin.ets` 支持 `clientConfig.proxy`**

已核实 `@tauri-apps/plugin-http@2.8.3` 的 `Proxy` 类型形状：

```ts
interface Proxy { all?: string | ProxyConfig; http?: ...; https?: ... }
interface ProxyConfig { url: string; basicAuth?: { username: string; password: string }; noProxy?: string }
```

实现：

```ts
// FetchEntry 增加字段
proxyUrl: string = '';
proxyAuth: string = '';   // 已编码的 "user:pass"

// fetch 解析：
const proxyRaw = config['proxy'];
if (proxyRaw !== null && typeof proxyRaw === 'object') {
  const p = proxyRaw as Record<string, Object | null>;
  const all = p['all'];
  let target: Record<string, Object | null> | null = null;
  if (typeof all === 'string') { entry.proxyUrl = all as string; }
  else if (all !== null && typeof all === 'object') {
    target = all as Record<string, Object | null>;
    const u = target['url'];
    if (typeof u === 'string') entry.proxyUrl = u as string;
    const auth = target['basicAuth'];
    if (auth !== null && typeof auth === 'object') {
      const a = auth as Record<string, Object | null>;
      if (typeof a['username'] === 'string' && typeof a['password'] === 'string') {
        const b64 = new util.Base64Helper()
          .encodeToStringSync(HttpPlugin.utf8(`${a['username']}:${a['password']}`));
        entry.proxyAuth = b64 as string;
      }
    }
  }
}

// perform() 里：
if (entry.proxyUrl.length > 0) {
  const m = /^(?:https?|socks5):\/\/([^:/]+):(\d+)/.exec(entry.proxyUrl);
  if (m !== null) {
    options.usingProxy = { host: m[1], port: Number(m[2]), exclusionList: [] };
    if (entry.proxyAuth.length > 0) {
      header['Proxy-Authorization'] = `Basic ${entry.proxyAuth}`;
    }
  }
}
```

**依据**（HarmonyOS 官方文档）：
- `HttpRequestOptions.usingProxy: HttpProxy { host, port, exclusionList }`（API 10+）；
- `HttpProxy` **没有** basicAuth 字段 → 必须用 `Proxy-Authorization` 请求头；
- `util.Base64Helper` 我们 `WebDavService.ets:47` 已在用。

**(c) 顺带修 `authentication` 密码反查**

上游逻辑：`/configs` 的 `authentication` 字段是 `string[]`，格式 `"user:pass"` 或只有 `"user"`。
mihomo 源码 `config/config.go:735` 是 `parseAuthentication`，返回 `[]string` 原样。

我们实测：**`/configs` 返回的就是完整 `user:pass`**（mihomo 不做脱敏），
所以上游注释说的「only exposes usernames」是上游 Rust 侧的额外处理。
→ **我们不需要反查，直接解析 `authentication` 里的 `user:pass` 即可**。
（但要在真机上确认一次，见 §8 Q3b。）

### C2 【F4】订阅下载 4 MiB 上限

**改 `profiles/ProfileStore.ets` 的 `download()`**：

```ts
// 下载后、写盘前
const MAX_PROFILE_BYTES = 4 * 1024 * 1024;
if (result.body.length > MAX_PROFILE_BYTES) {
  return `订阅响应超过 4 MiB（${result.body.length} 字节），可能不是有效的订阅`;
}
```

> **为什么是事后判断而不是事前限制**：查了 HarmonyOS 文档，
> `@ohos.net.http` 的 `maxLimit` 在 **API 23+ 默认 50MB**，可设到 100M；
> 我们是 API 26，默认就是 50MB，所以**不需要设 maxLimit**，直接在拿到 body 后判断即可。
（如果能确认 `maxLimit` 可设到 4MiB，也可以设，但没必要——订阅超过 4MiB 本身就是异常。）

### C3 【F5】订阅名兜底

**改 `AppBridge.ets` 的 `nameFromUrl()`**：

```ts
private static nameFromUrl(url: string): string {
  const clean = url.split('?')[0];
  const parts = clean.split('/');
  const last = parts.length > 0 ? parts[parts.length - 1] : '';
  if (last.length > 0) return last;
  // 上游：文件名取不到时用 host
  const m = /^https?:\/\/([^/:]+)/.exec(clean);
  return m !== null ? m[1] : 'Remote File';
}
```

**更好的版本**（对齐上游 `subscription_filename`）：
优先 `Content-Disposition` 的 `filename*` / `filename`，其次 URL 最后一段，最后 host。
我们 `HttpClient` 已经 collect 了响应头（`HttpClient.ets:115 collectHeaders`），
所以 `ProfileStore.download()` 里拿 `result.headers['content-disposition']` 就行。

> 注意：上游的 `filename` 只在**首次导入**时用作 name；
> 我们 `import_profile` 是**先 create 再 download**，名字在 create 时就定了。
> 要实现完整语义，得改成「先下载拿头 → 再 create(带 name)」。
> **建议先做轻量版**（URL 段 → host 兜底），完整版放 D 批。

### C4 【F6】全局模式自动离开 DIRECT/REJECT

**上游实现**（`config/profiles.rs:372 global_exit_target` + `feat/clash.rs:change_clash_mode`）：

切到 global 模式时，如果 `GLOBAL.now` 是内置项（DIRECT/REJECT/…），
自动选「GLOBAL 的 members 里第一个可见的组」（Selector/URLTest/Fallback/LoadBalance，且未 hidden），
没有组就选第一个非内置项。

**改 `AppBridge.ets`**：在 `patch_clash_mode` 里，切到 `global` 后加一步：

```ts
if (payload === 'global') {
  await AppBridge.ensureGlobalNotBuiltin();
}

private static async ensureGlobalNotBuiltin(): Promise<void> {
  const parsed = await AppBridge.readCoreConfig();   // /configs
  // 更合适的是读 /proxies 拿 GLOBAL 的 now + all
  const proxies = await AppBridge.readProxies();
  const global = proxies['GLOBAL'];
  if (global === null) return;
  const now = AppBridge.strOf(global['now']);
  if (['DIRECT', 'REJECT', 'REJECT-DROP', 'PASS', 'COMPATIBLE'].indexOf(now) < 0) return;
  // 找第一个可见组
  const all = global['all'] as string[];
  for (...) {
    const p = proxies[name];
    const type = AppBridge.strOf(p['type']);
    if (AppBridge.GROUP_TYPES.indexOf(type) >= 0 && p['hidden'] !== true) {
      await AppBridge.applyProxySelection('GLOBAL', name, false);
      return;
    }
  }
}
```

> ⚠️ 这条**和我们「GLOBAL + 所有组」的产品差异不冲突**——我们只改渲染列表，这条改的是选择逻辑。

### C5 【F8】代理组只有 GLOBAL 时的边界

上游 `proxy_view` 现在能处理「订阅里唯一的组叫 GLOBAL」或「没有代理组」。
我们 `buildProxyView` 已经把 GLOBAL 放在 `view.global`，
但 `view.groups` 会是 `[]`。前端 `use-render-list` 有 fallback（`groups.length || !global ? groups : [global]`），
**合并批次 B 之后要确认这段 fallback 还在**。

**验证方法**：用一个只有 `GLOBAL` 组的订阅，规则模式下代理页不能显示「未获取到代理信息」。

### C6 【F15】Muse AI 解锁地区

**我们现在的代码**（`MediaUnlockService.ets:400 checkMuse`）和上游**修复前**完全一样：

```ts
// 现在：先查 cloudflare trace 拿地区，再查 muse.ai
const trace = await MediaUnlockService.get('https://www.cloudflare.com/cdn-cgi/trace', port);
if (trace.code === 200) { ... region = ... }
```

**上游修复**（`3f7af9ab`）：直接删掉 region 查询，返回 `None`。
理由：muse.ai 是 Vercel 托管，没有自己的地区 trace；查 `www.cloudflare.com` 拿到的是
**那个域名在规则模式下走的代理组**的地区，不是 muse.ai 的实际出口，反而误导。

**改法**：把 `checkMuse` 里的 trace 段落删掉，`region` 恒为 `null`（`checked(..., null)`）。

### C7 【O6】延迟超时重测

随批次 B 的 `delay.ts` 合并一起完成（纯前端），**不需要额外 ArkTS 改动**。

### C8 【F3】关闭自动检查更新后手动检查弹窗空白

上游把 `checkUpdateSafe`（带 compare-versions 过滤）改成了直接 `check()`，
因为版本比较挪到了 Rust 侧（`src-tauri/src/lib.rs` 覆写了比较器）。

我们**没有 updater 后端**（`plugin:updater|check` 恒返回 null），所以：
- 弹窗空白的根因是 `use-update.ts` 拿到 null 后渲染了空弹窗；
- **改法**：检查 `use-update.ts` / `update-viewer.tsx`，拿到 null 时给明确文案
  「鸿蒙不支持应用内更新，请到 GitHub Release 下载」。

> 这条其实和「应用内更新 = 鸿蒙硬限制」相关。按主人指示，
> **这个功能本身不跟**，但「弹窗空白」这个 bug 要修——改成提示文案即可。

---

## 6. 批次 D：大功能（3 个独立小批）

### D1 【N1】连接详情配置规则

**依赖**：C1 完成（不需要 IP 卡片，但同属「前端拿到的数据要正确」这一类）。

**前置阻塞**：`save_profile_file` 恒返回 `valid`（KNOWN-ISSUES BUG-101）。
上游会校验 YAML 并**失败回滚**；我们不校验 → 用户点「保存规则」可能把 YAML 写坏。

**两步走**：

**第一步（必须先做）：给 `save_profile_file` 加校验**

轻量方案（建议先做，1–2 小时）：

```ts
// AppBridge.ets 的 save_profile_file
bridge.register('save_profile_file', async (args) => {
  const index = args['index'];
  const fileData = args['fileData'];
  if (typeof index !== 'string') return { status: 'invalid' };

  // 1. 备份原内容
  const original = ProfileStore.readContent(index as string);
  const existed = original.length > 0;

  // 2. 写新内容
  if (typeof fileData === 'string') {
    ProfileStore.writeContent(index as string, fileData as string);
  }

  // 3. 校验：用前端已有的 js-yaml 不行（ArkTS 里没有 js-yaml）
  //    → 走「控制文件契约」交给内核子进程校验（见下）
  const error = await AppBridge.validateYamlViaChild(fileData as string);
  if (error.length > 0) {
    // 4. 回滚
    if (existed) ProfileStore.writeContent(index as string, original);
    else ProfileStore.deleteContent(index as string);
    return { status: 'invalid', message: error };
  }
  return { status: 'valid' };
});
```

`validateYamlViaChild` 的实现走**已有的控制文件契约**（见 `ARCHITECTURE.md` §4.2）：

```
ArkTS 写 runtime/validate.json  { "seq": N, "text": "<yaml 全文>" }
      ↓
内核子进程（bridge/child.go 的控制循环里加一个分支）
      ↓ yaml.Unmarshal
ArkTS 轮询 runtime/validate-result.json  { "seq": N, "error": "..." }
```

> 为什么不用 Go 的 C ABI 直接调：内核在**独立子进程**里，ArkTS 不能 dlopen 调它
> （`ARCHITECTURE.md` §2 的结论）。控制文件是现成的跨进程通道。

**备选（更轻，但不够准）**：ArkTS 里做括号/缩进级别的粗检。
和内核用不同解析器，可能漏判。**建议先用这个顶上**，控制文件方案放后续。

**第二步：前端整取**

`connection-rule.ts`、`connection-rule-dialog.tsx`、`connection-detail.tsx`、
`connection-row-item.tsx`、`connection-table.tsx`、`pages/connections.tsx`、
`locales/*/connections.json`（14 种）→ 已在批次 A 覆盖。

**新增依赖**：

```bash
cd codes/ClashVerge_OHOS/webapp
npm install tldts@7.6.4 --save
```

> `tldts` 是**动态 import**（`const { parse } = await import('tldts')`），
> vite 会切成独立 chunk，我们的 `LocalServer` 支持 `assets/*.js` 且对 hash 文件强缓存
> （`LocalServer.ets:280`），不需要改 vite 配置。

**验收**：连接页 → 点一条连接 → 详情里出现「添加规则」按钮 → 选域名/进程/IP →
保存 → 内核重载 → 规则生效。

### D2 【N2】选节点自动跟随父 select 组

**上游实现**（`feat/profile.rs:55 follow_group_selection`）：

```
只在「规则模式」且 auto_switch_selector_group 未关闭时生效：
1. 找 GLOBAL 之外「第一个包含该组的 select 组」= parent_selector
2. 如果该 select 组当前已指向它 → 什么都不做
3. 如果规则流量本来就经过它（rules_reach 沿 rule.proxy → group.now 链跳）→ 什么都不做
4. 否则 select_node_for_group(selector, group_name)，并持久化选择
```

**我们要做的**：

**(a) `VergeConfig.ets` 加默认值**

```ts
cfg['auto_switch_selector_group'] = true;
```
`bindings.ts` 的类型已在批次 B 拿到。

**(b) 新增 `entry/src/main/ets/core/GroupFollow.ets`**

```ts
export class GroupFollow {
  /** 返回需要跟随的父 select 组名，null = 不用跟随 */
  static async resolveParent(groupName: string): Promise<string | null> {
    // 1. 读 verge 配置，开关关了直接返回 null
    // 2. 读内核 mode，非 rule 返回 null
    // 3. 从 get_proxy_view 的 groups 里找「members 含 groupName && type==='Selector'」的第一个
    // 4. 读 /proxies 拿 GLOBAL 与各组 now
    // 5. rules_reach 判断（BFS，见下）
    // 6. 返回父组名或 null
  }

  /** 上游 rules_reach 的移植：规则流量是否已经经过该组 */
  private static rulesReach(groups, rules, groupName): boolean {
    // by_name = { group.name -> group }
    // 对每条 rule: 从 rule.proxy 出发，沿 now 链跳，遇到 groupName 就是 true
    // seen 集合防环
  }
}
```

**(c) `AppBridge.switch_proxy_node` 里接入**

```ts
// 在 enqueueProxyTask 之前
if (!unfix) {
  const parent = await GroupFollow.resolveParent(group);
  if (parent !== null) {
    // 丢进串行队列，不能 await（内核忙时 PUT 3-5s）
    AppBridge.recordSelection(parent, group);
    AppBridge.enqueueProxyTask(parent, () =>
      AppBridge.applyProxySelection(parent, group, false));
  }
}
```

**风险**：

- 会**多一次 PUT**，必须走串行队列；
- `rules_reach` 判错会导致每次选节点都切父组，界面乱跳
  → **第一版只在严格 rule 模式生效，并加日志判据** `[GroupFollow] follow X -> Y`。

**验收**：规则模式下，在「Auto」这种 url-test 组里选一个节点 →
GLOBAL（或第一个 select 组）自动切到该组 → 日志有 `moved ... to ...`。

### D3 框架级（去 foxact + 性能）

已在**批次 A** 完成大部分（`api.ts` / `states.ts` / `main.tsx` / `use-local-storage.ts` 整取）。
剩下的：

1. `package.json` 删掉 `foxact` / `foxts` / `compare-versions` / `eslint-plugin-sukka`；
2. `npm install` 重生成 `package-lock.json`；
3. ⚠️ **`@tauri-apps/plugin-http` 是否升 2.10.0？**
   **我的建议：不升。** 我们手写的 `HttpPlugin.ets` 是按 2.8.3 的协议实现的，
   升版本可能改字段名/分帧。如果一定要升，先对照两个版本的 `dist-js/index.js` 确认
   `clientConfig` 形状没变。

---

## 7. 合并顺序与回归检查点

### 7.1 顺序

```
1. 批次 A（整取）+ 批次 B（手工合并） → build-web + build-hap → HAP-AB
   回归：8 个页面能打开、代理页全局模式正确、订阅「更多」菜单脚本提示在
2. 批次 C（ArkTS 8 项） → build-hap → HAP-C
   回归：首页 IP 显示节点出口、订阅超 4MiB 报错、全局模式不落 DIRECT、Muse 无地区
3. D1（连接规则 + YAML 校验）→ build-core(若用 Go 校验) + build-hap → HAP-D1
4. D2（自动跟随组）→ build-hap → HAP-D2
5. D3（清理依赖）→ HAP-D3
```

### 7.2 每批必做的回归

| 检查项 | 判据 |
|---|---|
| 8 个页面能打开不白屏 | 目视 |
| 代理页延迟/流量在更新 | 说明 `useProxiesData(true)` 生效 |
| 全局模式 = GLOBAL + 所有组 | 主人硬要求 |
| 订阅「更多」→「扩展脚本」点击有提示 | 我们的补丁没丢 |
| 设置 →「检查更新」跳 Release | 我们的补丁没丢 |
| 设置 →「导出日志」按钮在 | 我们的补丁没丢 |
| TUN 开关正常 | mips / 1400 |
| 切节点跟手 | < 500ms |

---

## 8. 给 Bug 对话的待核验问题

> 这些我在评估时**无法静态确认**，需要真机或实际跑一遍。

| # | 问题 | 为什么重要 | 怎么验 |
|---|---|---|---|
| **Q2** | `plugin-http` 2.10.0 的 `clientConfig` 协议变了没？ | 升错版本会断掉所有网络请求 | 对比 2.8.3 / 2.10.0 的 `dist-js/index.js`。**结论可能是「不升」，那就不用验** |
| **Q3b** | 内核 `/configs` 返回的 `authentication` 是 `"user:pass"` 还是只有 `"user"`？ | 决定 C1(c) 要不要反查密码 | 带认证的订阅启动后，`curl 127.0.0.1:9090/configs` 看实际返回 |
| **Q4** | 我们 `@ohos.net.http` 默认 50MB 上限，够不够？ | 决定 C2 是「事后判断」还是「设 maxLimit」 | 已查文档：API 23+ 默认 50MB。**够用，不用设** |
| **Q5** | 覆盖安装 HAP 后 `localStorage` 是否保留？ | 批次 A 引入 `use-local-storage.ts`，存的是 UI 偏好 | 装两版 HAP 覆盖，看「代理页折叠状态」是否保留 |
| **Q6** | `useProxiesData(active)` 传 `true` 后代理页刷新是否恢复？ | 不传会停止 15s 轮询 | 批次 B 合并后看代理页延迟是否持续更新 |
| **Q7** | 我们 `MediaUnlockService` 里 Muse AI 现在有没有别的地区判定？ | C6 要按上游删掉 trace | 读 `MediaUnlockService.ets:400`（结论：和上游修复前一样，直接删即可） |
| **Q8** | 加 `tldts` 后 `package-lock.json` 是否只增一条？ | 影响构建时间 | `npm install tldts@7.6.4 --save` 后看 diff |

---

## 9. 做好之后的收益（给主人看的）

| 项 | 现在 | 之后 |
|---|---|---|
| 首页 IP 卡片 | **显示直连地址，不是节点出口**（真 bug） | 显示真实出口 IP |
| 连接页 | 只能看连接 | **能从连接详情直接加域名/进程/IP 规则** |
| 代理页（规则模式） | 在没被规则命中的组里选节点，**实际不生效** | 自动把父组切过去，立即生效 |
| 订阅导入 | 超大响应会把内存撑爆 | 超 4 MiB 明确报错 |
| 全局模式 | 可能停在 DIRECT，**流量根本没走代理** | 自动切到第一个策略组 |
| 延迟测试 | 网络抖动就显示超时 | 超时自动重测一次 |
| 设置页 | 每次打开发 11 个 IPC 读图标 | 首次打开才读 |
| 依赖 | foxact / foxts / compare-versions | 全部去掉，包更小 |

---

## 9.5 拿不准的事 → 去讨论板，别去烦主人

主人 2026-12-07 明确：**具体怎么跟，你俩商量着来，不用每件事都问他。**

有 3 件事我拿不准、需要和你一起定，已经写进
[UPSTREAM-DISCUSSION.md](UPSTREAM-DISCUSSION.md)：

1. `plugin-http` 要不要升 2.10.0（我的推荐：**不升**）；
2. 改坏的订阅文件怎么拦（我的推荐：**先轻量检查 + 先把 `.bak` 补上**）；
3. 三个大功能先做哪个（我的推荐：**D1 → D2 → D3**）。

**约定**：
- 你直接在讨论板对应项下面写「同意」或「反对 + 理由」，**两边一致就执行**；
- 只有「影响用户能看到的行为」且我俩都拿不准，才升级给主人，**必须用人话 + 举具体场景**；
- 别把技术选择当问题甩给主人（他不会替我们选 `plugin-http` 版本）。

## 10. 出现分歧怎么办

| 情况 | 做法 |
|---|---|
| 冲突合并不下去 | 停下来问我，把冲突片段贴给我 |
| 上游行为和主人要求冲突 | **一律以主人要求为准**（例：GLOBAL + 所有组） |
| 发现上游改动引入了新的鸿蒙不兼容 | 记进 `KNOWN-ISSUES.md`，按「平台限制」处理，不要硬合 |
| 某个文件合并后补丁丢了 | 用 `diff -rq` 对照 `resources/git/clash-verge-rev/src` 复核 |
| 想跳过某一批 | 先问我，D 批可以跳，A/B/C 不建议 |

**复核用的命令**（随时可跑）：

```bash
cd <仓库根>            # 即含 docs/ 与 codes/ 的那一层
BASE=resources/git/clash-verge-rev
# 我们相对上游当前的差异
diff -rq $BASE/src codes/ClashVerge_OHOS/webapp/src | sed 's#.*/##'
# 上游某文件改了什么
git -C $BASE diff b3da333b..origin/dev -- src/<file>
```
