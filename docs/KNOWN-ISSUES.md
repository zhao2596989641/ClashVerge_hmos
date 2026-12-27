# 已知问题清单

> 这是 Bug 修复对话的**主工作清单**。按优先级从上到下处理；修完一条改一条状态，并在
> `journal/bugfix.md` 留证据。
>
> 状态：`✅ 已修`（代码已改）｜`🔧 部分修`｜`📋 未修`｜`❓ 待核实`｜`🚫 不适用`
> 优先级：`P0` 会丢数据/断网/阻断使用 ｜`P1` 用户可见假成功/死按钮 ｜`P2` 功能缺失/体验 ｜`P3` 低影响/清理
>
> **重要**：`✅ 已修` 只代表当前代码里有实现；2026-11-26 之后的改动**都还没真机验证**，
> 真机结论必须另标 `❓`。

## P0 — 会丢数据 / 断网 / 阻断使用

### BUG-011 切换订阅静默失败（路径：`patch_profiles_config` 参数形状）

- 位置：前端 `webapp/src/services/cmds.ts`、`bindings.ts`；后端 `AppBridge.ets` 的 `patch_profiles_config`。
- 证据：`bindings.ts` 生成的是 `invoke('patch_profiles_config', { profiles })`，`cmds.ts` 又手工包了
  `{ current: profiles.current }`，最终 ArkTS 收到 `{ profiles: { current } }`；后端只读
  `args['current']` → 恒返回 `{status:'skipped'}`。前端只看 `status === 'valid'`，所以点订阅没反应。
- 修复：`b96fe65`。后端同时认 `args['current']` 和 `args['profiles']['current']`；`cmds.ts` 不再二次包装；
  另外校验 uid 是否存在、索引损坏时返回 `invalid`。
- 状态：✅ 代码 / ❓ 真机

### BUG-115 保存 TUN 弹窗会把正在运行的 TUN 拆掉（P0 破坏性副作用）

- 位置：`AppBridge.patch_clash_config` → `patchCoreConfig()`（`AppBridge.ets:1652`）；
  mihomo `hub/route/configs.go` 的 `patchConfigs` / `tunSchema` / `ReCreateTun`。
- 证据：TUN 弹窗保存时前端发 `{tun:{...}}`，对象里**没有 `enable` 字段**；mihomo 的
  `tunSchema.Enable` 是非指针 `bool`，缺省 `false` → `pointerOrDefaultTun()` 得到 `Enable=false` →
  `ReCreateTun()` 走 `closeTunListener()`，把正在跑的 TUN 监听器关掉，但子进程 `status.json`
  仍写 `tun=true`，UI 继续显示“已连接”。
- 影响：用户在 TUN 开启状态下点「保存」或「重置为默认值」→ 网络立即断（TUN 被拆），
  界面不报错；只能靠关/开 TUN 恢复。比“设置不生效”严重得多。
- 修复方向：TUN 弹窗保存时不要把 `tun` 段 PATCH 给 mihomo（或补 `enable: true` 保持当前态）；
  与 BUG-102 的置灰/只读方案一起做。
- 修复：2026-12-01 `fix(bugfix)`。`patch_clash_config` 收到 `tun` 键一律剔除、不下发内核；
  TUN 设置入口也按主人决定隐藏（见 BUG-102），双保险。
- **真机反馈修复（2026-12-01 晚）**：开启 TUN 图标不变。原因：只在用户设置了「TUN 托盘图标」
  时才换图，没设置就保持默认。现补内置状态图；主人二次确认样式为：
  TUN 关 → 保持原默认白/黑 logo；TUN 开 → **品牌色渐变填充的 logo**
  （上 #F080C2 粉、下 #9882FA 紫，逐行插值预渲染为 `icons/tray_tun_gradient.png`，白/黑槽位共用；
  绿色渐变 #AED123→#10BB53 做过，主人觉得不协调，已换成品牌色）。
- 状态：✅ 代码（真机复测待验）｜ Owner：bugfix

### BUG-012 内容变更不重载内核（`applyRuntime` 被路径去重挡住）

- 位置：`AppBridge.applyRuntime()`、`CoreHost.applyConfig()`、`RuntimeConfig.write()`。
- 证据：`RuntimeConfig.write()` 永远写同一个 `verge/clash-verge.yaml`；`applyRuntime` 调
  `CoreHost.applyConfig(path)`，而后者在 `path === sentConfig` 时直接 return。切订阅、改 Merge/Rules/Proxies/Groups、
  自动更新、改链式代理都只改内容不改路径 → `reload.json` 的 seq 不变，内核继续跑旧配置。
- 修复：`b96fe65`。`applyRuntime` 已用 `lastChanged` 判过内容变化，改为 `CoreHost.forceApplyConfig(path)`。
- 状态：✅ 代码 / ❓ 真机

## 审计遗留：逐项状态对照

2026-11-26 的内部审计 23 项，当前代码上的状态如下（详细修复建议见 P1/P2/P3 的 BUG 条目）。
标「✅ 代码」的表示 `bc6fddb` / `5fabf0c` 里有实现，**但都还没真机验证**：

| 原编号 | 问题 | 修复证据 | 状态 |
|---|---|---|---|
| A1 | 端口占用检测恒 available | `core/PortProbe.ets`；`AppBridge.ets:332` `probe_listener`、`:385` `save_proxy_ports` 冲突返回 | ✅ 代码 / ❓ 真机 |
| A5 | 「更新 Geo」是 noop | `core/GeoUpdater.ets`；`MihomoBridge.ets:475 plugin:mihomo|update_geo` | ✅ 代码 / ❓ 真机 |
| A7 | provider 更新失败也弹成功 | `MihomoBridge.ets:417` 起改用 `mustCall`，非 2xx 抛错 | ✅ 代码 / ❓ 真机 |
| B1 | 自动备份无调度 | `core/BackupScheduler.ets`（60 s tick，定时 + 变更防抖） | ✅ 代码 / ❓ 真机 |
| B2 | 日志四项设置无效 | `common/Logger.ets:57 configure()`；`AppBridge.ets:168` 调用 | ✅ 代码 / ❓ 真机 |
| B5 | 订阅更新事件不发 | `profiles/ProfileScheduler.ets:104-114` 发 `verge://timer-updated` 等 | ✅ 代码 / ❓ 真机 |
| B7 | 「编辑文件」点了没反应 | `AppBridge.ets:1841` `view_profile` 调 `openLocalPath()` | ✅ 代码 / ❓ 真机 |
| C1 | 备份打包 core/runtime/logs | `core/BackupService.ets` 排除 core/runtime/logs/backups；2026-12-01 起图标目录改为 `filesDir/icons`，备份包含用户图标、排除 `icons/cache` | ✅ 代码 / ❓ 真机 |
| C2 | 内核日志 page 看不到 | `AppBridge.ets:1417` `get_runtime_logs` 增加 `core.log` | ✅ 代码 / ❓ 真机 |
| C3 | Windows 备份恢复假成功 | `core/BackupService.ets:178` 校验 `profiles.json`/`verge.json` | ✅ 代码 / ❓ 真机 |
| C4 | `vpn-status.json` 双进程竞争 | 仍是读改写；影响低，未观察到真机问题 | 📋 未修（P3） |
| C8 | `profiles.chain` 恒 `[]` | `ProfileStore.ets:182` 与 `AppBridge.ets:1804` 都写 `chain=[]`；真实链路在 `proxy-chain.json` | 📋 未修（P3，是否被前端消费待确认） |

## P1 — 用户可见的假成功 / 死按钮

### BUG-101 `save_profile_file` 恒返回 `valid`，非法 YAML 也照收

- 位置：`entry/src/main/ets/bridge/AppBridge.ets:1853` 起
- 证据：`outcome['status'] = 'valid'` 无条件返回；没有 YAML 解析/回滚。
- 影响：用户在 Monaco 里改坏订阅文件，界面提示保存成功，下一次重载内核才报错；
  上游会校验并回滚，我们不会。
- 建议：用 Go 桥加一个 YAML 校验（mihomo 已有 yaml 解析），失败返回 `invalid` 并保留原文件；
  做不到就至少做括号/缩进级别的快速检查，并把错误回给前端。
- 状态：📋 未修 ｜ Owner：bugfix

### BUG-102 TUN 弹窗（设置 → 虚拟网卡模式）整页无效，且保存有破坏性副作用

> 2026-12-01 晚复核实锤。主人问的「第一个弹窗」就是它。
> 入口：首页/设置页 TUN 卡片的 info 图标（`components/shared/proxy-control-switches.tsx:201`）。

- 位置：`webapp/src/components/setting/mods/tun-viewer.tsx`（9 个可编辑项：stack / dns-mode /
  device / auto-route / strict-route / auto-detect-interface / dns-hijack / mtu / route-exclude-address，
  linux 下还多一个 auto-redirect，但本机 `getSystem()` 返回 `unknown` 所以不显示）。
- **为什么全部无效**：`RuntimeConfig.overrides()` 在 `tun` 段**整个重建对象**（只留
  `enable / stack / mtu / auto-route / auto-detect-interface / dns-hijack`），
  用户改的 `device` / `dns-mode` / `strict-route` / `route-exclude-address` / `auto-redirect` 被整段丢弃；
  剩下 6 项被写死成 `mips / 1400 / false / false / any:53`。起 TUN 时 `bridge/main.go` 的
  `mergeTun()` 再强制一遍。
- **破坏性副作用（P0）**：保存时 `patch_clash_config` 会把 `{tun:{...}}` 原样 PATCH 给 mihomo
  （`AppBridge.patchCoreConfig`）。这个 tun 对象**没有 `enable` 字段**，而 mihomo
  `hub/route/configs.go` 的 `tunSchema.Enable` 是**非指针 bool**，缺省即 `false` →
  `ReCreateTun()` 判定 `Enable=false` → `closeTunListener()` 关闭正在运行的 TUN。
  表现：TUN 明明显示已连接，实际流量全断（“连上但没网”），直到下次开关 TUN。
- **平台能力核查（不是“鸿蒙没有 API”）**：
  - MTU 由 VpnExtension 的 `VpnConfig.mtu` 决定，可以随配置改；stack 也能传。
  - 但实际只有 `mips` 可用：`gvisor` / `mixed` 需要内核带 `with_gvisor` 构建标签（`build-core.sh` 没编）；
    `system` 栈要 `auto-route=true` 自己管路由，而路由已由系统 VPN 配好、必须关掉。
  - `device` / `dns-mode` / `strict-route` / `route-exclude-address` 技术上是透传项，不存在平台限制。
- 建议（等主人拍板）：
  1. **必须修**：保存 TUN 弹窗不得 PATCH `/configs` 的 tun 段（或至少补 `enable` 保持当前状态）；
  2. 推荐：整页改只读展示真实生效值 + 顶部说明「鸿蒙固定 mips / MTU 1400 / 路由由系统 VPN 托管」；
  3. 若主人要「能调」：至少把 MTU 做成真配置（`Constants.TUN_MTU` / VpnConfig / mergeTun 三处同步，
     改完必须真机验证大包），stack 仍建议锁死 mips。

#### 逐项适配可行性（2026-12-01 晚核实，源码证据）

| # | 字段 | 结论 | 依据 / 工作量 |
|---|---|---|---|
| 1 | TUN 模式堆栈 | **部分** | 只有 Mips 真机验证过；System 理论可用（sing-tun `NewSystem` 存在，且我们 /30 有下一个地址），但未验证；gVisor/Mixed 需要内核带 `with_gvisor` 重编（sing-tun `stack_gvisor_stub.go` 直接返回 `ErrGVisorNotIncluded`），包体/稳定性未知。建议锁死 Mips。 |
| 2 | DNS 模式 | 可做但风险高 | 透传给 sing-tun；取值不当会让 DNS 全挂（系统 DNS 走 172.19.0.2 + hijack）。建议只读。 |
| 3 | 虚拟网卡名称 | **做不了** | fd 模式下 sing-tun 用 `getTunnelName(fd)` 的真实网卡名覆盖 device（`listener/sing_tun/server.go:157-163`），系统给什么名字就是什么。 |
| 4 | 自动设置全局路由 | **做不了（必须 false）** | 路由由 VpnExtension `VpnConfig.routes` 提供；auto-route=true 会让 mihomo 用 netlink 改路由，沙箱权限不足且与系统 VPN 冲突。 |
| 5 | 严格路由 | **做不了** | sing-tun 只在 `AutoRoute && StrictRoute` 时使用（`tun_linux.go:1000` 等），auto-route 必须 false。 |
| 6 | 自动选择流量出口接口 | **做不了（必须 false）** | 置 true 会启动 NetworkUpdateMonitor/DefaultInterfaceMonitor（netlink 监控），失败会导致 TUN 起不来（`listener/sing_tun/server.go:343-390`）。 |
| 7 | DNS 劫持 | 可做（需校验） | 透传给 `mergeTun` 即可；但**必须包含 `any:53`**，否则系统 DNS 不被劫持、解析全失败。建议只读或允许追加、强制保留 any:53。 |
| 8 | 最大传输单元 MTU | **能做（推荐）** | 三处同步：Extension `VpnConfig.mtu`、`tun.json`/`child.go`、Go 侧 `mergeTun`（改成从配置读，不再写死 1400）；改完必须真机验证大包（不一致会“连上没网”）。不需要改 C ABI。 |
| 9 | 排除自定义网段 | 理论能做、工作量大 | fd 模式 mihomo 不建路由，排除要在 `VpnConfig.routes` 里算“默认路由补集”，复杂且未验证。建议先只读。 |

> 结论：9 项里**值得且能做的是 MTU**；DNS 模式/DNS 劫持可选但风险高；堆栈只建议留 Mips；
> 其余 5 项是架构/系统 VPN 决定，做不了或不该开。
- **主人决定（2026-12-01）**：不做适配，**直接隐藏入口**——首页与设置页 TUN 卡片的设置齿轮不再显示，
  `TunViewer` 在鸿蒙不挂载；同时 `patch_clash_config` 剔除 `tun` 段（BUG-115 守卫）。
- 修复：2026-12-01 `fix(bugfix)`，见 [HANDOFF-2026-12-01-ADAPTATIONS.md](HANDOFF-2026-12-01-ADAPTATIONS.md) §1。
- **真机反馈修复（2026-12-01 晚）**：打开系统标题栏后「太宽」。原因：沉浸式把 DecorHeight
  设成了 67vp，切回系统标题栏时没有还原。现在 `WindowChrome.attach` 首次读取
  `getWindowDecorHeight()` 记为系统默认值，打开系统标题栏时还原默认高度。
- 状态：✅ 代码（真机复测待验）｜ Owner：bugfix

### BUG-103 外部控制器（含 CORS 子弹窗）整块无效

> 2026-12-01 晚复核实锤。主人问的「第二张图」就是它。
> 入口：设置 → Clash 设置 → 「外部控制器」行（`setting-clash.tsx:303`）；右侧齿轮是 CORS 弹窗。

- 位置：`webapp/src/components/setting/mods/controller-viewer.tsx`（启用开关 / 地址 / 密钥）、
  `webapp/src/components/setting/mods/external-controller-cors.tsx`（allow-origins / allow-private-network）。
- **启用开关**：前端写 `enable_external_controller` 到 `verge.json`，ArkTS **从来没有读过**这个键
  （全仓只有 `VergeConfig.ets:103` 的默认值）→ 完全没有效果。
- **地址 / 密钥**：`RuntimeConfig.overrides()` 强制 `external-controller=127.0.0.1:9090` + 应用内 secret；
  更关键的是 mihomo 的 `PATCH /configs` schema（`hub/route/configs.go:41` `configSchema`）
  **根本没有 external-controller / secret 字段** → 保存必定静默无效。
- **CORS**：前端保存后调 `restartCore()`，但重启会重写运行时配置，`overrides()` 每次都强制
  `allow-origins:['*']` + `allow-private-network:true` → 改了必被覆盖。
- **平台能力核查（重要，不是“鸿蒙没有 API”）**：
  - 外部控制器是 **mihomo 自己的 TCP 端口**，和鸿蒙 API 无关。地址/密钥/CORS **技术上都能做成真的**，
    只要改 `RuntimeConfig.overrides()` + 同步 `MihomoBridge` / `MihomoWsHost` / `AppBridge.coreHeaders`
    三处（后两者硬编码 `CONTROLLER_PORT` / `secret`）+ 重启内核。
  - **唯一的真实平台限制**：上游 Windows 版用 `external-controller-unix`（unix socket）给应用自己用、
    TCP 只给第三方；而 **ArkTS 的 `@ohos.net.socket` 没有 Unix domain socket**
    （SDK `@ohos.net.socket.d.ts` 只有 TCP/UDP），所以应用自身控制通道只能用 TCP loopback。
    推论：「启用外部控制器」这个开关无法做成「应用能用、外部不能用」——只能整体开/关，
    而整体关掉应用自己就控制不了内核。这个开关本身建议置灰并说明原因。
- 建议（等主人拍板）：
  1. 「启用外部控制器」开关置灰（或改成「应用内控制器（强制启用）」只读展示）；
  2. 地址/密钥/CORS 二选一：**做成真配置**（推荐，工作量中等，改密钥要同时刷新前端 REST/WS，
     否则 401）或置灰只读展示真实值；
  3. 地址建议限制为 loopback（允许改端口，不允许改成 0.0.0.0）。

#### 做成真配置的改动范围（2026-12-01 核实）

- 统一配置源：`verge.json` 增加 `external_controller_port` / `external_controller_secret`（或独立 json），
  作为唯一真源；`core-secret.txt` 仅作首次生成。
- 需要跟着改的读取点：
  - `RuntimeConfig.overrides()`（写 `external-controller` / `secret`）；
  - `AppBridge`（7 处硬编码 `127.0.0.1:${CONTROLLER_PORT}` + `coreHeaders()`）；
  - `MihomoBridge.setController/setSecret`（启动时和保存后）；
  - `MihomoWsHost.setController/setSecret`；
  - `MediaUnlockService`（控制器端口兜底）；
  - `TrayWs` + `TrayPanel`（**独立进程**，要读同一配置 + `core-secret.txt` 或新 secret 文件）。
- 生效方式：保存后强制重载内核（控制器端口/密钥只在 `hub.Parse` 时生效），并重建 WS 连接。
- CORS 最简单：`overrides()` 不再无条件强制，用户设过就用用户的；`restart_core` 后生效。
- 风险：改密钥/端口瞬间前端 REST/WS 会 401/断连，需要重连与重试；改端口还要防冲突（已有 PortProbe）。
- **主人决定（2026-12-01）**：启用开关**隐藏**（不置灰）；地址/密钥/CORS 做真适配。
- 修复：2026-12-01 `fix(bugfix)`：
  - 新增 `core/ControllerInfo.ets` 作为运行时唯一真源；`verge.json` 新增
    `external_controller_port` / `external_controller_secret`；所有 REST/WS/托盘进程改读它；
  - `patch_clash_config` 拦截 `external-controller` / `secret`：校验回环地址 + 端口探测 →
    落盘 → 重载内核 → `/version` 自检（20 s）→ 失败自动回滚并报错；
  - CORS 改用用户配置，但自动追加页面 origin（避免用户改白名单把应用自己拦掉）；
  - `get_verge_config` 脱敏密钥；`controller-viewer` 隐藏启用开关。
  - 详见 [HANDOFF-2026-12-01-ADAPTATIONS.md](HANDOFF-2026-12-01-ADAPTATIONS.md) §2（**待主对话复核**）。
- **真机反馈修复（2026-12-01 晚）**：输入 7890（mixed-port）时之前要等约 20 s 自检失败才报错。
  原因：bind 探测在部分套接下误判空闲。现在保存前做三级快速判定：
  ① 比对 Clash 自己占用的端口（mixed/socks/http/redir/tproxy/LocalServer）→ 立即报「已被 Clash 的 mixed-port 占用」；
  ② TCP connect 判活（有程序在听就立即失败）；③ bind 兜底。只有都通过才重载内核。
- 状态：✅ 代码（真机复测待验）｜ Owner：bugfix

### BUG-104 托盘图标：设置里 3 个「自定义图片」入口全部无效（不是 Windows 变色图标）

> 2026-12-01 晚复核。回答主人问题：设置里能改的是**自定义图片**，不是 Windows 那种随状态变色的内置图标。

- 鸿蒙版可见的托盘相关项（`layout-viewer.tsx`）：
  - `commonTrayIcon`（通用托盘图标，选 png/ico）→ 写 `common_tray_icon`；
  - `systemProxyTrayIcon`（系统代理托盘图标）→ 写 `sysproxy_tray_icon`；
  - `tunTrayIcon`（TUN 托盘图标）→ 写 `tun_tray_icon`；
  - `tray_proxy_groups_display_mode` / `tray_inline_outbound_modes`（面板展示方式）。
- 鸿蒙版**看不到**的项：`tray_icon`（单色/彩色）与 `enable_tray_speed` 是 `OS === 'macos'` 才渲染；
  `enable_tray_icon` 整段被注释掉（所有平台都没有）。
- 后端现状：`entry/src/main/ets/core/TrayIcon.ets:50-51` 永远加载包内
  `icons/tray_white.png` / `icons/tray_black.png`，只读 `tray_event`，
  **三个 `*_tray_icon` 键没有任何代码读取**；`tray_proxy_groups_display_mode` 等面板项也无人读取。
- **平台能力核查（重要）**：`@hms.pcService.statusBarManager` 提供
  `updateStatusBarIcon(context, {white, black})`（API 12+，本 SDK 已声明），
  图标是 `PixelMap`，支持 PNG/SVG 等格式 → **自定义图标可以实现**，
  **状态换图（TUN 开/关切换图标）也可以实现**。不存在“鸿蒙不能自定义托盘图标”的限制。
- **为什么主人只看到两个**：`settings.components.verge.layout.fields.systemProxyTrayIcon` 的
  `data-setting-target` 含 `systemProxy`，命中 shim 的 `HIDDEN_HINTS` `/systemProxy/iu`（为隐藏系统代理
  开关而加的全局规则），所以「系统代理托盘图标」整行被 CSS 隐藏——不是组件缺失。
- 影响：用户选完图保存成功，托盘毫无变化；预览还会 404（见 BUG-105）。
- 方案（等主人拍板，二选一）：
  1. **实现自定义图片**：读 `verge/icons/common.*` / `tun.*`，启动和 TUN 状态变化时调
     `updateStatusBarIcon`；`sysproxy_tray_icon` 因鸿蒙无系统代理，改为「代理模式」状态图或置灰；
  2. **只保留状态换图**（不开放自定义图）：内置两套图，TUN 开/关切换，设置项隐藏。
- **主人决定（2026-12-01）**：两项都做；非 TUN 状态保持现状（默认白/黑填充图）。
- 修复：2026-12-01 `fix(bugfix)`：`TrayIcon.refresh(tunOn)` 在启动/TUN 开关/校准/改设置后刷新；
  TUN 关 = 常规自定义图（未设则默认白/黑），TUN 开 = TUN 自定义图（未设则退回常规）。
  详见 [HANDOFF-2026-12-01-ADAPTATIONS.md](HANDOFF-2026-12-01-ADAPTATIONS.md) §3。
- 状态：✅ 代码 / ❓ 真机 ｜ Owner：bugfix

### BUG-116 「优先使用系统标题栏」被误判为不支持（实际可支持）

- 位置：`webapp/src/ohos/shim.ts` 的 `UNSUPPORTED_HINTS` 含 `/preferSystemTitlebar/`（置灰 + “鸿蒙暂不支持”）；
  `webapp/src/components/setting/mods/layout-viewer.tsx:127` 用 `useWindowDecorations()`（Tauri
  `is_decorated` / `set_decorations`）；`entry/src/main/ets/entryability/EntryAbility.ets:208`
  固定做沉浸式（`setWindowDecorVisible(false)` + 三键 + 67vp + hover 关闭）；
  shim 固定给 header 注入 `padding-right:150px`。
- 现状：开关点了没反应（`plugin:window|set_decorations` 未注册 → JsBridge 对 `plugin:window|*`
  静默返回成功），`is_decorated` 恒 true，行还被置灰。
- **平台能力核查**：`@ohos.window` 公开 API 齐全——`setWindowDecorVisible(bool)`（API 11+）、
  `setWindowDecorHeight(vp, 37–112)`、`setWindowTitleButtonVisible(...)`、`setTitleAndDockHoverShown(...)`。
  完全可支持。
- 主人定义的语义（2026-12-01）：
  - **关闭**（现状）= 隐藏原生标题栏、保留系统三键、右上角按钮避让（header 右 padding 150px）；
  - **打开** = 显示系统标题栏、不再避让。
- 适配方案：
  1. `verge.json` 增加 `prefer_system_titlebar`（默认 false），启动时由 `EntryAbility` 应用；
  2. `EntryAbility.applyImmersiveTitleBar` 拆成 `applyTitleBarMode(preferSystem)` 两个分支；
  3. `patch_verge_config` 收到该键立即应用（像 `theme_mode` 一样）；
  4. `layout-viewer` 该行改成读/写 `verge.prefer_system_titlebar`（不再用 window decorations）；
  5. `shim.ts` 从 `UNSUPPORTED_HINTS` 移除，并把 150px 避让改为按状态注入（原生通过事件或
     `window.__cgDecorated` 告知，或用 `plugin:window|is_decorated` 真实返回）。
- 风险 ❓：运行时切换 decor 可见性可能导致 WebView 重排/闪烁，必须真机验证；`setWindowDecorHeight`
  在显示标题栏时的合适值也要试。
- 修复：2026-12-01 `fix(bugfix)`：新增 `common/WindowChrome.ets`；`verge.json` 增加
  `prefer_system_titlebar`（默认 false）；`EntryAbility` 启动应用、`patch_verge_config` 即时切换；
  shim 去掉置灰并按模式注入/撤销 150 px 避让；`layout-viewer` 改读该键。
  详见 [HANDOFF-2026-12-01-ADAPTATIONS.md](HANDOFF-2026-12-01-ADAPTATIONS.md) §4。
- 状态：✅ 代码 / ❓ 真机 ｜ Owner：bugfix

### BUG-105 自定义托盘图标文件名约定不一致，预览必 404

- 位置：前端 `layout-viewer.tsx:43-46` 拼 `filesDir/icons/${name}-${updateTime}.png`（连字符、`filesDir/icons`）；
  后端 `IconService.copyIcon()` 写 `verge/icons/${name}_${currentT}.${ext}`（下划线、`verge/icons`）。
- 影响：即使 BUG-104 实现了托盘图标，选完图预览仍是 404 裂图——**命名和目录两处都不一致**。
- 建议：统一命名与目录（建议后端返回实际路径，前端直接用返回值；或两端都改成 `verge/icons/name-updateTime.png`）。
- 修复：2026-12-01 `fix(bugfix)`：按上游约定统一为 `filesDir/icons/<name>-<current_t>.<ext>`（连字符），
  `IconService` 写入/清理与托盘读取都用同一套；兼容旧 `verge/icons/<name>_*`。备份同步包含 `filesDir/icons`。
- 状态：✅ 代码 / ❓ 真机 ｜ Owner：bugfix

### BUG-106 代理提供者面板永久不渲染

- 位置：`entry/src/main/ets/bridge/AppBridge.ets:2184` 起：`providerState='ready'`、
  `providers=[]` 写死；前端在空数组时整块 `return null`。
- 影响：上游的「代理提供者」功能在鸿蒙上完全不可见；用户无法更新/健康检查 provider。
- 补充：`AppBridge.ets:1551` 的 `sync_runtime_providers` 也是恒返回 `null` 的 noop，
  即使补上列表也不会同步运行态。
- 建议：映射 mihomo `/providers/proxies` + `/providers/rules` 到 `providers`，并实现
  `sync_runtime_providers`；如果本轮不做，至少在文档里标「未实现」，不要让它看起来像加载失败。
- 状态：📋 未修 ｜ Owner：bugfix

### BUG-107 日志/设置里的 `auto_check_update` 是假检查

- 位置：`webapp/src/components/setting/mods/misc-viewer.tsx:25,58` 写 `auto_check_update`（前端兜底 `true`，
  但 `VergeConfig.ets:69` 的后端默认是 `false`，设置页显示与真实默认不一致）；
  `AppBridge.ets:135 plugin:updater|check` 恒返回 `null`；`system-info-card.tsx:70` 启动 5 s 后自动调用，
  `info?.available` 为 false 时弹「已是最新版本」。
- 影响：用户以为检查过更新，实际什么都没查；每次冷启动可能弹一次假成功。
- 建议：要么实现 GitHub Release 检查（走 `HttpClient`，对比 `get_version`），
  要么隐藏 `auto_check_update` 并去掉自动检查；「检查更新」行保留跳 Release。
- **决策（2026-12-01 主人）**：保持现状，包括设置页「检查更新」按钮与启动后自动检查，都不改。
  不再作为 bug 跟踪。
- 状态：🚫 主人决定保持现状 ｜ Owner：main

### BUG-108 `update_profile` 下载失败只打日志，前端当成功

- 位置：`entry/src/main/ets/bridge/AppBridge.ets:1915-1928`
- 证据：下载失败只 `Log.w` 后 `return null`，没有 throw；前端 `mutate` 收到 null 视为成功。
- 影响：手动更新订阅失败仍弹「更新成功」，用户以为订阅已更新，实际还是旧配置。
- 建议：失败时 throw（带上 HTTP 状态/原因），让前端 `mutate` 走错误提示；
  成功时返回真实的新内容/时间。
- 修复：`b96fe65`。失败改为 `throw new Error(error)`；当前订阅更新成功后 `applyRuntime()` 强制重载；
  更新时传入的临时 `option`（with_proxy/self_proxy）会合并进本次下载，不再被丢弃。
- 状态：✅ 代码 / ❓ 真机 ｜ Owner：bugfix

### BUG-109 `patch_base_config` 保存失败静默成功

- 位置：`entry/src/main/ets/bridge/MihomoBridge.ets:308-315`
- 证据：用 `MihomoBridge.call` 而不是 `mustCall`，非 2xx 不抛错、直接返回 null。
- 影响：在设置里改 Clash 基础配置，内核拒绝/端口冲突时界面仍显示保存成功。
- 建议：改用 `mustCall`；失败时把内核返回的错误抛给前端。
- 修复：`b96fe65`。`mustCall` 支持 body，`patch_base_config` 改用它；非 2xx/网络错误会抛给前端。
- 状态：✅ 代码 / ❓ 真机 ｜ Owner：bugfix

## P2 — 功能缺失 / 契约不一致 / 体验

### BUG-201 `getBaseConfig` 返回 kebab-case，前端类型是 camelCase（→ 主页 IP 卡 TypeError）

- 位置：`entry/src/main/ets/bridge/MihomoBridge.ets` 的 `plugin:mihomo|get_base_config`
  直接返回 mihomo `/configs` 原始键（`mixed-port` / `bind-address` / `allow-lan` / `log-level`）；
  `webapp/vendor/tauri-plugin-mihomo-api/bindings/BaseConfig.ts` 期望
  `mixedPort` / `bindAddress` / `allowLan` / `logLevel`。
- 真机症状（2026-12-27 主人截图）：**主页 IP 信息卡显示红字
  `Cannot read properties of undefined (reading 'trim')`**，而托盘菜单 IP 正常
  （托盘走 `TrayPanel.ets` 自己的 `HttpClient`，不碰 `getBaseConfig`）。
- 根因：上游 `getIpInfo()` → `resolveIpProxy()` 解构 `bindAddress` 得到 undefined，
  `getProxyHost()` 的 `bindAddress.trim()` 抛 TypeError；该调用在 IP 服务重试循环**之外**，
  错误原样冒到卡片上。回归引入点：`7e79c59` 上游批次 A+B 整取后新增 `resolveIpProxy`。
- 修复：`get_base_config` 返回前递归做 kebab→camel 归一化（`camelizeConfig`，原始键保留），
  兜底对象也改用 camelCase 键并补 `bindAddress` / `allowLan` / `authentication`。
- 状态：✅ 代码（HAP 76,445,555 B，2026-12-27 12:14）/ ❓ 真机
- 验证判据（真机）：主页 IP 卡正常显示节点出口 IP；不再出现 `trim` 报错。

### BUG-202 代理视图缺 `fixed`，图钉永不显示

- 位置：`AppBridge.ets:2234 groupRecord()` 没有 `fixed` 字段；`selected-nodes.json` 路径 helper 存在但无人读写。
- 影响：代理页「已固定」图钉不显示，取消固定无效果；用户无法判断当前固定节点。
- 建议：从 `verge/selected-nodes.json` 或内核 `now` 回填 `fixed`；或明确移除该 UI。
- 状态：📋 未修 ｜ Owner：bugfix

### BUG-203 拖 YAML 导入订阅读不到内容

- 位置：`webapp/src/pages/profiles.tsx:124` 监听 `onDragDropEvent`，`readTextFile` 来自
  `@tauri-apps/plugin-fs`；ArkTS 只注册了 `plugin:fs|exists`，没有 `read_text_file`，
  也没有任何 drag-drop 事件源。
- 影响：把 YAML 拖进窗口没有任何反应；用户以为支持拖拽。
- 建议：实现 ArkWeb 的拖放事件 + `plugin:fs|read_text_file`，或去掉拖拽提示/监听。
- 状态：📋 未修 ｜ Owner：bugfix

### BUG-110 `unfixed_proxy` 取消固定失败静默

- 位置：`entry/src/main/ets/bridge/MihomoBridge.ets:410-416`
- 证据：用 `call` 而不是 `mustCall`，DELETE 失败也返回 null。
- 影响：用户点「取消固定」失败时无提示，图钉状态可能与实际不一致。
- 建议：改用 `mustCall`；与 BUG-202 的 `fixed` 回填一起修。
- 修复：`b96fe65`。改用 `mustCall`；成功后同步删除 `verge/selected-nodes.json` 里该组的记录，
  避免下次重载时 `replaySelections()` 把用户刚取消的固定又 PUT 回去。
- 状态：✅ 代码 / ❓ 真机 ｜ Owner：bugfix

### BUG-113 坏 `profiles.json` / `verge.json` 可能被空库/默认值覆盖

- 位置：`profiles/ProfileStore.ets` 的 `parseFailed` / `save()`；`config/VergeConfig.ets` 的 `load()` / `save()`。
- 证据：两个类在“主文件损坏且无可用 `.bak`”时都会保留默认值继续跑；`ProfileStore.save()` 不检查
  `parseFailed`，`VergeConfig.patch()` 下一次保存就会把默认值整份写回。用户后续任意一次操作都可能永久覆盖坏文件。
- 修复：`b96fe65`。两边都增加写保护：损坏时 `save()` 拒绝写盘并记 error；`ProfileStore.resetCache()`
  与 `VergeConfig.reload()`（备份恢复路径）会解除；`patch_profiles_config` / `patch_verge_config`
  在写保护期间向前端返回错误，不再假装保存成功。
- 状态：✅ 代码 / ❓ 真机 ｜ Owner：bugfix

## P3 — 低影响 / 清理

### BUG-301 `profiles.chain` 恒为 `[]` 的死字段

- 位置：`profiles/ProfileStore.ets:182` 写 `root['chain'] = []`；
  前端 `IProfiles_Serialize` 类型里根本没有 `chain`，实际链路在 `proxy-chain.json`。
- 影响：无 UI 影响，只是 profiles.json 多一个永远为空的字段。
- 建议：删除写入；或如果上游语义需要，改为真实同步。
- 状态：📋 未修 ｜ Owner：bugfix

### BUG-302 首页「系统代理地址」文案可能误导

- 位置：`webapp/src/providers/app-data-provider.tsx:176-192` 在系统代理无效时回退
  `127.0.0.1:<mixed-port>`；`clash-info-card.tsx:74` 标为「系统代理地址」。
- 影响：鸿蒙没有系统代理，这个值实际是「本机 mixed-port，可手动填给其它应用」。
  显示本身有用（README 也这么引导），但文案容易被理解为「系统代理已生效」。
- 建议：改为「本机代理地址」或加 tooltip；**这是产品文案决定，先问主人**，不要直接删。
- 状态：❓ 待产品决定 ｜ Owner：main

### BUG-304 UDP 直连全部失败（`netlinkrib: permission denied`）——国内流量「像在走代理」

- 位置：`core/mihomo-1.19.34/component/iface/iface.go` 的 `getCache()`；
  触发点 `component/loopback/detector.go:99 CheckPacketConn → iface.IsLocalIp()`。
- 现象（真机 2026-12-08 日志）：B 站 / 华为应用市场**规则判定全是 DIRECT**，但
  **UDP 直连 4370 次全部失败**（TCP 直连 1287 次 0 失败）。用户感受是「国内 App 还在走 VPN」——
  实际是 QUIC(HTTP/3) 先失败再退回 TCP，每次都先卡一下；B 站 CDN `111.17.77.15` 重试 2550 次。
- 根因：`anet.Interfaces()` 在非 android 平台走标准库 `net.Interfaces()` → netlink；
  鸿蒙沙箱**禁止 netlink**（EPERM）。`interface_android.go` 靠 `_android` 文件名后缀只在 Android 编译，
  我们是 `GOOS=linux`，永远走 netlink 分支。`IsLocalIp` 出错后错误上抛到 `CheckPacketConn`，
  **所有 UDP DIRECT 连接被拒**。TCP 不受影响，因为 `CheckConn` 不调 iface。
- 修复：`getCache()` 枚举失败时**降级为空缓存**并打 warn，不再把错误上抛。
  安全性：mihomo 自身出站不经过 TUN，失去 `IsLocalIp` 环路保护不会自环（TCP 1287/1287 成功为证）。
- 状态：✅ 代码（内核重编 + HAP）/ ❓ 真机
- 验证判据（真机）：`core.log` 里 `netlinkrib` 应变成
  `iface: enumerate interfaces failed (...), degrade to empty cache` 的 warn，且 B 站播放不再频繁重连。
- ⚠️ 后续跟进上游时注意：这是**我们对内核的唯一一处源码修改**（`iface.go`），
  升级 mihomo 版本需要重新打这个补丁。

### BUG-305 托盘面板点「关闭 TUN」后菜单自动缩起（开 TUN 不会）

- 位置：`bridge/AppBridge.ets` 的 `toggleTun()` / `syncTrayIcon()`。
- 现象（真机 2026-12-08 17:46 日志）：左键托盘菜单点开关，
  **关 TUN 后菜单自动收起**（像点了别处），**开 TUN 后菜单保持**。
- 日志证据（同一秒内两次点击，进程 38447=面板 / 37899=主进程）：

  | 时刻 | 开 TUN | 关 TUN |
  |---|---|---|
  | 图标更新 | `icon refreshed tun=true` 42.152 | `icon refreshed tun=false` 44.356 |
  | 面板 hide | 42.185（图标更新后 33ms） | 44.297 |
  | 网络事件 | `vpn is available` 41.446 | `vpn is lost` 44.296 → hide 44.297（**1ms**） |
  | 面板恢复 | 43.415 `page show again`（1.2s 后系统自动 restore） | **无恢复** |

- ⚠️ 第一次修复（`8583f10`：把 `syncTrayIcon()` 提到 `TunController.stop()` 之前）**真机无效**
  （主人 2026-12-08 20:36 复测仍收起）。
- 2026-12-08 20:36 复测日志（面板 pid 34004 / 主进程 app.log）修正了认知：

  | 时刻 | 事件 |
  |---|---|
  | 20:36:23.550 | 面板 `tun command sent: false` |
  | 20:36:23.566 | 主进程 `[Tray] icon refreshed tun=false`（只差 15ms，已提前） |
  | 20:36:23.567 | `[CoreHost] tun stop requested` |
  | 20:36:23.581 | `[Tun] vpn extension stopped` |
  | 20:36:23.582 | `[Http] app http proxy cleared (tun off)` |
  | 20:36:23.586 | 面板 `state pushed` |
  | 20:36:23.600 | 面板 `onPageHide`（收起） |

- 对照实验（同一份日志）：连点「全局 / 直连 / 全局 / 规则」四次，面板**都不收**；
  开 TUN 两次也不收。说明不是面板自身状态刷新，锁定在关 TUN 分支。
- 排除项：**2in1 没有「VPN 钥匙图标」**（主人确认；文档那句是通用设备描述，不适用于 2in1），
  因此「VPN 图标消失导致状态栏重排收面板」的假设作废。
- 当前状态：🔧 诊断中。本版（`d8b5af4` 待提交）把「清 app 级代理」延后 1.2s，
  目的是把「清代理」与「停 VPN」在时间上错开；同时加了
  `stopVpnExtensionAbility begin/end`、`deferred app http proxy clear` 打点。
  复测后看 `onPageHide` 紧跟哪一条即可定位。
- 真机判据：若面板仍收，导出日志里 `onPageHide` 之前最后一条是 `stopVpnExtensionAbility end`
  还是 `deferred app http proxy clear`。

### BUG-306 托盘图标与 TUN 开关不同步（关了 TUN 图标还是紫的，或反之）

- 位置：`core/TunController.ets` 的 `start()/stop()`、`core/TrayIcon.ets` 的 `refresh()`。
- 现象（主人真机反馈 2026-12-08）：快速切换 TUN 时，托盘图标偶尔与开关状态不一致。
- 日志实锤（`clash-verge-logs-20261208-204521` 的 app.log）：

  ```
  12:42:52.002  [Ability] tray command: tun-on
  12:42:52.035  [CoreHost] tun request sent
  12:42:52.618  [Ability] tray command: tun-off      ← 0.6s 后又点了关
  12:42:52.625  [Tray] icon refreshed tun=false
  12:42:52.641  [Tun] vpn extension stopped
  12:42:52.644  [CoreHost] tun is up (child)         ← 上一次 start 的异步结果此刻才回来
  12:42:52.645  [Tun] tun up, profile=...
  12:42:52.728  [Background] continuous task started  ← 上一次 start 的后半段还在跑
  ```

- 根因一：`TunController.start()` 与 `stop()` 没有串行化。快速「开→关」时，start 的
  `await CoreHost.startTun()` 晚于 stop 返回，把 `running` 重新置 true，而 VPN 扩展已经被停掉。
- 根因二：`TrayIcon.refresh()` 内部异步解码两张 PNG，多次调用会并发，先发起的可能后完成，
  把旧状态刷回去；另外历史日志出现过 `1010710003 The API is being called too frequently`
  （2026-12-07 13:38:21），被系统丢弃后不会自愈。
- 修复：
  - `AppBridge` 增加 `tunOpChain`，托盘/热键的 TUN 切换全部串行执行；
  - `TunController` 增加 `gen` 操作代号，start 完成时发现被更新的 stop 取代就回滚（`CoreHost.stopTun()` + 停扩展）；
    `running && connected()` 才算已开，脏 `running` 会触发重启；
  - `TrayIcon.refresh()` 改为「最新状态优先」的串行循环，`1010710003` 退避 300ms 重试两次；
  - `toggleTun` 结束后 0.8s / 2.5s 各补刷一次图标，抵消系统丢弃更新。
- 状态：✅ 代码（HAP `76,435,142 B`，2026-12-08 21:21）/ ❓ 真机
- 验证判据（真机）：快速连点 TUN 开关 5 次以上，最终图标与最后状态一致；
  日志中 `tun is up` 不应出现在 `vpn extension stopped` 之后（除非紧跟 rollback 日志）。

### BUG-303 `vpn-status.json` 双进程读改写竞争

- 位置：`core/RuntimeStatus.ets` 由主进程与 VPN 扩展都做「读→改→整对象写」；
  `ClashVpnExtensionAbility.onDestroy` 还会用新对象覆盖。
- 影响：低概率丢字段（connected/tunFd 闪烁）；目前未在真机观察到。
- 建议：拆分文件或只允许扩展写、主进程只读；至少把 `onDestroy` 改成读改写。
- 状态：📋 未修 ｜ Owner：bugfix

## 死按钮 / 静默 noop 专项

**核查结论：这 15 条在 ArkTS 侧全部有注册，不存在“command not implemented”缺口。**
14 条在 `AppBridge.installNoops()` 的 `nullCommands`（`AppBridge.ets:2613-2631`）里返回 `null`；
`get_pending_failures` 在 `emptyListCommands`（`AppBridge.ets:2695-2703`）里返回 `[]`。
下面是每条的真实可达性——**它们全部被平台条件/无入口/事件不发挡住，没有用户可见死按钮**。
真正的用户可见问题在 P1 的「假成功」条目里。

| 命令 | 对应 UI / 触发 | 鸿蒙可达? | 判定 | 建议 |
|---|---|---|---|---|
| `install_service` / `uninstall_service` / `reinstall_service` / `repair_service` | 服务模式安装/卸载/迁移对话框 | 否：`get_runtime_state` 返回 `mode='Service'`、`serviceUsable=false`，`isSidecarMode=false` | 无影响 | 保持 noop；服务模式入口已隐藏 |
| `continue_with_sidecar` | 服务迁移对话框 | 否：同上 | 无影响 | 保持 noop |
| `cancel_update_download` | 更新下载中取消 | 否：应用内更新 UI 已隐藏/跳 Release | 无影响 | 保持 noop |
| `upgrade_clash_core` | 内核设置「升级」 | 否：`clash-core-viewer.tsx` 用 `!IS_OHOS` 隐藏 | 无影响 | 保持 noop |
| `change_clash_core` | 内核设置切换内核 | 否：列表项 `disabled={IS_OHOS}` | 无影响 | 保持 noop |
| `invoke_uwp_tool` | 设置页 UWP 工具 | 否：`{isWIN && ...}` | 无影响 | 保持 noop |
| `open_devtools` | 开发者工具 | 否：无 UI 调用点；shim `HIDDEN_HINTS` 也匹配 `openDevTools` | 无影响 | 保持 noop |
| `take_service_*_notice` / `take_discarded_keys_notice` | 通知事件回调 | 否：ArkTS 侧没有发送 `service_core::*` / `enhance::discarded_keys` 事件的代码路径（前端只会在收到事件后才调这些命令） | 无影响 | 保持 noop |
| `get_pending_failures` | 启动快照读取 | 是（`store-reads.ts:50`） | 已注册为返回 `[]`，无影响 | 保持 |

> 审计方法教训：只搜 `register('xxx'` 会把 `installNoops` / `emptyListCommands` 数组误判成「未注册」。
> 见 [LESSONS.md](LESSONS.md) §4.4。

## 平台限制（🚫 查证过，不要再试）

| 功能 | 结论 | 处理 |
|---|---|---|
| 系统代理（全局） | 三方应用无设置系统级代理的 API，只有应用级 `connection.setAppHttpProxy` | 置灰 + 说明 |
| 开机自启设置 | `autoStartupManager` 只能查询自身，无三方设置接口 | 置灰，引导去系统「应用启动管理」 |
| 静默启动 | 无系统级能力 | 置灰/隐藏 |
| 应用内更新 | 无应用内升级通道 | 「检查更新」跳 GitHub Release；内核随包 |
| 服务模式 | 鸿蒙没有 Windows Service / sidecar 语义 | 隐藏 |
| 启动脚本 | 沙箱不能 exec 任意脚本 | 隐藏 |
| DevTools | WebView 调试端口未开放 | 隐藏 |
| 内核在线升级/切换 | 内核随包发布，无应用内替换通道 | 弹窗只留「重启」 |
| 窗口背后的桌面模糊 | 应用侧只能采样本窗口渲染管线 | 近实色 + 分隔线，不要降 alpha 装毛玻璃 |
| `startWindowIcon` 自适应 | 只能按系统深浅色取资源、按像素居中 | 自绘开屏，图标用透明图隐藏 |
| hdc 装机/截图/拉日志 | 本沙箱 UDS 禁止 bind、`-s` 被禁 | 交主人 |
| dlopen 任意 .so | 沙箱级 EPERM | 内核行为只能真机验 |
| hmdfs chmod/硬链接/flock/fallocate | 不支持 / 恒 EACCES | 不要依赖 |

## 刻意差异（不要「修」）

这些是与上游不同的产品决定，不是 bug：

1. 全局模式代理页显示 `GLOBAL` + **所有代理组**（GLOBAL 可折叠）。
2. 大组测速：≤24 用组接口，大组逐条 + 并发 6。
3. 切节点：立即返回 + 每组串行队列 + 前端乐观上屏。
4. TUN 固定 mips / MTU 1400 / `172.19.0.1/30`。
5. 无应用内更新；「检查更新」跳 Release；内核随包。
6. 能力门禁用 `shim.ts` 的 `HIDDEN_HINTS` / `UNSUPPORTED_HINTS`，不改上游组件结构。

## 待核实 / 后续补充

- 内部审计 23 项里，本文已按当前代码核实大部分；剩余条目（尤其 A/B/C 组中与真机行为相关的）
  由 Bug 修复对话在真机上逐项确认，确认后把状态从 `📋 未修` 改成 `✅ 已修（❓真机）` 或 `🚫 不适用`。
- 旧内部审计原文：`codes/ClashVerge_OHOS/docs/HANDOFF-TO-BUGFIX.md` §12（本机，未入库）。
- 新增问题先在这里建 `BUG-xxx`，确认要修再去 [TASKS.md](TASKS.md) 建任务。