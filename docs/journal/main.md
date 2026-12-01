# 主对话日志

## 2026-12-01 17:35 · 建立文档骨架 + 推送 3 个本地提交

- 目标：让下一个对话只读文档就能接手；同时把本地领先的 3 个提交推到两个远端，防止换机/对话丢失。
- 结论：
  - 文档层从「4 篇技术文档」扩展为「技术文档 + 协作文档 + 逐轮日志」。
  - 新建 `docs/README.md`（导航）、`STATUS.md`（现状）、`WORKFLOW.md`（规约）、`TASKS.md`（任务板）、
    `KNOWN-ISSUES.md`（已知问题）、`ENV.md`（环境/构建/推送）、`LESSONS.md`（经验）、`UPSTREAM.md`（上游手册）、
    `journal/`（本目录）。
  - 主人 2026-12-01 调整优先级：**先文档，再 Bug 清零，最后上游跟进**；上游同步暂停。
- 改动：
  - 文档：`docs/README.md`、`docs/STATUS.md`、`docs/WORKFLOW.md`、`docs/TASKS.md`、
    `docs/KNOWN-ISSUES.md`、`docs/ENV.md`、`docs/LESSONS.md`、`docs/UPSTREAM.md`、`docs/journal/*`。
  - 代码：无。
  - 提交：`docs(status): ...`（本轮单独提交）。
- 验证：
  - 3 个既有提交已推送并活查：GitHub / GitCode 的 `refs/heads/main` 曾均为 `5fabf0c` ✅。
  - 本轮文档提交 `9f8450e`，推送后活查两个远端均为 `9f8450e` ✅。
  - 构建未重跑（本轮只改文档）。
- 未做 / 阻塞：
  - `KNOWN-ISSUES.md` 里部分条目标「待核实」，等 Bug 修复对话逐项确认。
  - `PORTING.md` §2.2 的 2 处过时清单已在本轮修正（`DOC-003` 完成）。
- 交接：
  - Bug 修复对话从 `STATUS.md` → `WORKFLOW.md` → `TASKS.md` → `KNOWN-ISSUES.md` 开始；
  - 上游对话保持暂停，等 Bug 清零后再启动。

## 2026-12-01 17:50 · 只读核查修正：15 条「缺失命令」全部已注册

- 目标：核实前端命令与 ArkTS 注册的差集，判断是否有用户可见死按钮。
- 结论：
  - 15 条里 14 条在 `AppBridge.installNoops()` 的 `nullCommands` 返回 `null`；
    `get_pending_failures` 在 `emptyListCommands` 返回 `[]`。**不存在 command not implemented 缺口。**
  - 这些命令对应的服务模式/更新器/UWP/DevTools/通知事件 UI 在鸿蒙全部不可达；
    `get_runtime_state` 返回 `mode='Service'`、`serviceUsable=false`，服务安装/迁移/提权对话框不会打开。
  - 真正的用户可见问题是 P1 的假成功：`save_profile_file` 假 valid、TUN 5 字段、外部控制器、
    `auto_check_update`；托盘自定义图标 3 个入口仍可见但无效果（`tray_icon`/`enable_tray_speed` 是 macOS-only，不算）。
- 改动：修正 `KNOWN-ISSUES.md` 的死按钮/noop 专项、BUG-104/105、删除误报的 BUG-205；更新 `LESSONS.md` §4.4。
- 验证：逐条追调用链 + 平台条件 + shim 隐藏规则；未改业务代码。
- 交接：Bug 修复对话直接按 `KNOWN-ISSUES.md` 的 P1 假成功列表开工即可。

## 2026-12-01 17:58 · 审计 23 项预核查完成

- 目标：把内部审计 A1–A7 / B1–B8 / C1–C8 在**当前代码**上的状态核实清楚，供 Bug 修复对话直接开工。
- 结论：
  - 代码已修、待真机：A1 端口探测、A5 Geo 更新、A7 provider 非 2xx 抛错、B1 自动备份、B2 日志设置、
    B5 订阅事件、B7 打开文件、C2 core.log、C3 恢复校验。
  - 未修：A2 TUN 5 字段、A3 外部控制器、A4 save_profile_file 假 valid、A6 provider 面板、B3/B4 托盘图标、
    B6 拖拽 YAML、B8 auto_check_update、C4 vpn-status 竞争、C5 系统代理地址、C6 getBaseConfig 命名、
    C7 fixed、C8 chain。
  - 部分修：C1 备份已排除 core/runtime/logs/backups，但未排除 `verge/icons`。
  - 新增发现（已补进 `KNOWN-ISSUES.md`）：`update_profile` 下载失败只打日志（BUG-108）、
    `patch_base_config` 用 call 不用 mustCall（BUG-109）、`unfixed_proxy` 静默失败（BUG-110）、
    `sync_runtime_providers` noop（并入 BUG-106）。
- 改动：更新 `KNOWN-ISSUES.md`、`TASKS.md`、`LESSONS.md`。
- 验证：逐项读当前代码 + 行号证据；未改业务代码，未真机验证。
- 交接：Bug 修复对话按 `KNOWN-ISSUES.md` 的 P1 → P2 → P3 顺序开工；先做真机验证的 3 个提交。
