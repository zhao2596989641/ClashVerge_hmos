# 交接：TUN 入口隐藏 / 外部控制器真配置 / 托盘图标 / 系统标题栏

> 日期：2026-12-01
> 范围：Bug 修复对话按主人 2026-12-01 的拍板做的四项适配；**均未真机验证**（❓）。
> 代码基线：本轮改动前为 `2ee7d77`（远端回档点，见 §7）。
> 评审对象：**主对话**（主人要求做完后由主对话复核，重点 §2）。

---

## 0. 一句话总览

| 项 | 主人决定 | 结果 |
|---|---|---|
| TUN 设置弹窗（虚拟网卡模式） | 9 项都改不动 → **隐藏入口**，不做适配 | 入口已隐藏；内核侧另加守卫，任何路径的 `tun` patch 都不再下发（修掉「保存会拆掉运行中 TUN」的 P0） |
| 外部控制器 | **开关隐藏**，地址/密钥/CORS 做真适配 | 开关不再渲染；端口/密钥/CORS 变成真配置（含可用性自检 + 失败回滚） |
| 托盘图标 | 自定义图 + TUN 状态换图都要；非 TUN 时保持现状 | 已实现：默认白/黑 ↔ 常规自定义图 ↔ TUN 自定义图；命名/目录对齐上游，预览不再 404 |
| 优先使用系统标题栏 | 支持，和上面一起做 | 开关变成真配置：开=系统标题栏不避让；关=现状（沉浸式 + 系统三键 + 150px 避让） |

产物：HAP `76,047,426 B`（2026-12-01 21:57），编译 ✅，真机 ❓。

---

## 1. TUN 设置入口隐藏 + 「保存拆 TUN」P0 守卫

**背景**：该弹窗 9 项在后端全部被覆盖（`RuntimeConfig.overrides()` 重建 tun 段 + Go `mergeTun()` 写死），
且保存时 `patch_clash_config` 会把不带 `enable` 的 `{tun:{...}}` PATCH 给 mihomo，
`tunSchema.Enable` 是非指针 bool → 缺省 false → `ReCreateTun()` 直接关掉正在运行的 TUN。

**改动**：

| 文件 | 改动 |
|---|---|
| `webapp/src/components/shared/proxy-control-switches.tsx` | `SwitchRow` 只在有 `onInfoClick` 时渲染设置齿轮；TUN 行在 `IS_OHOS` 下不传 `onInfoClick`；`TunViewer` 在 `IS_OHOS` 下不挂载 |
| `entry/src/main/ets/bridge/AppBridge.ets` | `patch_clash_config` 收到 `tun` 键一律剔除（记 warn），不再下发内核 |

**影响面**：首页与设置页共用的 TUN 卡片都一样隐藏（两处都走 `ProxyControlSwitches`）。
系统代理的 `SysproxyViewer` 与设置齿轮不受影响（系统代理行本来就被 shim 隐藏）。

**遗留**：`tun-viewer.tsx` 源码仍在（未删），后续跟进上游时不用维护它的适配。
`RuntimeConfig.overrides()` 的 tun 段仍写死 mips/1400（这是事实上的生效值，保留是对的）。

---

## 2. 外部控制器真配置（**主对话重点评审项**）

### 2.1 结论先讲

- 「启用外部控制器」**开关已隐藏**（不是置灰）。原因：ArkTS 的 `@ohos.net.socket` 没有 Unix domain socket，
  应用自身只能用 TCP loopback 控制内核；mihomo 只有一个 `external-controller`，
  因此无法做到「应用能用、第三方不能用」，而这个开关关掉应用就失联。鸿蒙上也确实没有对应 API
  （控制器是 mihomo 自己的 TCP 端口，与系统 API 无关；限制在 ArkTS 的 socket 能力）。
- 地址 / 密钥 / CORS **已做成真配置**：改完立即生效（重载内核），失败自动回滚。

### 2.2 数据与真源

`verge.json` 新增两个键（`VergeConfig` 默认值）：

```jsonc
{
  "external_controller_port": 9090,      // 1–65535，只允许回环地址
  "external_controller_secret": ""       // 空 = 继续用 verge/core-secret.txt 自动生成的那份
}
```

- 运行时唯一真源：新模块 `entry/src/main/ets/core/ControllerInfo.ets`（host/port/secret + `baseUrl()` + `headers()`）。
- 首次启动：`external_controller_secret` 为空时读/生成 `verge/core-secret.txt`，并 apply 到 `ControllerInfo`。
- 保存后：`verge.json` 两个键 + `core-secret.txt`（保持同步，备份/外部工具仍可读）+ `ControllerInfo` 同步更新。
- 托盘扩展进程（独立进程）直接读 `verge.json` 的端口/密钥（`TrayPanel` / `TrayWs`）。

### 2.3 保存流程（`patch_clash_config` 拦截）

前端「外部控制器」弹窗 → `patchInfo({ 'external-controller': 'host:port', secret })`
→ `patch_clash_config` 识别这两个键并**提前拦截**（不再转发给 mihomo；mihomo 的
`PATCH /configs` schema 里没有这两个字段）：

1. 校验地址：只允许 `127.0.0.1` / `localhost` / `::1`，端口 1–65535；非法直接抛错（前端弹保存失败）。
2. 端口有变化时用 `PortProbe` 真绑一次试探，占用则抛错。
3. 落盘 `verge.json` + `core-secret.txt`；`ControllerInfo.apply`；同步 `MihomoBridge` 与
   `MihomoWsHost`（WS 会话会在重连时用新值）。
4. `forceReloadRuntime()` 让内核在新的端口/密钥上重建控制器
   （mihomo `route.ReCreateServer` 会先关旧监听再在新地址监听）。
5. **自检**：最多 20 s 轮询 `http://127.0.0.1:<新端口>/version`，200 才算成功。
6. **失败回滚**：把端口/密钥写回旧值并再重载一次，最后抛错给前端。
7. 成功后 `notifyClashConfigChanged()`，托盘面板立刻换端口。

### 2.4 CORS

- 前端 CORS 弹窗保存 `external-controller-cors`（走普通 `clash-config.json` 合并），随后 `restartCore()`。
- `RuntimeConfig.overrides()` 的 `corsOf(saved)`：用户设过就用用户的 `allow-origins` /
  `allow-private-network`；**但会自动追加页面自己的 origin**（`http://127.0.0.1:<LocalServer 端口>`）
  当白名单不是 `*` 时。原因：页面是跨源访问 9090 的，用户一改白名单就可能把应用自己拦掉。
- 这条是安全兜底，评审时请确认是否符合预期。

### 2.5 安全面收敛

- `get_verge_config` 返回值里**剔除** `external_controller_secret`，避免所有设置页都能读到明文密钥。
- 密钥仍然通过 `get_clash_info` 下发给「外部控制器」弹窗（上游也是这么给的，弹窗要显示/复制）。
- 地址强制回环，不允许 `0.0.0.0`（本轮不做对外监听；如要开放需单独评审）。

### 2.6 涉及文件

```
entry/src/main/ets/core/ControllerInfo.ets           新增（真源）
entry/src/main/ets/profiles/RuntimeConfig.ets        overrides 用 ControllerInfo + corsOf()
entry/src/main/ets/bridge/AppBridge.ets              install 初始化、patch_clash_config 拦截、自检回滚、get_verge_config 脱敏、URL 全部走 ControllerInfo
entry/src/main/ets/bridge/MihomoBridge.ets           syncWsController()
entry/src/main/ets/core/MihomoWsHost.ets             无改动（由 setter 驱动）
entry/src/main/ets/pages/TrayPanel.ets               读 verge.json 端口/密钥
entry/src/main/ets/core/TrayWs.ets                   端口改为回调
webapp/src/components/setting/mods/controller-viewer.tsx  隐藏启用开关；鸿蒙不写 enable_external_controller
```

### 2.7 已知限制 / 评审点

1. 改端口/密钥会触发一次**整核重载**（连接会断 1–3 s，与切订阅同量级）。
2. 改密钥后，前端已有的 WS 订阅会在 3 s 重连周期内用新密钥恢复；REST 走 ArkTS 侧，已同步。
3. 回滚阈值 20 s：如果订阅特别大、`hub.Parse` 超过 20 s，可能误判失败并回滚。
   误判时会再重载一次（旧配置），最终前端报错但应用可用。
4. `enable_external_controller` 键仍在 `verge.json` 默认值里（true），但**没有任何代码再读它**；
   留着是为了兼容旧数据/上游字段。如果主对话认为应该删掉，可以下一轮清理。
5. mihomo `ReCreateServer` 是先 `Close()` 旧 server 再 `Listen()` 新地址：如果新端口被抢占，
   应用会短暂失去控制器，靠第 5/6 步自检 + 回滚兜底。

---

## 3. 托盘图标（自定义图 + TUN 状态图）

### 3.1 规则

```
TUN 开启：tun_tray_icon 的自定义图（找不到则退回常规）
TUN 关闭：common_tray_icon 的自定义图（找不到则用包内默认 tray_white/tray_black）
```

- 自定义图**同一张**同时作为 `white` / `black` 两套传给 `statusBarManager`（系统按壁纸深浅二选一）。
- 包内默认图保持原状（白/黑填充），即「非 TUN 状态下保持原状」。
- Windows 那种「单色/彩色」内置变色**没有**移植（`tray_icon` 是 macOS-only，鸿蒙看不到）。

### 3.2 文件与命名（修掉 BUG-105）

- 目录统一下移到 `filesDir/icons`（= 上游 `app_home/icons`；之前错误地放在 `filesDir/verge/icons`）。
- 命名统一为 `<name>-<current_t>.<ext>`（连字符；之前是 `<name>_<current_t>` 下划线）。
- 前端预览路径 `join(getAppDir(), 'icons', `${name}-${updateTime}.png`)` 现在能命中。
- 托盘解析兼容旧的 `verge/icons/<name>_*`（老用户不丢图），并取最新一份。
- 备份：`BackupService` 现在会把 `filesDir/icons/*` 打包/恢复，排除 `icons/cache`（订阅图标缓存）。

### 3.3 涉及文件

```
entry/src/main/ets/core/TrayIcon.ets         refresh(tunOn)、resolveIcons、findCustomIcon、loadFileIcon
entry/src/main/ets/core/IconService.ets      filesDir/icons + 连字符命名 + 旧图清理
entry/src/main/ets/core/BackupService.ets    icons 打包/恢复（排除 cache）
entry/src/main/ets/bridge/AppBridge.ets      bootCore / toggleTun / reconcileRuntime / patch_verge_config 后刷新
webapp（无改动，沿用 layout-viewer 的浏览按钮）
```

### 3.4 限制

- `sysproxy_tray_icon` 那行仍被 shim 的 `HIDDEN_HINTS /systemProxy/` 隐藏（鸿蒙没有系统代理），
  该配置键当前无人读取；如果要改成「代理模式状态图」需另开任务。
- ICO 支持取决于系统 `createPixelMap` 对 ICO 的解码能力，真机需验证；PNG 一定可以。
- 自定义图建议 24×24 vp 左右，系统按固定盒子渲染，过大图会被缩放。

---

## 4. 优先使用系统标题栏

### 4.1 规则（主人定义）

- **关闭（默认，现状）**：隐藏原生标题栏、保留系统三键、页面 header 右侧留 150 px 避让。
- **打开**：显示系统标题栏、不再避让。

### 4.2 实现

| 文件 | 改动 |
|---|---|
| `entry/src/main/ets/common/WindowChrome.ets` | 新增：持有主 Window；`attach(main, filesDir)` 读 `verge.json` 的 `prefer_system_titlebar` 并应用；`setPreferSystem()` 运行时切换；`pushToPage()` 把模式推给前端 |
| `entry/src/main/ets/entryability/EntryAbility.ets` | `applyImmersiveTitleBar` → `applyTitleBarMode`，改用 `WindowChrome.attach`（仍在 loadContent 回调里调用） |
| `entry/src/main/ets/bridge/AppBridge.ets` | `patch_verge_config` 收到 `prefer_system_titlebar` 立即应用并推送；页面就绪时 `onPageReady()` 推送一次 |
| `entry/src/main/ets/pages/Index.ets` | `onPageEnd` 兜底里调用 `AppBridge.onPageReady()` |
| `webapp/src/ohos/shim.ts` | 移除 `UNSUPPORTED_HINTS` 的 `preferSystemTitlebar`；避让 CSS 改成 `body[data-ohos-immersive="1"]` 条件生效；新增 `window.__cgTitlebarMode()` |
| `webapp/src/components/setting/mods/layout-viewer.tsx` | 该行改成读写 `verge.prefer_system_titlebar`（不再用 Tauri decorations） |
| `webapp/src/types/global.d.ts` | `IVergeConfig` 增加 `prefer_system_titlebar` / `external_controller_port` / `external_controller_secret` |

### 4.3 风险（真机重点看）

1. 运行时切换 `setWindowDecorVisible(true)` 可能导致 WebView 重排/闪一下；只在设置页点开关时发生。
2. 显示系统标题栏时**没有**重置 `setWindowDecorHeight(67)`；系统可能沿用 67 vp 的自定义高度。
   如果观感不对，下一轮改成显示态也显式设一个值（或调用前先设 0 无效，需要实测）。
3. `_layout.tsx` 里 `decorated === false` 才会渲染上游自绘标题栏；我们让 `is_decorated` 恒 true，
   所以**两种模式都不渲染**上游自绘标题栏（避免与系统三键重复）。这是刻意行为。

---

## 5. 真机验证清单（主人装机后按此看）

| # | 操作 | 期望 |
|---|---|---|
| 1 | 首页/设置页看 TUN 卡片 | 不再有设置齿轮（点不开那个假弹窗） |
| 2 | TUN 开启状态下，切到设置乱点（不再有 TUN 弹窗） | 网络不断；`app.log` 无 `ignore tun patch` 以外的异常 |
| 3 | 设置 → Clash → 外部控制器 | 只有地址/密钥两行，没有启用开关 |
| 4 | 改控制器端口（如 9091）保存 | 提示保存成功；`app.log` 出现 `external controller updated` + 新端口；首页 IP/流量仍正常；托盘面板仍正常 |
| 5 | 改密钥保存 | 同上；订阅/代理页仍能刷新（REST/WS 未 401） |
| 6 | 故意填一个被占用端口（如 TUN 的 7890）保存 | 弹「端口已被占用」，原配置不变 |
| 7 | 填 `0.0.0.0:9090` 保存 | 弹「只允许回环地址」 |
| 8 | 设置 → 布局 → 常规托盘图标「浏览」选图 | 按钮出现缩略图（不是裂图）；托盘图标立即变化 |
| 9 | 开 TUN | 若设了 TUN 图标则切换；没设则保持常规图 |
| 10 | 关 TUN | 回到常规图（未设置则保持默认白/黑图） |
| 11 | 设置 → 布局 → 优先使用系统标题栏：打开 | 出现系统标题栏，页面右上角图标不再被三键压住 |
| 12 | 再关闭 | 回到现状（沉浸式 + 三键 + 避让） |
| 13 | 重启应用 | 标题栏/图标选择保持（落盘生效） |

日志关键字：`[Controller]`、`external controller updated`、`controller not ready`、`[Tray] icon refreshed`、`[WindowChrome] titlebar mode`。

---

## 6. 兼容与回滚

- 旧数据兼容：`core-secret.txt`、旧图标目录（`verge/icons`）都能读；新配置键缺失时走默认值。
- 配置损坏保护沿用上一轮：`profiles.json` / `verge.json` 损坏且无 `.bak` 时拒绝写盘。
- 回滚：远端 `2ee7d77` 是本轮改动前的最后提交（已推送）；`git checkout 2ee7d77 -- <file>` 可单文件回退。

---

## 7. 给主对话的评审重点（请逐条确认）

1. `patch_clash_config` 拦截 `external-controller`/`secret` 的**位置与优先级**是否合理（是否会误伤别的设置）。
2. 改端口/密钥触发**整核重载**是否可接受；20 s 自检 + 回滚的阈值是否合适。
3. `corsOf()` 自动追加页面 origin 的兜底是否符合安全预期。
4. `get_verge_config` 脱敏 `external_controller_secret` 是否会破坏某个前端功能。
5. `TrayPanel`（独立进程）读 `verge.json` 端口/密钥的时序：主进程保存后靠 `TRAY_STATE` 事件刷新，
   是否有遗漏路径（例如面板从未收到事件）。
6. 托盘图标：`updateStatusBarIcon` 传同一个 PixelMap 给 white/black 是否会被系统持有/释放出问题；ICO 解码是否可用。
7. 标题栏：`setWindowDecorVisible(true)` 与 `setWindowDecorHeight(67)` 的组合观感；是否需要在显示态重置高度。
8. 上游跟进（UP-001）时，前端新增的 3 个补丁文件（`controller-viewer.tsx` / `layout-viewer.tsx` /
   `proxy-control-switches.tsx`）需要并入「24 文件清单」，注意冲突。
9. `enable_external_controller` 键已无读取方，是删是留？
10. `tun-viewer.tsx` 保留但不再挂载，上游升级时是否需要继续维护它的 import。

---

## 8. 本轮未做（明确不在范围内）

- TUN 弹窗的 MTU / DNS 可配置化（主人决定不花大功夫）。
- 托盘「系统代理状态图标」（鸿蒙无系统代理）。
- 外部控制器对外监听（非回环）与 TLS。
- 上游 rebase（保持 ⛔ 暂停）。
---

## 9. 真机反馈后的补丁（2026-12-01 22:26）

主人装机验出 3 个问题，已修（同一 HAP）：

1. **托盘开启 TUN 后图标不变**：原实现只在用户设置「TUN 托盘图标」时才换图。
   现按上游语义补内置状态图：`rawfile/icons/tray_tun_white.png` / `tray_tun_black.png`
   （取自上游 `tray-icon-tun.ico`，GPL-3.0，NOTICE 已注明），TUN 开且未设自定义图时使用；
   TUN 关仍用原默认白/黑图。
2. **系统标题栏太宽**：沉浸式把 `DecorHeight` 设成 67vp，切回系统标题栏时没还原。
   现在 `WindowChrome.attach` 首次读 `getWindowDecorHeight()` 记默认值，打开系统标题栏时还原。
3. **控制器填 7890 要等 20s 才失败**：bind 探测会误判空闲。现在保存前三级快速判定：
   Clash 自有端口名单（mixed/socks/http/redir/tproxy/LocalServer）→ TCP connect 判活 → bind 兜底；
   冲突立即报错，不再重载内核。

真机复测请覆盖 §5 的第 7、9/10、11/12 条。
