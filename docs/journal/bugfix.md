# Bug 修复对话日志

> 本文件由 Bug 修复对话维护。接手前先读 [../STATUS.md](../STATUS.md) → [../WORKFLOW.md](../WORKFLOW.md)
> → [../TASKS.md](../TASKS.md) → [../KNOWN-ISSUES.md](../KNOWN-ISSUES.md)。

## 2026-12-01 17:35 · 待接手（交接条目）

- 目标：在当前基线（`5fabf0c`）上全面找 bug、验证、修复；**不要 rebase 上游**。
- 优先顺序：
  1. 逐项核实 `KNOWN-ISSUES.md` 的 23 项审计遗留（A1–A7 / B1–B8 / C1–C8），把「待核实」变成「已修 / 未修 / 不适用」；
  2. 核实「前端有调用、ArkTS 侧是 noop」的用户可见死按钮（尤其是服务模式、更新器、托盘图标设置、
     TUN 弹窗 5 字段、外部控制器、provider 面板）；
  3. 对 2026-11-26 最后 3 个提交做真机验证（`5fabf0c`），缺证据的标 ❓；
  4. 修「实现得了但没实现 / 假成功」的问题；平台无能力的入口置灰或隐藏；
  5. 出一版汇总 HAP 交主人验证。
- 验证：每项必须给「编译 ✅ / 单测 ✅ / 真机 ❓」三态；真机判据见 [../ENV.md](../ENV.md) §4。
- 未做 / 阻塞：真机装机只能主人做；`hdc` 在本沙箱不可用。
- 交接：修完在 `TASKS.md` 更新状态，并在这里追加本轮日志；遇到顽疾找上游跟进对话协助。

---

以下为 2026-11-26 的历史记录（补记，来自当时的 commit message，未真机验证）。

## 2026-11-26 19:45 · 按主人决定实现上游功能（补记）

- 目标：按「新功能先看上游有没有；要屏蔽/置灰必须先汇报」的规矩，补一批上游已有功能。
- 结论/改动（提交 `5fabf0c`）：
  - 扩展脚本：撤回隐藏，改为「入口保留、点击提示暂不支持」；
  - Geo 更新：新增 `core/GeoUpdater`，经 mixed-port 下载 geosite/country.mmdb，校验大小后替换并重载；
  - 日志设置：`Logger` 支持等级 / 单文件大小 / 保留数 / 自动清理，改设置即时生效；
  - 自动备份：新增 `core/BackupScheduler`（60 s tick，定时 + 变更后 15 min 防抖）；
  - 备份瘦身：排除 `core/`（12 MB geo）、`runtime/`、`logs/`、`backups/`；
  - 恢复校验：解到暂存 → 校验 `verge/profiles.json` → 覆盖，不兼容明确报错；
  - 端口探测：新增 `core/PortProbe`，`probe_listener` 真实 bind，`save_proxy_ports` 冲突返回 conflict；
  - 订阅事件：`verge://timer-updated` / `profile-update-started` / `profile-update-completed`；
  - `view_profile` 补 `openLocalPath`；provider 更新/健康检查非 2xx 抛错；`get_runtime_logs` 增加 `core.log`。
- 验证：ArkTS 编译通过；HAP `75,997,861 B`（2026-11-26 19:44）；**真机未验证 ❓**。
- 未做：TUN 弹窗 5 字段、外部控制器、托盘自定义图标、`save_profile_file` 校验回滚、provider 面板、
  `getBaseConfig` 命名、代理视图 `fixed`。

## 2026-11-26 18:48 · 全面审计后修数据安全 / 契约 / 状态回放（补记）

- 结论/改动（提交 `bc6fddb`）：
  - `FsUtil.writeTextSafely`：写前备份 `.bak`，解析失败回退，读坏后不再自动写盘；
  - `test_delay` 返回 number；`patch_profile` 支持 url/type；`import_profile` 下载失败抛错；
  - 注册 `plugin:clipboard-manager|*`；注册 `plugin:updater|check` / `download_and_install`；
  - `bootCore` / `restart_core` / 开 TUN 后 `replaySelections`；
  - `RuntimeConfig` 只在用户没设过时给默认值；`patch_profiles_config` 重算 DNS 覆写开关；
  - 恢复备份失败不再吞成成功，成功后 `reloadEverything()`；`get_clash_mode` 内核未起时回落磁盘；
  - `get_app_uptime` 不再被页面重建清零；订阅 option 的 user_agent / timeout / with_proxy 生效；
  - `get_version` 兜底真实版本；`install_update` 返回字符串；`patch_base_config` 兼容 `data` 参数。
- 验证：ArkTS 编译通过；HAP `75,942,173 B`（18:47）；**真机未验证 ❓**。

## 2026-11-26 18:12 · 恢复每个订阅的增强项（补记）

- 结论/改动（提交 `64b98e7`）：
  - `ProfileStore`：`option` 落盘；为 local/remote 订阅自动建 merge/rules/proxies/groups 伴生项（老数据迁移）；
    删订阅联动删伴生项；新增 `enhanceJson()` 汇总成 `verge/enhance.json`；
  - `AppBridge`：`get_profiles` 返回真实 `option`；create/import/patch 改为合并写；
  - Go 新增 `bridge/enhance`（seq 的 prepend/append/delete + merge 深合并，对齐上游 `enhance/seq.rs`、`merge.rs`）；
    在 `prepareBase` 中按上游顺序套用；
  - 前端：OHOS 不显示「扩展脚本」菜单项与全局 Script 卡片。
- 验证：`go test ./bridge/enhance` 7 用例通过；core/web/HAP 三处编译通过；HAP 内含 `enhance.json`；
  **真机未验证 ❓**。
## 2026-12-01 18:10 · 接手本轮 Bug 修复（授权与计划）

- 目标：在当前基线 `7f8329b` 上按「先核实、后修」处理 P0/P1；不 rebase 上游。
- 授权：主人 2026-12-01 明确要求「不要只依赖交接对话，要实际考察之后，确定有 bug 再修复」；
  发现问题可随时提问；置灰/隐藏类改动仍需主人拍板。
- 本轮核实到的新问题（已写入 TASKS）：
  - `BUG-011` P0：`patch_profiles_config` 参数形状不匹配，切换订阅静默 `skipped`；
  - `BUG-012` P0：`applyRuntime` 被 `CoreHost.applyConfig` 的路径去重挡住，内容变更不重载内核；
  - `BUG-013` P1：坏 `profiles.json` / `verge.json` 可能被内存空库覆盖；
  - `BUG-014` P1：`unfixed_proxy` 静默失败且回放会重新固定。
- 改动：本轮先只更新任务板与日志，代码改动随后逐条提交。
- 验证：尚未开始编译。
- 未做 / 阻塞：`BUG-003` 真机验证仍需主人装机；`BUG-004` 及 TUN/控制器/托盘置灰项等主人拍板。
- 交接：修完每条更新 `KNOWN-ISSUES.md` 状态与本节后续条目。

## 2026-12-01 18:15 · 本轮修复：切换订阅 / 内核重载 / 假成功 / 坏配置保护

- 目标：修掉本轮核实过的 P0/P1，并出可装机 HAP。
- 核实（先读代码再动手，均有证据）：
  - `BUG-011`：`cmds.ts` 二次包装 + `bindings.ts` 包装 = `{profiles:{current}}`，后端只读 `args['current']`；
  - `BUG-012`：`applyRuntime` → `applyConfig` 按路径去重，而运行时配置路径恒定；
  - `BUG-013`：`ProfileStore.save()` / `VergeConfig.save()` 在损坏无 `.bak` 时仍会写盘；
  - `BUG-108/109/110`：`update_profile` 吞错、`patch_base_config` / `unfixed_proxy` 用 `call` 不校验状态码。
- 改动（提交 `b96fe65`）：
  - `AppBridge.ets`：`patch_profiles_config` 兼容两种参数形状 + uid 校验 + 损坏写保护；
    `applyRuntime` 改 `forceApplyConfig`；`update_profile` 失败抛错、当前订阅更新后重载、临时 option 生效；
    `patch_verge_config` 在写保护期间报错；
  - `ProfileStore.ets`：`download(item, override)`；`save()` 写保护；`resetCache()` 解除；新增 `isWriteBlocked()`；
  - `VergeConfig.ets`：新增 `parseFailed` / `isWriteBlocked()`，损坏时拒绝写盘，`reload()` 解除；
  - `MihomoBridge.ets`：`mustCall` 支持 body；`patch_base_config` / `unfixed_proxy` 改 `mustCall`；
    取消固定后清 `selected-nodes.json` 对应组；
  - `BackupService.ets`：保留 `verge/icons/*` 用户图标，排除 `verge/icons/cache`；
  - `cmds.ts`：`patchProfilesConfig` 不再二次包装。
- 验证：`sh scripts/build-web.sh` ✅（275 文件）；HAP 编译 ✅ `76,005,850 B`（2026-12-01 18:10）；
  `modules.abc` 已含新错误文案；**真机 ❓**。
- 真机判据：切订阅成功应看到 `[CoreHost] reload sent seq=` 与 `config loaded by child`；
  手动更新失败应弹错误而非静默；取消固定后重载不应再被固定回去。
- 未做 / 阻塞：`BUG-101/102/103/104/105/106/107` 与 P2 项未动；其中 TUN 5 字段、外部控制器、
  托盘图标、自动检查更新涉及置灰/产品决定，**等主人拍板**。
- 交接：下一轮先处理 `BUG-101`（YAML 校验）与 `BUG-106`（provider 面板），再收 P2。

## 2026-12-01 21:20 · 答复主人 4 个问题 + 复核 TUN/控制器/托盘图标

- 目标：不加代码，先把主人问的弹窗归属、平台能力、托盘图标语义核实清楚；本轮代码改动为零。
- 结论（证据都在源码里，见下）：
  1. **TUN 弹窗 = 设置 → 虚拟网卡模式**，9 个可编辑项**全部无效**；
     额外发现 **P0**：保存时 `patch_clash_config` 把 `{tun:{...}}`（无 `enable` 字段）PATCH 给
     mihomo，`tunSchema.Enable` 非指针 bool 缺省 false → `ReCreateTun` → `closeTunListener()`，
     **正在运行的 TUN 被拆掉**，UI 仍显示已连接（`KNOWN-ISSUES` BUG-115）。
  2. **外部控制器 = 第二张图**（设置 → Clash → 外部控制器），启用/地址/密钥 + CORS 全无效。
     不是“鸿蒙没 API”：地址/密钥/CORS 都能做真配置；唯一真实限制是 ArkTS 无 unix socket，
     所以无法像 Windows 版那样“应用走 IPC、TCP 只给第三方”，启用开关本身无解（BUG-103）。
  3. **托盘图标**：设置里是 3 个“自定义图片”入口（通用/系统代理/TUN），不是 Windows 变色图标；
     `tray_icon`(单色/彩色)/`enable_tray_speed` 是 macOS-only、`enable_tray_icon` 被注释。
     平台 `statusBarManager.updateStatusBarIcon({white,black})` 可用 → 自定义图与状态换图都能做（BUG-104）。
  4. `auto_check_update` 与设置页「检查更新」：主人拍板保持现状，关闭该项（BUG-107 → 🚫）。
- 改动：仅文档（KNOWN-ISSUES / TASKS），代码零改动。
- 验证：以上均为源码静态核实；破坏性副作用需真机复现确认（判据：TUN 开启时保存弹窗后，
  `core.log` 出现 `Start TUN listening error` 或直接无流量，status.json 仍 `tun=true`）。
- 未做 / 阻塞：BUG-015/016/017 等主人拍板方案；BUG-003 真机验证待主人装机。
- 交接：下一轮按主人指示修 BUG-015（优先修“保存拆 TUN”），再做 016/017。

## 2026-12-01 21:35 · 推送验证（主人授权）

- 目标：把本地 `6e37e11` / `b96fe65` / `6e0d553` / `1bb80d6` 推到两个远端。
- 结论：GitHub 与 GitCode 的 `refs/heads/main` 活查均为 `1bb80d6`；本地 `origin/main` 已同步。
- 命令：GitHub 走 `ssh.github.com:443` + HTTP CONNECT 桥（`/tmp/http-connect.mjs`），
  GitCode 直连；注意验证 GitCode 时先 `unset GIT_SSH_COMMAND`，否则会误用桥而报
  `Connection closed by UNKNOWN port 65535`。
- 验证：`git ls-remote` 两个远端 = 本地 HEAD；工作区干净。
- 未做：无。
- 交接：下一轮直接在 `1bb80d6` 上改。

## 2026-12-01 21:50 · 答复主人第二组问题（TUN 适配范围 / 控制器 / 托盘 / 标题栏）

- 目标：按主人要求先汇报可行性，不动代码。
- 结论：
  1. TUN 9 项：**只有 MTU 值得且能做**；DNS 模式/DNS 劫持可做但风险高；堆栈只建议留 Mips
     （gVisor/Mixed 需重编 `with_gvisor`）；device / auto-route / strict-route / auto-detect-interface /
     route-exclude-address 是 fd-TUN + 系统 VPN 架构决定，做不了或不该开（详见 KNOWN-ISSUES BUG-102 表）。
  2. 外部控制器：启用开关无法保留（应用自身控制通道就是该 TCP 端口；ArkTS 无 unix socket）；
     地址/密钥/CORS 可做成真配置，改动范围 7 个读取点（含独立进程 TrayPanel/TrayWs），详见 BUG-103。
  3. 托盘图标：主人只看到「常规 / TUN」两项是对的——「系统代理托盘图标」被 shim 的
     `HIDDEN_HINTS /systemProxy/` 隐藏；三项都是“自定义图片”，不是 Windows 变色；
     `statusBarManager.updateStatusBarIcon` 支持自定义图与状态换图。
  4. 「优先使用系统标题栏」：确认可支持（`setWindowDecorVisible` / `setWindowDecorHeight` 等公开 API）；
     新登记 `BUG-116` / `BUG-019`，改动 5 处，风险是运行时切换可能重排/闪烁（❓真机）。
- 改动：仅文档（KNOWN-ISSUES / TASKS / journal）。
- 验证：以上均为源码与 SDK d.ts 静态核实，无真机验证。
- 未做 / 阻塞：等主人对 TUN 弹窗形态、控制器、托盘图标、标题栏排期拍板。
- 交接：下一轮优先修 `BUG-115`（保存拆 TUN 的 P0），然后按拍板结果做 015/016/017/019。

## 2026-12-01 21:57 · 四项适配：TUN 入口隐藏 / 外部控制器真配置 / 托盘图标 / 系统标题栏

- 目标：按主人 2026-12-01 拍板做四项适配（TUN 不做适配只隐藏；控制器开关隐藏其余做真配置；
  托盘图标自定义 + TUN 状态图；标题栏一起做）。
- 改动（详见 `docs/HANDOFF-2026-12-01-ADAPTATIONS.md`）：
  - TUN：`proxy-control-switches.tsx` 在 `IS_OHOS` 下不渲染设置齿轮、不挂载 `TunViewer`；
    `patch_clash_config` 剔除 `tun` 段（修 BUG-115「保存拆 TUN」P0）。
  - 控制器：新增 `core/ControllerInfo.ets`；`verge.json` 加 `external_controller_port/secret`；
    REST/WS/托盘进程全部改读真源；保存时校验回环地址 + 端口探测 + 重载 + `/version` 自检(20s) +
    失败回滚；CORS 用用户配置并自动追加页面 origin；`get_verge_config` 脱敏密钥；
    `controller-viewer.tsx` 隐藏启用开关。
  - 托盘图标：`TrayIcon.refresh(tunOn)` + 自定义图解析；`IconService` 改 `filesDir/icons` +
    连字符命名；`BackupService` 备份/恢复 icons（排除 cache）；启动/TUN/校准/改设置后刷新。
  - 标题栏：新增 `common/WindowChrome.ets`；`verge.prefer_system_titlebar`（默认 false）；
    `EntryAbility` 启动应用、`patch_verge_config` 即时切换；shim 去掉置灰 + 条件避让；
    `layout-viewer.tsx` 改读该键。
- 验证：`build-web.sh` ✅（275 文件）；HAP 编译 ✅ `76,047,426 B`（2026-12-01 21:57，md5 3ed4bdd6…）；
  HAP 内确认含 `__cgTitlebarMode` / `external controller updated` / `icon refreshed` / `titlebar mode`；
  前端 `tsc -p . --noEmit` 对本轮改动的文件无新增错误（tsrs 无本平台二进制）；**真机 ❓**。
- 未做 / 阻塞：真机验证（主人）；外部控制器方案待主对话复核（REV-001）。
- 交接：先读 `docs/HANDOFF-2026-12-01-ADAPTATIONS.md`，重点 §2 与 §7。

## 2026-12-01 22:10 · 推送与回档点

- 推送：GitHub（ssh.github.com:443 桥）与 GitCode 均到 `4c5d7a1`，活查一致。
- 回档：annotated tag `backup-2026-12-01-pre-adapt` → `2ee7d77`（四项适配之前的最后提交），两端都推了。
- 产物：HAP `76,047,426 B`（2026-12-01 21:57），md5 `3ed4bdd60c5cb0d64960eb1d8f9cf475`；真机 ❓。
- 交接：真机验证后把结果告诉 Bug 修复对话；主对话按 `REV-001` 复核 `HANDOFF-2026-12-01-ADAPTATIONS.md` §2/§7。

## 2026-12-01 22:15 · 新增「一键导出日志」（应用内 zip + 主机脚本）

- 背景：应用日志在沙箱里，普通文件管理器/hdc shell 读不到；主人在问有没有导出脚本。
- 改动：
  - 新增 `core/LogExporter.ets`：把 app/core 日志（尾部截取）、runtime 控制文件、脱敏后的
    verge.json、诊断摘要打成 zip，经系统保存选择器落到用户可见位置（Download 等）。
    自动脱敏订阅/节点 URI、非本机链接、token/secret/password/auth/key、Bearer。
  - `AppBridge` 注册 `export_logs`；前端设置 → Verge 高级设置新增「导出日志」行
    （`setting-verge-advanced.tsx` / `cmds.ts` / `bindings.ts` / en·zh `settings.json` /
    生成版 `i18n-keys.ts`、`i18n-resources.ts`）。
  - 新增 `scripts/export-logs.sh`：收集 ~/Downloads 里应用内导出的 zip + hdc 抓
    ClashVerge/ClashFdRelay hilog + 设备/包信息 + 尝试拉沙箱，输出
    `clash-verge-support-<时间>.zip`；支持 --out/--from/--no-hdc。
  - 文档：`docs/ENV.md` §4.1；PORTING 补丁清单 27 → 31 个文件。
- 验证：`sh -n` 通过；`--no-hdc --from` 实测能收集/打包（zip 路径验证）；
  `tsc --noEmit` 对本轮前端文件无新增错误；HAP 编译 ✅ `76,076,525 B`（22:15，md5 447d6f5a…）；
  HAP 内确认含 `export_logs` / `LogExport` / 导出日志文案；**脚本 hdc 分支与真机导出流程 ❓**。
- 交接：真机点一次「导出日志」，把 zip 发出来即可；hdc 分支若不可用会写进包内 README。

## 2026-12-01 22:30 · 真机反馈三项修复

- 背景：主人装机反馈 3 个问题（托盘 TUN 不变色 / 系统标题栏太宽 / 控制器填 7890 要等 20s 才失败）。
- 改动：
  1. 托盘 TUN 状态图标：新增内置 `rawfile/icons/tray_tun_white.png` / `tray_tun_black.png`
     （取上游 `tray-icon-tun.ico` 的 48×48 PNG，白色版 + 重着色黑色版）；`TrayIcon.resolveIcons`
     在 TUN 开且未设自定义图时使用它，TUN 关保持原默认白/黑图。NOTICE 补素材归属（GPL-3.0）。
  2. 标题栏高度：`WindowChrome.attach` 首次读取 `getWindowDecorHeight()` 记为系统默认值；
     切回「系统标题栏」时 `setWindowDecorHeight(默认值)`，不再残留沉浸式的 67vp。
  3. 控制器端口冲突：`PortProbe.isListening()`（TCP connect 判活）+ `AppBridge.clashOwnedPorts()`
     （mixed/socks/http/redir/tproxy/LocalServer 名单）。保存时三级快速判定，冲突立即报错，
     不再等 20s 自检失败。
- 验证：HAP 编译 ✅ `76,092,894 B`（2026-12-01 22:26，md5 040bcee5…）；包内确认含两张 TUN 图标与
  `defaultDecorHeight` / `clashOwnedPorts` / `isListening`；**真机 ❓**（本次修复本身就是真机反馈驱动，
  需主人再验一次）。
- 交接：若托盘图标仍不变，检查 hilog `[Tray] icon refreshed tun=true` 与 `updateStatusBarIcon` 是否报错；
  若标题栏仍偏宽，记录 `getWindowDecorHeight()` 读到的默认值。

## 2026-12-01 23:11 · 日志审查 + 托盘默认图标改绿 + 冷启动窗口下移

- 主人导出的日志包（`clash-verge-logs-20261201-223245.zip`）审查结论：
  - ✅ 端口冲突修复生效：`[Bridge] patch_clash_config failed: 端口 7890 已被 Clash 的 mixed-port 占用`，立即失败；
  - ✅ 上一版的自检回滚正确：`[Clash] controller not ready on 7890, rollback to 9090`；
  - ✅ TUN 开/关、收托盘/恢复、WS 重连都正常（`[Tray] icon refreshed tun=true/false` 成对出现）；
  - 噪音（非 bug）：冷启动瞬间前端查控制器会失败（`[Http] ... code=2300007`、`MihomoWs ws error code=200`），
    重试后自愈；mihomo 重载时自身打印 `External controller serve error: http: Server closed`；
    节点健康检查超时是订阅节点问题。
- 改动：
  1. 托盘默认图标（TUN 关）改成绿色填充 logo：新增 `rawfile/icons/tray_green.png`，
     颜色取官方 TUN 状态图圆圈绿 **#15BC51**（从上游图标像素采样），白/黑槽位都用它；
     TUN 开仍是「绿圈 + 白 logo」，两者可区分。
  2. 冷启动窗口位置下移：`EntryAbility.centerWindowIfFloating` 原来只按 `availableHeight` 居中，
     底部 Dock 被扣掉导致整体偏上。现在补 `(screen.height - availableHeight) / 2` 的下移偏置，
     并夹在可用区内，避免压到 Dock（实测 1886 可用 / 1394 窗高下，y 246 → 343）。
  3. 日志噪音：`BackupService.copyAny` 对 URI 的 copyFileSync 失败属正常路径，warn 降为 info。
- 验证：HAP 编译 ✅ `76,091,868 B`（2026-12-01 23:11，md5 5261c1b9…）；包内确认含 `tray_green.png` /
  `bottomBias`；**真机 ❓**。
- 下一步：主人复测图标颜色与窗口位置；若仍偏，按日志里新加的 `screen / bias` 字段微调。

## 2026-12-01 23:18 · 更正托盘图标样式：TUN 关仍黑白，TUN 开为绿色渐变填充

- 主人更正上一版的误解：不是把默认图标改绿，而是
  **TUN 关 = 原默认白/黑 logo**、**TUN 开 = 绿色填充 logo**；
  绿色是渐变（最上 #AED123 → 最下 #10BB53），实在做不了渐变就用 #A2D225 填充。
- 实现：由于图标是静态资源，直接在构建侧预渲染渐变，运行时无需渐变 API：
  `tray_tun_green.png`（64×64，按 logo alpha 保留形状，逐行线性插值 #AED123→#10BB53，
  渐变范围对齐 logo 的非透明包围盒 y=3..60）；白/黑槽位共用这一张彩色图。
  删除上一版错误的 `tray_green.png`、以及不再使用的 `tray_tun_white/black.png`（上游圆环图）。
- NOTICE 同步：不再内置上游图标素材，改为「按官方配色自制的渐变图」。
- 验证：HAP 编译 ✅ `76,084,098 B`（2026-12-01 23:18，md5 5c3935b5…）；
  包内 icons 只剩 `tray_white/tray_black/tray_tun_green`；**真机 ❓**。

## 2026-12-01 23:24 · 窗口位置改百分比 + TUN 图标换品牌色渐变

- 窗口位置：主人要求再往上一点，且**按百分比**算（以后换大屏也要居中）。
  `EntryAbility.centerWindowIfFloating` 改为比例模型：
  `y = (screenH - 窗高) * WINDOW_TOP_RATIO`，`WINDOW_TOP_RATIO = 0.47`（比正居中略偏上），
  再按可用高度夹住防止压 Dock。2080 屏 / 1394 窗高下从 343 → 322；换屏/改 DPI/改窗高都按比例走。
- TUN 图标：绿色渐变（#AED123→#10BB53）主人觉得不协调，换成品牌色渐变
  **上 #F080C2（粉）→ 下 #9882FA（紫）**，预渲染为 `tray_tun_gradient.png`（64×64，
  按 logo 非透明包围盒逐行插值），白/黑槽位共用；删除 `tray_tun_green.png`。NOTICE 同步。
- 验证：HAP 编译 ✅ `76,083,946 B`（2026-12-01 23:24，md5 95434570…）；
  包内 icons 为 `tray_white/tray_black/tray_tun_gradient`；**真机 ❓**。

## 2026-12-04 00:15 · 修托盘菜单 IP 信息更新不及时

- 反馈：左键托盘菜单里的 IP 信息更新迟钝（切 TUN / 切节点后点开，还是旧出口的 IP）。
- 根因（三处叠加）：
  1. `TrayPanel.syncLocalFlags()` / `loadLocalInfo()` 检测到 TUN 状态变化时只 `syncAppProxy()`，
     没重拉 IP；而 30s 兜底节流又把更新窗口拖到半分钟内；
  2. 节点变化（`readNode`）完全没触发 IP 刷新 —— 切节点后节点名变了、IP 还是旧的；
  3. 检测服务只有 `api.ip.sb` 一家，它一慢/一挂就停在缓存值；且面板打开时
     `pollSlow` 与 `fetchIp` 会并发打两遍请求（节流窗口没先占）。
- 改动（`entry/src/main/ets/pages/TrayPanel.ets`）：
  - 新增 `applyTunState()`：TUN 变化 → 更新 app 代理 + `scheduleIpRefresh(2000)`；
  - 新增 `scheduleIpRefresh()`：防抖刷新，先占 10s 节流窗口，事件连环触发只发一次请求；
  - 新增 `noteNodeChange()`：节点变化（含切直连）→ `scheduleIpRefresh(1500)`，首帧只记基线；
  - 面板内切模式成功后 → `scheduleIpRefresh(1200)`（原来只在 TUN 开时立即拉）；
  - 兜底节流 30s → 10s；
  - `fetchIp` 改为多服务顺序回退（api.ip.sb → ipwho.is → get.geojs.io），
    统一映射到面板字段（新增 `applyIpData` / `requestIp` / `jsonObj`）；
  - `aboutToAppear` / `onPageShow` 先占节流窗口再 `pollSlow`，避免并发重复请求；
  - `aboutToDisappear` 清理 `ipTimer`。
- 验证：HAP 编译 ✅ `76,091,519 B`（2026-12-04 00:11，md5 f84d8d51…）；
  **真机 ❓**（本次改动需主人实测：切 TUN / 切节点 / 切模式后打开面板看 IP 是否跟手）。
- 日志判据：面板日志会出现 `node changed ... refresh ip`；hilog `[TrayPanel]`。

## 2026-12-07 13:20 · 上游跟进交接的核对回执（不改代码）

- 背景：upstream 对话出了 `HANDOFF-UPSTREAM-2026-12-07.md`（813 行，A/B/C/D 分批），
  主人要求按代码与 API 实际验证后写回执，**代码交给主对话**。
- 核对方式：全静态。`diff -rq`、`git diff --name-status`、`cmp`、读 mihomo Go 源码、
  读 HarmonyOS SDK `.d.ts`、跑 `tsc --noEmit`、MCP 查 HTTP/代理相关文档。**未跑真机、未改一行产品代码**。
- 产出：[HANDOFF-UPSTREAM-REPLY-2026-12-07.md](../HANDOFF-UPSTREAM-REPLY-2026-12-07.md)；
  讨论板 3 项已答复（[UPSTREAM-DISCUSSION.md](../UPSTREAM-DISCUSSION.md)）。
- 关键结论（4 条阻断）：
  1. **批次 A 漏 53 个文件**：真实「上游改、我们没改」是 79 代码 + 39 locale = 118 个，交接只列 26 个。
     照做会编译不过（`connection-table.tsx` import 的 `connection-row-view` /
     `connection-relative-time` / `use-local-storage` 都不存在）。
  2. **`useProxiesData(true)` 那条是错的**：上游默认就是 `true`，且我们树里还没这个参数；
     交接「不传会停止 15s 轮询」是反的（传 `false` 才停）。
  3. **C1(c) 结论要反过来**：mihomo `component/auth` 的 `Users()` **只返回用户名**，
     `/configs.authentication` 是 `["user"]` 不是 `["user:pass"]`；
     且 `connection.HttpProxy` 自 API 12 就有 `username`/`password`，
     **不需要手拼 `Proxy-Authorization`**。
  4. **D1 校验不用改 Go**：前端已有 `js-yaml`（5.5.0，7 处在用，报错文本正好覆盖缩进/重复键），
     校验放前端预检 + `.bak` 兜底 + 「保存后 reload 失败回滚」即可。
- 其它修正：§3.1 里 `use-head-state.ts` 上游根本没有（真实路径在 `components/proxy/`）、
  `utils/noop.ts` 零改动；`bindings.ts` 冲突集 16 个一个不差（这节可放心）；
  `localStorage` 会因本地服务端口漂移而丢（**新发现，交接没提**）。
- 验证：文档自查 + 数字复核（140/43/97、31、22、118/39/79、26/53 全部可复现）；
  `tsc --noEmit` 基线 32 error（24 个是 `tauri-plugin-mihomo-api` 模块解析，属环境既有）。
- 交接：upstream 对话按回执 §1 修完 4 条再开工；真机两项（`36210da` / `d067e29`）建议先验收。

## 2026-12-07 13:30 · 推送通道变更（GitHub 代理桥失效，改直连 443）

- 现象：`node /tmp/http-connect.mjs` 的 CONNECT 能拿到 `200 Connection established`，
  但紧接着 SSH 报 `kex_exchange_identification: Connection closed by remote host`，
  三次重试都一样 → 代理出口对 `ssh.github.com:443` 有干扰。
- 验证：**不走代理直连 `ssh.github.com:443` 可用**（`Hi zhao2596989641! You've successfully authenticated`），
  已用它推上 `6621608`。
- 文档：`docs/ENV.md` 新增 §5.3「首选直连」，原 CONNECT 桥方案降级为 §5.4 备用并标注失效。
- 提醒：以后推 GitHub 先试直连；直连失败再回退桥。GitCode 仍可直连。

## 2026-12-07 17:55 · 上游跟进批次 A+B 完成（前端整取 + 冲突手工合并）

- 前置：主对话已落地回执 4 条阻断的三个前置修复（`33dd5df` 端口钉死 + YAML 校验 +
  `.bak` 回滚、`e03f7da` reload P0），开工指令按回执 §1/§2 执行。
- 批次 A（清单按回执 §1 H1 脚本生成，未手写）：
  - 114 个 M 整取 + 3 个 A（`use-local-storage.ts` / `connection-rule.ts` /
    `connection-rule-dialog.tsx`）+ 1 个 D（`delay.test.ts` 按 DELETED 档 rm，未写成空文件）；
  - 整取后与 target 全树 diff 只剩 22 个冲突文件 + 10 个我们独有文件（符合预期）。
- 批次 B（22 个冲突文件，逐个以上游 target 为底重放补丁；仅 4 个纯我们补丁的文件保留我们版为底）：
  - `bindings.ts`：取 target（Installing/auto_switch_selector_group/删 info）+ 重放
    `exportLogs`/`openAutoStartSettings` + **补回 `core_loading::start/end`**（我们的自定义 NoticeStatus）；
  - `cmds.ts`：target + `patchProfilesConfig` 直传 + `saveProfileFile` js-yaml 预检（e03f7da 形态）+
    `openAutoStartSettings`/`exportLogs`；
  - `delay.ts`：target（超时重测 + detached 槽位）+ 并发 6 + canBatch 整组测速（`delayGroup`）；
  - `use-render-list.ts`：target（删 chain 自动测速 + GroupCache 缓存）+ GLOBAL+所有组 +
    全局模式可折叠 + 乐观选择（`pendingVersion` deps）；删失效的 `findCurrentGroupMember` import；
  - `notice-handlers.ts`：删 `info` handler（上游删了该枚举；我们后端只发 core_loading::*）；
  - `main.tsx`：去 foxact `ComposeContextProvider`，嵌套 Provider + shim 首行保留；
  - `controller-viewer`/`layout-viewer`/`setting-system`/`profile-more`/`setting-verge-basic`/
    `proxy-control-switches`：我们版为底 + 上游计时器/图标延迟加载/`switchChangeValue`/
    函数式 setState/`setValue` 依赖；
  - `profile-item.tsx`：target 为底 + 重放 2 处 `IS_OHOS` 菜单项 + `onScriptUnsupported`；
  - `setting-verge-advanced`：我们版为底 + `UpdateViewerRef` 类型；**清死代码**（`onCheckUpdate`/
    `checkUpdateSafe`/`updateLastCheckTime` import）；
  - `ip-info-card.tsx`：**整取 target**（`staleTime: Infinity` + 手动刷新取代我们的 30s 轮询；
    `cv_ip_info_cache` queryKey 不变，事件总线 revalidate 兼容）；
  - `system-info-card`：我们版为底 + 上游 `showNotice.error(err)`；
  - 4 个 locale：target 为底 + 重放（home 的 `lastCheckUpdate` 文案、settings 的 3 个导出日志 key）；
  - generated i18n：target 为底 + 重放 3 个 key（`diff` 确认 3/3）。
- D3 前置：`package.json` 删 `foxact`/`foxts`/`compare-versions`，加 `tldts@7.6.4`；
  `npm install` 后 lock 干净（只增 tldts/tldts-core，Q8 答复=是）。
- **发现并修复一个新问题**：tsconfig 缺 `tauri-plugin-mihomo-api` 的 paths 映射（vite 有 alias、
  tsc 没有）→ 合并后 9 个 TS2339。加上映射后 **tsc 0 error**（合并前基线 78 → 合并后 0）。
- 验证：
  - `tsc --noEmit` **exit=0**（基线 78 error → 0）；
  - `vite build` ✅ 14612 模块，276 文件（含 `es6-kUCIHy1v.js` tldts chunk 272KB）；
  - HAP ✅ `76,429,285 B`（2026-12-07 17:49，md5 05647fb9…）；
  - HAP 内确认 `ruleDialog`/`autoSwitchSelectorGroup`(8处)/`xn--`(tldts 数据) 均在；
  - 补丁存活抽查 12 项全过（GLOBAL 全列表/可折叠/乐观选择/脚本提示×2/跳 Release/导出日志/
    控制器开关隐藏/TUN 齿轮隐藏/shim 首行/并发 6+canBatch/core_loading）；
  - **真机 ❓**（待主人：8 页面打开、代理页全局模式、延迟持续更新、D1 连接详情入口等）。
- 未做（按开工指令）：C 批 8 项 ArkTS 实现、D2b 完整跟随——等 A/B 真机验收后继续。

## 2026-12-08 15:10 · BUG-304：UDP 直连全失败（netlinkrib），国内流量「像在走代理」

- 反馈：规则模式下哔哩哔哩 / 华为应用市场「感觉还在走 VPN」。
- **日志先否定了「规则判错」的假设**（真机 `clash-verge-logs-20261208-145601.zip`）：
  - `bilibili.com` → `DomainSuffix(bilibili.com) → DIRECT` 58 次 ✅
  - B 站 CDN `111.17.77.15` → `GeoIP(cn) → DIRECT` 2550 次 ✅
  - 华为全家桶（dbankcloud / hicloud / hispace）→ `DomainSuffix(cn)` / `GeoIP(cn) → DIRECT` ✅
  - 真正走代理的 `Match` 只有 55 次，全是 ip.sb / crates.io / haitaiBrowser 之类
  → **规则完全正确，订阅自带 `GEOIP,CN,DIRECT` 已在生效**。
- 真因：**UDP 直连 4370 次全部失败**，TCP 直连 1287 次 0 失败。错误：
  `route ip+net: netlinkrib: permission denied`。
- 根因链：应用 UDP 包 → TUN → `Direct.ListenPacketContext` →
  `loopback.Detector.CheckPacketConn` → `iface.IsLocalIp(源地址)` →
  `iface.getCache()` → `anet.Interfaces()` → 标准库 `net.Interfaces()` → netlink →
  鸿蒙沙箱禁 netlink → EPERM → 错误上抛 → **UDP DIRECT 连接被整条拒绝**。
  `component/iface/anet/interface_android.go` 靠 `_android` 文件名后缀只在 Android 编译，
  我们 `GOOS=linux` 永远走 `interface.go`（`//go:build !android`）的 netlink 分支。
  TCP 不受影响，因为 `CheckConn` 不调 `iface`。
- 用户观感来源：B 站播放器优先 QUIC(HTTP/3=UDP 443)，UDP 直连一失败就退回 TCP 重连，
  每次重试都卡一下（同一 CDN IP 重试 2550 次）→ 表现成「流量还在走代理」。
- 修复：`component/iface/iface.go` 的 `getCache()` 在枚举网卡失败时**降级为空缓存** + warn，
  不再上抛错误。安全性：mihomo 自身出站不经 TUN，失去 `IsLocalIp` 环路保护不会自环
  （TCP 直连 1287/1287 成功为反证）。
- 落地：这是**我们对 mihomo 源码的第一处修改**（此前内核本体零改动），
  已重编 `libclash_core.so`（44,947,520 B，md5 fe8a957a…），补丁串
  `degrade to empty cache` 已进二进制。
- 验证：`go vet` ✅、`GOOS=linux GOARCH=arm64` 交叉编译 ✅、
  `scripts/build-core.sh` 四步全过（含未定义符号 + TLSDESC 校验）✅、
  HAP ✅ `76,428,891 B`（2026-12-08 15:09，md5 f4cb1c10…），
  HAP 内 `libs/arm64-v8a/libclash_core.so` 含补丁串 ✅。**真机 ❓**
- 真机判据：`core.log` 中 `netlinkrib` 应消失，改为
  `iface: enumerate interfaces failed (...), degrade to empty cache` 的 warn；
  B 站播放不再频繁重连、华为推送恢复正常。
- 顺手：`.gitignore` 补 `codes/ClashVerge_OHOS/logs/`（真机日志包目录此前未忽略）。

## 2026-12-08 18:15 · BUG-305 托盘面板关 TUN 后菜单自动缩起

- 来源：主人导出日志包 `codes/ClashVerge_OHOS/logs/export-20261208-174659.tar.gz`
  （hilog-app.txt / app.log / core.log），复现「左键托盘菜单点关闭 TUN → 菜单自动缩起，
  点开 TUN 不会」。
- 分析：面板（进程 38447 statusBarView）与主进程（37899）是两个进程。
  同一秒内两次点击的 hilog 时序对比（关键证据）：

  | | 开 TUN | 关 TUN |
  |---|---|---|
  | 图标更新 | `icon refreshed tun=true` 42.152 | `icon refreshed tun=false` 44.356 |
  | 面板 hide | 42.185（图标更新后 33ms） | 44.297 |
  | 网络变化 | `vpn is available` 41.446 | `vpn is lost` 44.296 → hide 44.297（1ms） |
  | 恢复 | 43.415 `page show again`（1.2s 后） | **无** |

  两次 icon update 都伴随系统 `16000078 Multi-instance is not supported` +
  `The size of the pixelmap exceeds the limit` —— 面板打开时 `updateStatusBarIcon` 被拒并 dismiss 弹窗。
  关 TUN 的 dismiss 元凶是 `vpn is lost` 广播（1ms 强相关），且 icon update 落在 hide 之后，
  系统不再 restore，所以菜单缩起不回来；开 TUN 顺序相反（icon update 先触发 hide，
  系统 1.2s 后自动 restore），所以用户感觉「开 TUN 菜单不缩」。
- 修复：`bridge/AppBridge.ets`
  - `syncTrayIcon()` 改 `async`，返回 Promise 供按序 await。
  - `toggleTun()` 关 TUN 分支：`await syncTrayIcon()` 提到 `TunController.stop()` 之前，
    让 dismiss→restore 发生在 VPN 断开之前，复用开 TUN 的 hide→restore 路径。
  - 末尾刷新改为 `if (enable)`，去掉关 TUN 在 stop 之后的重复刷新（那正是缩起的直接原因）。
- 验证：`sh scripts/build-hap.sh` ✅ BUILD SUCCESSFUL（39s），
  HAP `76,428,932 B`（18:13，md5 `f7560f27…`），`ets/modules.abc` 含 `syncTrayIcon` ✅。
  真机 ❓：装机后关 TUN，菜单应短暂闪一下后 1 秒内自动恢复展开；
  日志 `icon refreshed tun=false` 应在 `vpn is lost` / `onPageHide` 之前。

## 2026-12-08 21:25 · BUG-305 诊断版 + BUG-306 托盘图标不同步

- BUG-305 第一次修复（8583f10）真机复测无效：关 TUN 仍收起。
  20:36 复测日志确认：面板 `onPageHide` 在 `vpn extension stopped`(20:36:23.581)
  与 `app http proxy cleared`(23.582) 之后 18ms（23.600）；对照实验连点四次模式按钮
  面板都不收，开 TUN 两次也不收 → 锁定在关 TUN 分支。
  2in1 无 VPN 钥匙图标（主人确认），「图标消失导致重排」假设作废。
  本版把「清 app 级代理」延后 1.2s 与停 VPN 错开，并加
  `stopVpnExtensionAbility begin/end` / `deferred app http proxy clear` 打点。
- BUG-306 新发现：快速开→关时 `TunController.start()` 的迟到的结果
  （12:42:52.644 `tun is up`）出现在 `vpn extension stopped`(52.641) 之后，
  把 running 又置 true —— 图标与真实状态不同步的直接原因。
  另 `TrayIcon.refresh()` 异步无队列，多次调用可能乱序；历史有 1010710003 被丢弃。
  修复：`tunOpChain` 串行队列 + `TunController.gen` 回滚 + 图标刷新「最新优先」循环
  + 1010710003 退避重试 + 结束后 0.8s/2.5s 补刷。
- 构建：`sh scripts/build-hap.sh` ✅（59s），HAP 76,435,142 B（21:21，md5 d8b5af49…）。
  真机 ❓：快速连点 TUN 后图标应与最终状态一致；关 TUN 若仍收面板，
  看 `onPageHide` 前最后一条是 `stopVpnExtensionAbility end` 还是 `deferred app http proxy clear`。

## 2026-12-27 12:16 · BUG-201 主页 IP 卡报 `Cannot read properties of undefined (reading 'trim')`

- 来源：主人截图 + 日志包 `logs/clash-verge-logs-20261227-120710.zip`。
  主页 IP 信息卡红字报 `Cannot read properties of undefined (reading 'trim')`，
  而托盘菜单 IP 正常。
- 根因：mihomo `/configs` 原始键是 kebab-case（`mixed-port` / `bind-address` / `allow-lan`），
  前端 `BaseConfig`（ts-rs 生成）是 camelCase（`mixedPort` / `bindAddress` / `allowLan`）。
  `plugin:mihomo|get_base_config` 之前把原始 JSON 直接透传。
  上游 `getIpInfo()` → `resolveIpProxy()` 解构 `bindAddress` 得到 undefined，
  `getProxyHost()` 里 `bindAddress.trim()` 抛 TypeError。
  `resolveIpProxy()` 在 IP 服务重试循环之外调用，所以错误原样冒到卡片上。
  托盘菜单走 `TrayPanel.ets` 自己的 `HttpClient`，不经过 getBaseConfig，所以正常。
  回归引入：`7e79c59`（上游批次 A+B）整取后新增 `resolveIpProxy`。
- 修复：`bridge/MihomoBridge.ets`
  - 新增 `toCamelCase()` / `camelizeConfig()`，`get_base_config` 返回前递归把响应的
    kebab-case 键归一化成 camelCase（原始键同时保留）；
  - 内核没起来时的兜底对象改用 camelCase 键，并补 `allowLan` / `bindAddress` / `authentication`。
- 验证：`sh scripts/build-hap.sh` ✅ BUILD SUCCESSFUL；HAP 76,445,555 B（2026-12-27 12:14，
  md5 ac59194f…），`ets/modules.abc` 含 `camelizeConfig` / `toCamelCase` ✅。真机 ❓
- 真机判据：主页 IP 卡不再报 trim 错误，能正常显示节点出口 IP。
