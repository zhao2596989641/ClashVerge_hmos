# 上游跟进评估（2026-12-06）

> 上游：`clash-verge-rev/clash-verge-rev` `dev` 分支
> 我方基线：`b3da333b`（`v2.5.10-65-gb3da333b`，2026-11-13）
> 上游当前：`c6ef6771`（`v2.5.10-175-gc6ef6771`，2026-12-06）
> 状态：**评估稿，未动手**。等 Bug 修复对话核验 → 主人拍板 → 再实施。

---

## 0. 结论摘要

| 项 | 结论 |
|---|---|
| 上游是否有更新 | **有**。自上次核对（`8d242b57`）新增 **33 个提交**；距我方基线累计 **110 个提交** |
| 前端 `src/` 变更 | 110 个里有 **35 个碰前端**；8 个「实质功能/修复」，其余是依赖升级、i18n、CI |
| 发布 tag | 仍是 `v2.5.10`（没有新 tag）。上游 `package.json` 版本已改成 `2.6.0` |
| mihomo 内核 | 上游 Changelog 写「升级至 v1.19.34」——**我们已经是 v1.19.34**，内核不用动 |
| 对我们的工作量 | 用户可见变更 **23 条**；其中 **9 条纯前端可直接跟**、**6 条需要 ArkTS 配合**、**3 条必须先修既有 bug 才有效**、**5 条不适用/不跟** |
| 最大风险 | 3 处：`delay.ts`、`use-render-list.ts`、`profile-item.tsx` 都同时被上游和我们改过，必须手工合并 |
| 是否需要 rebase 整包 | **不需要**。前端 33 个文件里只有 31 个需要保留我们的补丁，其余（含 `api.ts`、`states.ts`、`connection-*.tsx`、`preload.ts`、`i18n.ts`）我们**没改过，可整文件取上游** |

---

## 1. 上游更新概况

### 1.1 提交统计

```
我方基线 b3da333b ────────────────────────────► origin/dev c6ef6771
         │                                            │
         │◄────────── 110 个提交 ─────────────────────►│
         │                    │                       │
         │              上次核对 8d242b57              │
         │                    │◄── 33 个 ────────────►│
```

| 指标 | 数值 |
|---|---|
| 自基线以来的提交 | **110** |
| 其中碰前端 `src/` 的 | **35** |
| 自上次核对新增 | **33**（其中碰前端 2 个，且都是更新器 UI） |
| 前端总 diff | 140 个文件，`+4733 / -2439` |
| 后端（Rust）总 diff | 89 个文件，`+3321 / -8114` |

### 1.2 新增的 33 个提交里，真正有内容的只有这些

| 提交 | 日期 | 类型 | 是否影响我们 |
|---|---|---|---|
| `cc074d89` | 12-06 | perf: reduce work in connections, proxy views, logs | ✅ 前端，建议跟 |
| `06329c33` | 12-03 | refactor(backend): extract configuration and runtime capabilities | ❌ Rust 内部重构 |
| `447ce3cc` | 12-03 | refactor(backend): extract profile and subscription capabilities | ❌ Rust 内部重构 |
| `186ec116` | 12-02 | refactor(frontend): outfox foxact, foxts, eslint-plugin-sukka | ✅ 前端框架级，需评估 |
| `c9223b20` | 12-02 | fix(limiter): stale clock samples and timestamp overflow | ❌ Rust 限速器 |
| `16ef6fbc` | 12-03 | fix(i18n): resolve startup locales consistently | ✅ 前端，跟 |
| `b484a8f2` / `327f1f10` | 11-30 / 12-04 | fix(i18n): pt-BR 翻译 | ➖ 跟随即可 |
| `929bb6a0` | 11-29 | refactor(backend): share single-owner drivers | ❌ Rust |
| 其余 20+ | — | `chore(deps)` / `build(deps)` / CI | ⚠️ 见 §4.3 |

**结论：33 个新提交里，需要动手的只有 `cc074d89`（性能）、`186ec116`（去 foxact）、`16ef6fbc`（i18n）三项。**

---

## 2. 客户端更新内容完整清单（用户视角）

以下是我方版本 → 上游 `c6ef6771` 之间 **用户能感知到的全部变化**，直接取自上游 `Changelog.md` 的 diff（`+` 行），并按「我们跟不跟」逐条标注。

### 2.1 修复类

| # | 上游更新内容 | 涉及提交 | 跟? | 理由 |
|---|---|---|---|---|
| F1 | 修复「外部控制器」复制成功的提示一闪而过 | `60456a2c` 一带的 `controller-viewer` 改动 | ✅ 跟 | 纯前端计时器，我们已改过该文件，合并简单 |
| F2 | 修复订阅的规则／代理组／节点编辑器快速连续操作时条目可能重复或错位 | `b0d0b9a9` | ✅ 跟 | 真实 bug，编辑器会重复条目 |
| F3 | 修复关闭「自动检查更新」后，手动检查更新时弹窗空白 | `59189189` | ✅ 跟（只跟弹窗部分） | 我们无应用内更新，但「弹窗空白」要避免 |
| F4 | 修复订阅响应过大导致内存占用过高，限制单次下载为 4 MiB | 见 `feat/subscription.rs` | ✅ 跟（改 ArkTS） | 我们下载在 ArkTS，需自己加限制 |
| F5 | 修复服务端文件名无效时导入的订阅名称为空 | 同上 | ✅ 跟（改 ArkTS） | 我们 `import_profile` 直接用 URL 尾段，需兜底 |
| F6 | 修复全局模式默认停在 `DIRECT` / `REJECT` 导致流量未经代理，现自动切换到第一个策略组 | `feat/proxy_view.rs` | ✅ 跟（改 ArkTS） | 真实风险：全局模式选了 DIRECT 等于不走代理 |
| F7 | 修复订阅中未加引号的 REALITY `short-id`（如 `1234e123`）被误读为数字 | Rust YAML 解析 | 🚫 **不适用** | 我们 YAML 由 mihomo 内核 Go 侧直接解析，ArkTS 不碰 YAML，无此问题 |
| F8 | 修复订阅中唯一的代理组名为 `GLOBAL` 或没有代理组时，规则模式代理页显示「未获取到代理信息」 | `feat/proxy_view.rs` | ✅ 跟（改 ArkTS） | 我们 `get_proxy_view` 的 `groups` 来自内核，边界情况要补 |
| F9 | 修复窗口较窄时，首页「当前节点」卡片中过长的节点名把延迟标签挤出卡片 | `e5e2cc81` 一带 | ✅ 跟 | 纯 CSS/布局 |
| F10 | 修复断开链式代理时清空已选节点，导致再次连接需要重新选择 | `ca1e55d6` | ✅ 跟 | 纯前端状态 |
| F11 | 修复「连接」页表格排序时表头换行、标题位置跳动 | `bab4cd14` | ✅ 跟 | 纯 CSS |
| F12 | 修复「TUN 设置」未手动保存时，界面显示的默认 MTU 1500 未生效 | `41ad2d6d` | 🚫 **不跟** | 我们 TUN 固定 MTU 1400（真机验证值），这是刻意差异 |
| F13 | 修复连接详情较窄时操作按钮偏离右侧 | `08d09cc5` 附带 | ✅ 跟 | 纯 CSS |
| F14 | 修复「链式代理」节点列表按名称排序，未保持订阅中的节点顺序 | `fa3007d3` | ✅ 跟 | 纯前端/后端排序 |
| F15 | 修复规则模式下 Muse AI 解锁检测显示错误的出口地区 | `3f7af9ab` | ✅ 跟（改 ArkTS `MediaUnlockService`） | 我们解锁检测是 ArkTS 自己实现的，要按上游规则改判定 |
| F16 | 修复使用系统代理或本地代理认证时首页 IP 信息显示直连地址或报错 | `34103b3e` + `22188f98` | ⚠️ **必须先修前置 bug 才有效** | 见 §3.2 —— 我们 `get_base_config` 返回 kebab-case，`HttpPlugin` 又忽略 `proxy` 参数 |
| F17 | 修复打开「链式代理」时自动对全部节点发起延迟测试 | `39ea2cee` | ✅ 跟 | 上游直接删掉了这段自动测速逻辑，我们正好也不想要 |
| F18 | 修复 Windows 普通用户权限不足无法开机自启 | `9c348647` | 🚫 不适用 | Windows 专属 |
| F19 | 修复 Linux OpenRC 服务安装失败 / 托盘左键唤不回主窗口 | `11340794` 等 | 🚫 不适用 | Linux 专属（我们平台分支走 linux，但这块能力我们根本没实现） |

### 2.2 新增功能类

| # | 上游新增内容 | 涉及提交 | 跟? | 难度 |
|---|---|---|---|---|
| N1 | **从连接详情设置域名 / 进程 / 源·目标 IP 规则**（识别主域、匹配子域、自定义 IP 网段、修改已有规则） | `08d09cc5`（25 文件 / +1454 行） | ✅ **建议跟** | 中（需 ArkTS 配套，见 §3.1） |
| N2 | **规则模式下，在「规则流量未经过的代理组」选节点时，自动把首个包含该组的 `select` 组切过去**（可在杂项设置关闭） | `54119cb1` / `498648cc` / `7b7a5947` | ✅ **建议跟** | 中（需 ArkTS 实现同一语义，见 §3.3） |

### 2.3 优化改进类

| # | 上游优化内容 | 涉及提交 | 跟? | 备注 |
|---|---|---|---|---|
| O1 | 优化设置页打开时的开销：布局设置弹窗首次打开时才加载图标 | `cc074d89` 一带 / `layout-viewer` | ✅ 跟 | 我们现在每次进设置都发 11 个 IPC 读图标 |
| O2 | 优化连接、规则、日志筛选：切换页面后保留过滤条件 | 基线已有 | ➖ 已有 | 基线 Changelog 里已存在，不需要动 |
| O3 | 优化全局模式代理列表：仅显示 `GLOBAL` 节点，选中其中的策略组时才显示该组 | 基线已有 | 🚫 **坚决不跟** | **与主人明确要求的「GLOBAL + 所有组」正面冲突**，保留我们的行为 |
| O4 | 优化设置页开关和选项所在行的鼠标悬停高亮 | `60456a2c` | ✅ 跟 | 纯 CSS |
| O5 | 优化首页「当前节点」卡片：按规则指向的代理组逐级显示和切换实际生效的节点，选中后下拉菜单自动收起 | `e5e2cc81` / `498648cc` / `68ecad4e` | ⚠️ 可跟可不跟 | 纯前端（`current-proxy-card.tsx` 重写 480 行），但**依赖 N2 的后端语义**才有意义 |
| O6 | 优化延迟测试：节点超时后自动重测一次再显示结果 | `3eb6883e` | ✅ **建议跟** | 减少网络抖动导致的误报，用户体感明显 |
| O7 | 优化 Windows 升级安装时自动重装服务 | `055dbf5d` | 🚫 不适用 | Windows 专属 |

### 2.4 其它（不上 Changelog 但影响我们）

| 项 | 提交 | 影响 |
|---|---|---|
| 移除 `foxact` / `foxts` / `compare-versions` / `eslint-plugin-sukka` | `186ec116` | 新增 `src/hooks/use-local-storage.ts`、`src/utils/noop.ts`；重写 `states.ts`、`main.tsx`、`api.ts` 等 14 个文件 |
| `@tauri-apps/api` 2.12.4 → 2.13.0 | — | 我们 shim 依赖 `__TAURI_INTERNALS__.invoke` 契约，需确认未变 |
| `@tauri-apps/plugin-http` 2.8.3 → **2.10.0** | — | **必须核对**：我们 `HttpPlugin.ets` 手写模拟了 fetch 协议，2.10.0 的 `clientConfig` 形状（尤其 `proxy`）可能变 |
| `react-router` 8.4 → 8.5.1（安全修复） | — | 我们用的是 `createHashRouter`，跟着升即可 |
| `tar` 7 → 8、`terser` 安全修复、`monaco-editor` 0.57 → 0.58 | — | 次要 |
| `package.json` 版本 `2.6.0-dev` → `2.6.0` | — | 我们不跟（我们是 `-ohos` 分支） |

---

## 3. 需要 ArkTS 配合的项：详细实现方案

> 这一节是「用什么实现」的核心。每条都给了现有代码位置、要改什么、以及 HarmonyOS 侧的技术依据。

### 3.1 【N1】连接详情配置规则（最大的一块）

**上游怎么做的**（`08d09cc5`）：

- 新增 `src/components/connection/connection-rule.ts`（163 行）：纯函数，从 `metadata` 推导规则目标
  （`DOMAIN` / `PROCESS-PATH` / `PROCESS-NAME` / `SRC-IP-CIDR` / `IP-CIDR` / `IP-CIDR6`），
  并负责在 YAML 文本里插入/修改规则（用 `js-yaml` 的 `dump` / `loadAll`）。
- 新增 `src/components/connection/connection-rule-dialog.tsx`（525 行）：对话框 UI。
- 改 `connection-detail.tsx`：详情里加「添加规则」按钮，条件
  `current.uid && current.option?.rules && (有任一规则目标)`。
- 改 `connection-table.tsx` / `connection-row-item.tsx` / `pages/connections.tsx`：传 `preferredKind`。

**它依赖的后端命令**（我们全部已注册）：

| 命令 | 我们状态 |
|---|---|
| `get_profiles` | ✅ 有，且返回真实 `option`（含 `option.rules`） |
| `read_profile_file` | ✅ 有 |
| `save_profile_file` | ⚠️ **有，但恒返回 `valid`，不校验** |

**我们缺什么 / 要做什么**：

1. **前端（可整文件取上游，我们不冲突）**
   - `connection-rule.ts`、`connection-rule-dialog.tsx`、`connection-detail.tsx`、
     `connection-row-item.tsx`、`connection-table.tsx`、`pages/connections.tsx`、
     `locales/*/connections.json`（14 种语言）、`types/generated/i18n-*.ts` → **全部整文件覆盖**。
     理由：这 6 个 `.tsx/.ts` 都不在我们的 31 个补丁文件里（`diff -rq` 已确认）。

2. **新依赖 `tldts`**
   - 上游用 `tldts@7.6.4`，且是**动态 import**：`const { parse } = await import('tldts')`。
   - 我们改为：`webapp/package.json` 加 `"tldts": "7.6.4"`，删掉原来的 `package-lock.json` 条目后
     `npm install` 重生成（**不能用上游的 `pnpm-lock.yaml`**，我们用的是 npm）。
   - **ArkWeb 能跑动态 import 吗？能。** 依据：
     - 动态 `import()` 由 vite 在构建时切成独立 chunk，产物是 `assets/connection-rule-*.js`；
     - 我们的 `LocalServer.ets` 已支持 `assets/*.js` 且对带 hash 的文件下发强缓存
       （`cacheControlOf()`，`LocalServer.ets:280`）；
     - `index.html` 用 `<script type="module">`，ArkWeb 的 module 加载在
       `http://127.0.0.1:45123`（非不透明源）下正常。
   - 不需要改 `vite.config.mts`（`build.chunkSizeWarningLimit: 4000` 已足够）。

3. **`save_profile_file` 必须先做真校验（前置条件）**

   > ⚠️ **这是 N1 的前置阻塞项。** 上游的 `save_profile_file` 会做：写文件 → 用内核校验器校验
   > → 校验失败则 **回滚到原内容** 并返回 `ValidationOutcome`；我们目前无条件
   > `status='valid'`（`KNOWN-ISSUES.md` BUG-101）。若不先修，用户点「保存规则」会显示成功但
   > YAML 可能已被写坏。

   **实现方式（推荐）**：ArkTS 没有 YAML 库，硬件也不许随便引入；
   最稳的是**复用内核已有的 YAML 解析器**——在 `core/mihomo-1.19.34/bridge/` 新增一个 C ABI：

   ```go
   // bridge/validate.go（新增）
   //export clash_core_validate_yaml
   func clash_core_validate_yaml(text *C.char) *C.char {
       var probe map[string]interface{}
       if err := yaml.Unmarshal([]byte(C.GoString(text)), &probe); err != nil {
           return C.CString(err.Error())   // 非空 = 失败（调用方 free）
       }
       return nil                           // 空 = 合法
   }
   ```
   - `yaml` 用 mihomo 已经依赖的 `gopkg.in/yaml.v3`，不加新依赖；
   - ArkTS 侧 `save_profile_file`：先读原文件 → 备份 → 写新内容 → 调 `clash_core_validate_yaml`
     → 失败则回滚并返回 `{ status: 'invalid', message }`；
   - **注意**：内核在独立子进程里，ArkTS 不能直接 dlopen 调 C ABI
     （见 `ARCHITECTURE.md` §2）。所以这个校验要走**控制文件契约**：
     写 `runtime/validate.json`，子进程校验后写 `runtime/validate-result.json`，ArkTS 轮询
     —— 与现有 `reload.json` / `status.json` 同一套机制，不需要新通道。
   - 备选（更轻）：在 ArkTS 里用 `js-yaml`（前端已有）做一次 `loadAll` 语法检查，
     把结果作为布尔值回给前端。**缺点**：和内核解析器不是同一套，可能漏判。
     → **建议先用备选方案顶上，控制文件方案作为后续增强**，避免把 N1 拖太久。

4. **`connection-rule.ts` 里的 `js-yaml` 用法**
   - `dump` / `loadAll` 来自 `js-yaml@5.4.2`，我们已经装了（`webapp/package.json`）。
   - 无需改 ArkTS。

**工作量估计**：前端 6 文件 + 1 依赖 = 半天；ArkTS `save_profile_file` 校验 = 半天到一天。

---

### 3.2 【F16】首页 IP 卡片走真实出口（含前置 bug）

**上游怎么做的**（`34103b3e` + `22188f98`，`src/services/api.ts`）：

```ts
const resolveIpProxy = async () => {
  const { mixedPort, allowLan, bindAddress, authentication } = await getBaseConfig()
  const proxyUrl = `http://${getProxyHost(allowLan, bindAddress)}:${mixedPort}`
  const enabledAuthentication = authentication ?? []
  if (enabledAuthentication.length === 0) return { all: proxyUrl }
  const basicAuth = await resolveProxyBasicAuth(enabledAuthentication)
  return { all: basicAuth ? { url: proxyUrl, basicAuth } : proxyUrl }
}
// 然后 fetch(url, { proxy, ... })
```

**我们现在的真实情况（两个 bug 叠加）**：

1. `MihomoBridge.ets:334` 的 `plugin:mihomo|get_base_config` **直接返回内核 `/configs` 的原始 JSON**，
   键是 kebab-case（`mixed-port`），而前端 `BaseConfig` 类型要的是 camelCase（`mixedPort`）。
   → `mixedPort` 是 `undefined`，`proxyUrl` 会变成 `http://127.0.0.1:undefined`。
2. `HttpPlugin.ets` 的 `plugin:http|fetch` 只读 `method/url/headers/data/connectTimeout`，
   **完全忽略 `clientConfig.proxy`** → 请求直接走直连。

**结果**：首页 IP 卡片显示的是**本机直连 IP**，不是节点出口 IP。这是当前基线就存在的真实缺陷
（基线 `b3da333b` 的 `api.ts` 根本没有 proxy 逻辑，是上游 11-23 才修的）。

**实现方案**：

1. **先修 `get_base_config` 的命名（`KNOWN-ISSUES.md` BUG-201）**
   在 `MihomoBridge.ets:334` 返回前做一次 kebab → camel 归一化：

   ```ts
   const map: Record<string, string> = {
     'mixed-port': 'mixedPort', 'socks-port': 'socksPort', 'redir-port': 'redirPort',
     'tproxy-port': 'tproxyPort', 'allow-lan': 'allowLan', 'bind-address': 'bindAddress',
     'log-level': 'logLevel', 'unified-delay': 'unifiedDelay',
     'interface-name': 'interfaceName', 'routing-mark': 'routingMark',
     'tcp-concurrent': 'tcpConcurrent', 'find-process-mode': 'findProcessMode',
     'global-ua': 'globalUa', 'etag-support': 'etagSupport',
     'keep-alive-interval': 'keepAliveInterval', 'keep-alive-idle': 'keepAliveIdle',
     'disable-keep-alive': 'disableKeepAlive', 'inbound-tfo': 'inboundTfo',
     'inbound-mptcp': 'inboundMptcp', 'geodata-loader': 'geodataLoader',
   };
   ```
   其余字段（`mode` / `tun` / `authentication` 等）本来就是同名，直接透传。
   `fallback` 分支也要改成 camelCase。

2. **`HttpPlugin` 支持 `proxy` 参数**

   > ✅ **已核实形状**（读 `webapp/node_modules/@tauri-apps/plugin-http@2.8.3/dist-js/index.d.ts`）：
   > ```ts
   > interface Proxy { all?: string | ProxyConfig; http?: ...; https?: ... }
   > interface ProxyConfig {
   >   url: string
   >   basicAuth?: { username: string; password: string }
   >   noProxy?: string
   > }
   > ```
   > 上游 `resolveIpProxy()` 返回的正是 `{ all: proxyUrl }` 或 `{ all: { url, basicAuth } }`。
   > 插件在 `fetch()` 里把 `proxy` 原样塞进 `clientConfig.proxy` 发给 Rust；
   > **而我们的 `HttpPlugin.ets` 目前完全不读这个字段**（`HttpPlugin.ets:56-86`）。

   - 解析 `clientConfig.proxy`：可能是字符串（`"http://127.0.0.1:7890"`）或
     `{ all: url }` 或 `{ all: { url, basicAuth: { username, password } } }`；
   - 用 `http.HttpRequestOptions.usingProxy: http.HttpProxy` 转发：

     ```ts
     // 依据：HarmonyOS `@kit.NetworkKit` http 模块
     //   HttpRequestOptions.usingProxy?: HttpProxy   （API 10+）
     //   HttpProxy { host: string; port: number; exclusionList: string[] }
     // 我们 core/HttpClient.ets:50 已经在用同一写法，可直接复用。
     const m = /^https?:\/\/([^:/]+):(\d+)/.exec(urlStr);
     if (m) options.usingProxy = { host: m[1], port: Number(m[2]), exclusionList: [] };
     ```
   - **`basicAuth` 没有原生字段**：`http.HttpProxy` 只有 `host/port/exclusionList`，
     没有用户名密码。做法是把它拼成请求头：
     ```ts
     // 我们 WebDavService.ets:47 已有同一写法，可直接复用
     const b64 = new util.Base64Helper().encodeToStringSync(strToU8(`${u}:${p}`));
     header['Proxy-Authorization'] = `Basic ${b64}`;
     ```
     注意是 **`Proxy-Authorization`**（发给代理的认证头），不是 `Authorization`（发给目标站的）。
   - 只支持 `http://` 代理目标（mihomo mixed-port 就是 HTTP 代理），不需要 SOCKS。

3. **`getProxyHost` 简化**
   上游处理了 `allowLan` / IPv6 / 通配符。我们只允许 `127.0.0.1`（`external-controller` 与
   mixed-port 都绑定在本机），所以可以：
   ```ts
   const host = (allowLan && bindAddress && bindAddress !== '*') ? bindAddress : '127.0.0.1'
   ```
   —— 保留上游逻辑也行（`api.ts` 我们没改过，整文件取上游即可）。

4. **`authentication` 解析**
   上游从 `/configs` 拿用户名列表（只有用户名没有密码），再从 `get_runtime_config` 的
   `authentication` 里按用户名匹配回密码。我们 `get_runtime_config` 有实现
   （`AppBridge.ets:1586`），返回的是 `clash-verge.yaml` 文本 —— **注意**：上游期望的是
   **解析后的对象**（`IConfigData`）。需要确认我们那个命令返回结构：
   若返回字符串，前端 `runtimeConfig?.authentication` 会是 `undefined` → basicAuth 解析不出来
   → 退化成无认证请求。**这一处必须让 Bug 对话核实**（见 §8 Q3）。

**工作量估计**：1 天（改 2 个 ArkTS 文件 + 整文件取上游 `api.ts`）。

---

### 3.3 【N2】选节点自动跟随父 select 组

**上游怎么做的**（`src-tauri/src/feat/profile.rs`）：

```rust
// 只在规则模式、且 auto_switch_selector_group 未关闭时生效
async fn follow_group_selection(group_name: &str) -> Option<String> {
    if !Config::verge().await.data_arc().auto_switch_selector_group.unwrap_or(true) { return None }
    if Config::clash().await..get_mode() != Some("rule") { return None }
    // 1) 找「第一个包含该组的 select 组」= parent_selector
    // 2) 若该 select 组当前已指向它，或规则流量本来就经过它 → 什么都不做
    // 3) 否则 select_node_for_group(selector, group_name)，并 record_selected_node 持久化
}
```

配套：`IVerge` 新增 `auto_switch_selector_group: Option<bool>`（默认 `true`）、
`misc-viewer.tsx` 加一个开关、`bindings.ts` 加类型。

**我们怎么实现**：

1. **`VergeConfig.ets`** 加默认值 `cfg['auto_switch_selector_group'] = true`；
   `IVerge` 相关 TS 类型跟随前端（`bindings.ts` 取上游）。
2. **`AppBridge.ets` 的 `switch_proxy_node`（1737 行）** 里，在 `enqueueProxyTask` 之前插入：

   ```
   若 非 unfix 且 mode === 'rule' 且 verge.auto_switch_selector_group !== false：
     selector = 从 RuntimeConfig / 内核 /proxies 里找「all 里包含 groupName 的第一个 type===select 组」
     若 selector 存在 且 内核里 selector.now !== groupName 且 规则未经过 groupName：
       记录待跟随（同样丢进串行队列，避免阻塞 UI）
   ```
   - **数据来源**：我们已经有 `get_proxy_view` 的 `groups`（含 `members`/`now`），
     可以直接在 ArkTS 侧重算，不必新增命令；
   - **「规则是否经过」判断**：上游用 `rules_reach()`（沿 rule.proxy → group.now 链跳）。
     我们 `get_rules` 拿的是内核 `/rules`，字段是 `proxy`；需要在 ArkTS 里做同样的 BFS。
     这部分逻辑 ~40 行，**建议写成独立文件** `entry/src/main/ets/core/GroupFollow.ets`，方便单测。
   - **持久化**：跟父组选择一样走 `recordSelection()`（我们已有 `verge/selected-nodes.json`）。
3. **`misc-viewer.tsx`** 的开关：前端整文件取上游即可（我们没改过这个文件）。
4. **`get_runtime_state` / `get_proxy_view`** 不需要改。

**风险**：
- 这个功能会**额外发一次 `PUT /proxies/{parentSelect}`**，而内核在测速忙时 PUT 要 3–5 s
  → 必须丢进我们已有的**每组串行队列**（`enqueueProxyTask`），不能 await 阻塞。
- 判断「规则流量是否已经经过」要小心：判错会导致每次选节点都去切父组，界面跳动。
  → **建议第一版只在「GLOBAL 之外的组」且「严格 rule 模式」下生效，并加日志判据**。

**工作量估计**：1.5 天（含真机验证）。

---

### 3.4 【O6】延迟超时自动重测（合并我们的 delay.ts 补丁）

**上游改动**（`3eb6883e`）：把 `measureDelay` 里的 `Promise.race` 包成 `attempt()`，
超时则回调 `onRetry?.()` 再试一次；批量测试里 `onRetry` 会「释放槽位」（`detached` 计数），
避免死节点占着并发位。

**我们的补丁**（`delay.ts`，+40 行）：
- `actualConcurrency` 从 `Math.min(..., 10)` 改为 `Math.min(..., 6)`；
- 新增 `canBatch` 分支：成员全是节点、≤24 个、非 chain 组时，走
  `delayGroup(group, url, timeout)` 一次测完整组。

**合并方案**：两处**不冲突**——
- 上游改的是 `measureDelay` 内部（我们没动过那段）；
- 我们改的是 `checkListDelay` 的并发数和整组分支入口。

具体：以**上游 `delay.ts` 为底**，重放我们的两处补丁：
1. `const actualConcurrency = Math.min(concurrency, names.length, 6)`；
2. 在 `try {` 之后、逐条循环之前插入 `canBatch` 分支（原样搬）。
上游新增的 `detached` / `next` 逻辑在逐条路径里，整组分支直接 `return`，互不影响。
**注意**：上游的 `onRetry` 回调会把槽位让出来重跑 `help()`，我们的整组分支走不到那里，
所以 `detached` 计数不受影响。

**工作量估计**：2 小时 + 真机验证（切节点是否跟手）。

---

### 3.5 【F4 / F5】订阅下载 4 MiB 上限、订阅名兜底

**上游**（Rust `feat/subscription.rs`）：响应体超过 4 MiB 直接报错；URL 取不出文件名时用 host 兜底。

**我们改**（`profiles/ProfileStore.ets`）：
1. 下载：`HttpClient.requestBinary(...)` 之后判断 `bytes.length > 4 * 1024 * 1024` → throw
   `订阅响应超过 4 MiB，可能不是有效的订阅`。
   - 我们的 `HttpClient` 是一次性读完整 body，没有流式上限，所以只能**事后判断**；
     `@ohos.net.http` 的 `maxLimit`（API 15+ 有 `maxLimit` 限制响应大小）可作二次保险，
     但需要查 API 26 是否支持 —— **让 Bug 对话核实**（§8 Q4）。
2. 命名：`import_profile` 里 `name = lastPathSegment || hostname || 'New Profile'`。

**工作量估计**：2 小时。

---

### 3.6 【F6 / F8】全局模式 DIRECT、代理视图边界

**F6**：全局模式如果 `GLOBAL.now` 是 `DIRECT` / `REJECT`，上游会自动切到第一个策略组。
我们改 `AppBridge.buildProxyView`：拿到 `GLOBAL` 后若 `now in ['DIRECT','REJECT']` 且存在其他组，
选第一个组（沿用 `RuntimeConfig` / `verge` 的偏好），并**回写 `recordSelection`**，避免重启又回到 DIRECT。
**注意**：这条和我们「GLOBAL + 所有组」的补丁不冲突（我们只改渲染列表，这条改的是选择逻辑）。

**F8**：`groups` 为空但订阅里唯一组名是 `GLOBAL` 时，前端会显示「未获取到代理信息」。
我们 `buildProxyView` 已经在 `view['global']` 里放了 GLOBAL；需要确认空 `groups` 时前端能回退到
`[global]`（上游 `use-render-list` 的 `proxyView.groups.length || !proxyView.global` 分支
——我们补丁里保留了这段）。

**工作量估计**：各 2 小时。

---

### 3.7 【F15】Muse AI 解锁地区判定

上游 `3f7af9ab` 改的是**后端**（`feat/media_unlock` 之类），我们对应的是
`entry/src/main/ets/core/MediaUnlockService.ets`（585 行，自研）。
需要对照上游逻辑改「规则模式下 Muse AI 不应显示地区」。**具体差多少要先读上游实现**，
建议放到批次 2 末尾，工作量 2–4 小时。

---

### 3.8 【F1 / F2 / F9 / F10 / F11 / F13 / F14 / F17 / O1 / O4】纯前端

全部可**整文件取上游**或**小补丁**，无 ArkTS 依赖：

| 项 | 文件 | 我们是否改过 | 合并方式 |
|---|---|---|---|
| F1 复制提示计时器 | `setting/mods/controller-viewer.tsx` | ✅ 改过（隐藏开关） | 手工合（3 处小改） |
| F2 编辑器批次状态 | `profile-item.tsx`、`groups-editor-viewer.tsx` | ✅ profile-item 改过 | profile-item 重套补丁；groups-editor 整取 |
| F9 窄窗节点名 | `home/current-proxy-card.tsx` | ❌ 没改 | 整取 |
| F10 断开链式代理 | `proxy/proxy-chain.tsx` 一带 | ❌ | 整取 |
| F11 连接表头 | `connection/connection-table.tsx` | ❌ | 整取 |
| F13 详情按钮偏移 | `connection/connection-detail.tsx` | ❌ | 整取 |
| F14 链式代理顺序 | 前端 + 后端 | ❌ | 整取 |
| F17 链式自动测速 | `proxy/use-render-list.ts` | ✅ 改过 | **手工合（删掉那段即可）** |
| O1 图标延迟加载 | `setting/mods/layout-viewer.tsx` | ✅ 改过 | 手工合 |
| O4 hover 高亮 | 多个 setting 组件 | ❌ | 整取 |

---

## 4. 框架级变更评估

### 4.1 【186ec116】移除 foxact / foxts / compare-versions

**上游做了什么**（14 文件，+410/−319）：
- 新增 `src/hooks/use-local-storage.ts`（148 行，`useSyncExternalStore` 实现）；
- 新增 `src/utils/noop.ts`；
- 重写 `services/states.ts`（`createContextState` → 原生 `createContext` + `use`）；
- 重写 `main.tsx`（`ComposeContextProvider` → 嵌套 Provider）；
- 重写 `services/api.ts`（`asyncRetry` → 本地 `retryWithBackoff`，`once` → `??=`）；
- 改 `use-head-state.ts` / `use-editor-document.ts` / `use-clash-log.ts` /
  `use-connection-setting.ts` / `connection-table.tsx` / `ip-info-card.tsx` /
  `groups-editor-viewer.tsx` / `services/i18n.ts` / `services/preload.ts`。

**对我们的影响**：

| 关注点 | 结论 |
|---|---|
| `window.localStorage` 在 ArkWeb 可用吗 | **可用**。依据 HarmonyOS 文档 `web-cookie-and-data-storage-mgmt`：`Web().domStorageAccess(true)` 开启 DOM Storage（API 9+）。我们 `pages/Index.ets:274` **已经开启** |
| 数据会丢吗 | 不会主动丢。我们不调用 `removeCache()`。数据存在 WebView 的数据目录，随应用沙箱保存 |
| `storage` 事件 | 单窗口下不触发，但新 hook 内部有 `entries` 缓存，读写正常 |
| `main.tsx` | 我们首行 `import './ohos/shim'` 必须保留 → 手工合并（简单） |
| `states.ts` | 我们没改过 → 整取。但需确认 shim 不依赖 `__TAURI_INTERNALS__` 之外的东西（已确认：不依赖） |
| `api.ts` | 我们没改过 → **整取**（顺带把 §3.2 的 proxy 逻辑一起拿到） |
| 依赖减少 | 去掉 `foxact`（~0.3MB）、`foxts`、`compare-versions`，**装包体积和不确定性都下降** |

**建议**：跟。但要放在**批次 3**，因为它和 `api.ts`（IP 卡片）强绑定，
适合和 §3.2 一起做，避免 `api.ts` 合并两次。

### 4.2 【cc074d89】性能：按需刷新 + 虚拟列表

**上游做了什么**：
- `app-data-context.ts`：`ProxiesContext` 增加 `registerConsumer`；
  `useProxiesData(active = true)` 用 `useEffect` 注册/注销消费者；
- `app-data-provider.tsx`：`refetchInterval: proxyViewConsumers > 0 ? 15000 : false`
  —— **没有页面消费代理数据时，停止每 15 s 轮询**；
- `pages/logs.tsx`：降序时用索引倒算，不再 `reverse()` 整个数组；
- `connection-table.tsx` / `connection-row-item.tsx`：只在挂载时构建行视图。

**对我们的价值**：ArkWeb 是 DOM 渲染，少 15 s 一次的整表刷新收益明显；
我们前端产物 ~9 MB，日志页几千条时 `reverse()` 的分配也真实存在。

**风险**：`useProxiesData` 的**签名变了**（多了 `active` 参数）。
我们在 `use-render-list.ts` 里调用它 → 合并时必须传 `true`。
另外 `app-data-provider.tsx` / `app-data-context.ts` 我们都没改过 → 可整取。

**建议**：跟，放批次 3。

### 4.3 依赖升级：必须核对的只有 `plugin-http`

| 依赖 | 变更 | 风险 |
|---|---|---|
| `@tauri-apps/plugin-http` | 2.8.3 → **2.10.0** | ⚠️ **高**。我们 `HttpPlugin.ets` 手写了 `fetch`/`fetch_send`/`fetch_read_body` 协议；2.10.0 若改了 `clientConfig` 字段名或分帧方式，会直接断掉所有网络请求 |
| `@tauri-apps/api` | 2.12.4 → 2.13.0 | ⚠️ 中。shim 依赖 `__TAURI_INTERNALS__.invoke`、`transformCallback`、`convertFileSrc`、`metadata` —— 需确认契约未变 |
| `@tauri-apps/plugin-fs` | 2.7.1 → 2.8.0 | 低（我们只用了 `exists`） |
| `@tauri-apps/plugin-dialog` | 2.8.4 → 2.9.0 | 低（`DialogBridge` 手写） |
| `@tauri-apps/plugin-opener` | 2.7.2 → 2.7.3 | 低 |
| `react-router` | 8.4 → 8.5.1 | 低（安全修复，我们用 HashRouter） |
| `monaco-editor` | 0.57 → 0.58 | 中（我们有 `editor.worker` 别名 hack） |
| `tar` | 7 → 8 | 低（构建脚本用） |
| `tz` 类、`tldts` | 新增 7.6.4 | 新增依赖 |

**结论**：升级依赖这件事**风险比功能大**。建议：
- **只升 `plugin-http` 到一个验证过的版本**，并重跑一遍「IP 信息 / 订阅下载 / WebDAV / 解锁检测」
  四条网络路径；
- 或不升，保持 2.8.3，只把 `proxy` 参数**按 2.8.3 的 schema 兼容处理**（先按需解析，宽容处理）。

---

## 5. 明确不跟的项

| 项 | 原因 |
|---|---|
| F12 TUN 默认 MTU 1500 | 我们固定 MTU 1400（真机验证值，`Constants.TUN_MTU`），改了就"连上但没网" |
| F18/F19 Windows / Linux 专属修复 | 平台不同 |
| O3 全局模式只显示 GLOBAL + 当前组 | **与主人明确要求冲突**，保留我们的「GLOBAL + 所有组」 |
| O7 Windows 服务重装 | 平台不同 |
| F7 REALITY short-id | 我们 YAML 由 mihomo Go 侧解析，无此问题 |
| Rust 后端重构（`06329c33` / `447ce3cc` / `929bb6a0`） | 我们后端是 ArkTS + Go bridge，不是 Rust |
| `package.json` 版本改 `2.6.0`（去掉 `-dev`） | 我们维护自己的版本号 |
| 应用内更新 UI | 鸿蒙无应用内升级通道 |

---

## 6. 冲突预测与合并顺序

### 6.1 需要手工合并的 31 个文件（按冲突严重度排序）

| 严重度 | 文件 | 上游改动 | 我们的改动 | 处理 |
|---|---|---|---|---|
| 🔴 高 | `services/delay.ts` | +30（重试 + 槽位） | +40（整组测速 + 并发 6） | 以上游为底，重放我们 2 处补丁 |
| 🔴 高 | `proxy/use-render-list.ts` | +114 / −72（4 提交） | +26（GLOBAL 列表 + 乐观选择） | 手工合并，重点在 `renderList` / `GroupCache` |
| 🔴 高 | `profile/profile-item.tsx` | +194 / −186（几乎是重排全文） | 2 处 `IS_OHOS` 脚本提示 | 重套补丁（改动点明确，易找） |
| 🟡 中 | `services/bindings.ts` | +16 / −4 | 命令名对齐 | 手工合（注意 `NoticeStatus` 去掉了 `'info'`） |
| 🟡 中 | `setting/mods/controller-viewer.tsx` | +22 | 隐藏开关 + 真配置 | 手工合 |
| 🟡 中 | `setting/mods/layout-viewer.tsx` | +27 | `prefer_system_titlebar` | 手工合 |
| 🟡 中 | `components/shared/proxy-control-switches.tsx` | ±1 | 隐藏 TUN 齿轮 | 手工合 |
| 🟢 低 | `main.tsx` | +15（Provider 重写） | 首行 import shim | 手工合（1 行） |
| 🟢 低 | `home/ip-info-card.tsx` | +22（outfox） | `staleTime` 30 s | 手工合（3 行） |
| 🟢 低 | 其余 22 个补丁文件 | 0~5 行 | — | 直接保留我们的版本 |

### 6.2 可以整文件取上游的（我们不冲突）

`src/services/api.ts`、`src/services/states.ts`、`src/services/preload.ts`、`src/services/i18n.ts`、
`src/services/update.ts`、`src/hooks/use-local-storage.ts`（新）、`src/hooks/use-head-state.ts`、
`src/hooks/use-clash-log.ts`、`src/hooks/use-connection-setting.ts`、`src/hooks/use-editor-document.ts`、
`src/utils/noop.ts`（新）、`src/components/connection/*`（4 个）、
`src/components/profile/groups-editor-viewer.tsx`、`src/components/setting/mods/misc-viewer.tsx`、
`src/components/setting/mods/tunnels-viewer.tsx`、`src/components/home/current-proxy-card.tsx`、
`src/pages/connections.tsx`、`src/pages/logs.tsx`、`src/pages/profiles.tsx`、
`src/providers/app-data-context.ts`、`src/providers/app-data-provider.tsx`、
`src/components/proxy/use-head-state.ts`、`src/types/proxy-view.ts`、`src/locales/*`（大部分）。

### 6.3 合并顺序（避免改两次）

```
① 先把「可整取」的文件全部覆盖（不碰补丁文件）
② 再合 3 个 🔴 高冲突文件（delay / use-render-list / profile-item）
③ 再合 🟡 中冲突文件
④ 最后合 🟢 低冲突文件
⑤ 处理 vite.config.mts / package.json（tldts、依赖版本）
⑥ npm install 重生成 lock
⑦ build-web.sh + build-hap.sh
```

---

## 7. 分批实施建议

### 批次 1（低风险，纯前端，1 天）
F1 / F2 / F9 / F10 / F11 / F13 / F14 / F17 / O1 / O4
—— 全部可整取或小补丁，产出一版能让主人先看效果的 HAP。

### 批次 2（需要 ArkTS 配合，3–4 天）
- **前置**：BUG-201 `get_base_config` camelCase、BUG-101 `save_profile_file` 校验
- F4 / F5（订阅 4 MiB + 命名）
- F6 / F8（全局模式 DIRECT、代理视图边界）
- F15（Muse AI）
- O6（延迟重测，合 `delay.ts`）
- **F16**（IP 卡片走 mixed-port，需改 `HttpPlugin`）
- **N1**（连接详情配规则，需 `tldts` + 校验）
- **N2**（自动跟随父 select 组，需 `GroupFollow.ets`）

### 批次 3（框架级，2–3 天）
- `186ec116`（去 foxact / foxts / compare-versions）
- `cc074d89`（registerConsumer + 虚拟列表）
- 依赖升级评估（**只动 `plugin-http` 一项，先验证**）

### 不做的
F12 / F18 / F19 / O3 / O7 / Rust 重构 / 版本号改名

---

## 8. 需要 Bug 修复对话核验的问题

> 这些是我评估时**无法从代码静态确认**的点，需要真机或实际跑一遍才能定。

| # | 问题 | 为什么重要 | 怎么验 |
|---|---|---|---|
| ~~Q1~~ | ~~`clientConfig.proxy` 形状~~ | ✅ **已核实**：`{ all: string \| { url, basicAuth?, noProxy? } }`，见 §3.2 | 已解决 |
| Q2 | `plugin-http` 2.10.0 的 JS 侧是否改了 `clientConfig` 字段名或分帧协议？ | 升错版本会断掉全部网络请求 | 对比 2.8.3 / 2.10.0 的 `dist-js/index.js`（我们本地有 2.8.3） |
| ~~Q3~~ | ~~`get_runtime_config` 返回类型~~ | ✅ **已核实**：返回**对象**（`AppBridge.ets:1586` → `readCoreConfig()` 解析 `/configs` 的 JSON）；前端 `cmds.ts:125` 也按 `IConfigData` 用。**但见 Q3b** | 已解决 |
| Q3b | `/configs` 返回的 `authentication` 是**只有用户名**还是要密码？ | 上游注释说「`/configs` only exposes usernames」，密码要从 runtime yaml 里按用户名反查。我们 `get_runtime_config` 走的是同一个 `/configs`，**没有** runtime yaml 的对象形态 | 看内核 `/configs` 实际返回；若确实只有用户名，需额外读 `get_runtime_yaml()` 并按 `authentication:` 行解析 |
| Q4 | `@ohos.net.http` 在 API 26 上是否支持 `maxLimit`（限制响应大小）？ | 决定 F4 是"事后判断"还是"请求时截断" | 查 API 26 文档 / 直接试 |
| Q5 | ArkWeb 的 `localStorage` 在应用升级（覆盖安装 HAP）后是否保留？ | §4.1 的 `use-local-storage` 存的是 UI 偏好，丢了要重设 | 装两版 HAP 覆盖，看「代理页折叠状态」是否保留 |
| Q6 | `useProxiesData(active)` 新签名在我们 `use-render-list.ts` 补丁处是否可直接传 `true`？ | 不传会变成"不注册消费者" → 代理页停止 15 s 刷新 | 合并后跑代理页，看延迟/流量是否还在更新 |
| Q7 | 我们 `get_exception` / `MediaUnlockService` 里 Muse AI 的判定现在是什么逻辑？ | F15 要按上游改 | 读 `MediaUnlockService.ets` + 对照上游 `feat` 实现 |
| Q8 | 我们的 `webapp/node_modules` 是 npm 装的（`package-lock.json`），加 `tldts` 后是否需要重装全部依赖？ | 影响构建时间 | 只 `npm install tldts@7.6.4 --save`，看 lock 是否只增一条 |

---

## 9. 参考依据（HarmonyOS 官方文档）

评估中用到的平台能力结论，均已查 HarmonyOS 开发者文档（API 26）：

| 结论 | 文档 |
|---|---|
| `domStorageAccess(true)` 开启 WebView DOM Storage（localStorage 前提） | `harmonyos-guides/web-cookie-and-data-storage-mgmt` |
| `HttpRequestOptions.usingProxy: HttpProxy {host, port, exclusionList}`（API 10+） | `harmonyos-references/js-apis-http` |
| 应用级代理用 `connection.setAppHttpProxy` + `usingProxy=true`，但它**不改系统代理** | `harmonyos-references/js-apis-net-connection` |
| 动态 `import()` 在 ArkTS/ArkWeb 下正常，由打包器切 chunk | `harmonyos-guides/arkts-dynamic-import` |
| `javaScriptProxy` / `registerJavaScriptProxy` 的注入契约 | `best-practices/bpta-arkweb-component-security`、`arkts-basic-components-web-webcontroller` |

> 注：`HttpProxy` 只有 `host/port/exclusionList`，**没有 basicAuth 字段** —— 这是 §3.2 必须用
> `Authorization: Basic` 请求头的原因。

---

## 10. 待主人拍板

1. **要不要跟 N1（连接详情配规则）和 N2（自动跟随父 select 组）？** 这两项是本次上游最重的新功能，
   各需 1–2 天 ArkTS 配套，且 N1 依赖先修 `save_profile_file`。
2. **要不要跟批次 3（去 foxact + 性能）？** 纯收益（更少依赖、更少轮询），但有框架风险。
3. **`plugin-http` 要不要升到 2.10.0？** 我的建议是**先不升**，只按 2.8.3 兼容解析 `proxy`。
4. **同步策略**：整包 rebase 到 `c6ef6771`，还是只挑上面批次 1/2 的项回移？
   （我的建议：**批次 1 整取 + 批次 2 选择性回移**，不整包 rebase）
