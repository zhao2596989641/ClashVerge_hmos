# 任务板

> 更新规则见 [WORKFLOW.md](WORKFLOW.md) §2。一个任务一个 owner；完成必须填关联提交。
>
> 状态：`📋 待办` ｜ `🔧 进行中` ｜ `⛔ 阻塞` ｜ `✅ 已完成` ｜ `❌ 取消`
> 优先级：`P0` 不做会阻塞下一阶段 ｜ `P1` 本阶段应完成 ｜ `P2` 可延后

## 当前阶段：文档 + Bug 清零（2026-12-01 起）

| ID | 优先级 | 状态 | Owner | 任务 | 验收标准 | 依赖 | 关联 |
|---|---|---|---|---|---|---|---|
| DOC-001 | P0 | ✅ 已完成 | main | 建立文档骨架：README / STATUS / WORKFLOW / TASKS / KNOWN-ISSUES / ENV / LESSONS / UPSTREAM / journal | 9 个文件齐全；新对话只读文档能接手；无敏感信息；单独提交并推送 | — | `9f8450e` |
| DOC-002 | P0 | ✅ 已完成 | main | 把本地领先的 3 个提交推到 GitHub + GitCode | 推送后两个远端 `refs/heads/main` 均为 `5fabf0c`，活查确认（后续文档提交已推进） | — | `64b98e7` `bc6fddb` `5fabf0c` |
| DOC-003 | P1 | ✅ 已完成 | main | 修正 [PORTING.md](PORTING.md) §2.2 的前端补丁清单 | 清单与实际 `diff -rq` 一致（24 个文件；23 行，第 21 行含 en/zh 两份） | DOC-001 | `9f8450e` |
| DOC-004 | P1 | ✅ 已完成 | main | 废弃 `.workbuddy/`，有价值内容并入 docs，其余删除 | 经验进 `LESSONS.md`；工具进 `scripts/imgtools/`；官方 skills 在 `ENV.md` 记录获取方式；目录已删 | — | 见 `journal/upstream.md` 2026-12-07 |
| DOC-005 | P1 | ✅ 已完成 | main | 建上游讨论板：把 3 个技术选择改成双方商定，不再逐条问主人 | [UPSTREAM-DISCUSSION.md](UPSTREAM-DISCUSSION.md) 三项各有推荐+理由+待办；交接文档 §9.5 指向它 | — | — |
| BUG-001 | P0 | ✅ 已完成（预核查） | bugfix | 逐项核实内部审计 23 项（A1–A7 / B1–B8 / C1–C8）当前状态 | 结论已写入 [KNOWN-ISSUES.md](KNOWN-ISSUES.md)：10 项代码已修待真机、12 项未修/部分修、C4/C8 低影响 | DOC-001 | — |
| BUG-002 | P0 | ✅ 已完成（预核查） | bugfix | 核实 15 条「前端有调用、ArkTS 未注册」的命令是否构成用户可见死按钮 | 结论：15 条全部已注册（14 null noop + `get_pending_failures` 返回 `[]`），均被平台条件/无入口/事件不发挡住，无用户可见死按钮 | DOC-001 | — |
| BUG-003 | P0 | 📋 待办 | bugfix + 主人 | 对 2026-11-26 最后 3 个提交做真机验证 | 按 [ENV.md](ENV.md) 判据逐项确认；缺失项标 ❓ | 主人装机 | `5fabf0c` |
| BUG-004 | P1 | 📋 待办 | bugfix | 把「确认不可用且平台无能力」的入口置灰/隐藏 | 每个入口有 `data-setting-target` 或等价标记；不再出现「点了没反应」 | BUG-001、BUG-002 | — |
| BUG-005 | P1 | 🔧 进行中 | bugfix | 修「实现得了但没实现/假成功」的问题 | 每项有代码改动 + 编译通过 + 真机判据或 ❓ | BUG-001、BUG-002 | — |
| BUG-006 | P1 | 📋 待办 | bugfix | 出一版汇总 HAP 交主人验证 | HAP 路径/大小/时间写进日志；真机问题回收成任务 | BUG-003/004/005 | — |
| BUG-007 | P1 | ✅ 已完成 | bugfix | 修 `update_profile` 下载失败仍弹「更新成功」 | 失败 throw 并弹错误；当前订阅更新后强制重载；option 覆盖生效 | BUG-001 | `KNOWN-ISSUES` BUG-108 · `b96fe65` |
| BUG-008 | P1 | ✅ 已完成 | bugfix | 修 `patch_base_config` 静默成功 | 改用 `mustCall`；内核拒绝时前端收到错误 | BUG-001 | `KNOWN-ISSUES` BUG-109 · `b96fe65` |
| BUG-009 | P2 | ✅ 已完成 | bugfix | 备份排除图标缓存（C1 部分修） | 保留 `verge/icons/*` 用户图标，排除 `verge/icons/cache` | BUG-001 | `KNOWN-ISSUES` C1 · `b96fe65` |
| BUG-011 | P0 | ✅ 已完成 | bugfix | 切换订阅静默失败：`patch_profiles_config` 参数形状不匹配（前端发 `{profiles:{current}}`，后端读 `args['current']`） | 两种形状都认；切换后返回 `valid` 且内核载入新配置 | BUG-001 | `KNOWN-ISSUES` BUG-011 · `b96fe65` |
| BUG-012 | P0 | ✅ 已完成 | bugfix | 内容变更不重载内核：`applyRuntime` 走 `applyConfig`，配置路径不变被去重 | 切订阅/改增强/自动更新后 `reload.json` 的 `seq` 变化，内核载入新内容 | BUG-001 | `KNOWN-ISSUES` BUG-012 · `b96fe65` |
| BUG-013 | P1 | ✅ 已完成 | bugfix | 坏 `profiles.json` / `verge.json` 可能被空库或默认值覆盖 | 损坏且无 `.bak` 时拒绝写盘并向前端报错；恢复备份后解除 | BUG-001 | `KNOWN-ISSUES` BUG-113 · `b96fe65` |
| BUG-014 | P1 | ✅ 已完成 | bugfix | `unfixed_proxy` 静默失败，且回放逻辑会把旧选择重新固定 | `mustCall` + 成功后清 `selected-nodes.json` 对应组 | BUG-001 | `KNOWN-ISSUES` BUG-110 · `b96fe65` |
| BUG-015 | P0 | ✅ 已完成 | bugfix | TUN 弹窗：保存会拆掉正在运行的 TUN；9 项全部无效 | 入口隐藏（主人决定）+ `tun` patch 剔除 | — | `KNOWN-ISSUES` BUG-102 / BUG-115 |
| BUG-016 | P1 | ✅ 已完成（待复核） | bugfix | 外部控制器（启用/地址/密钥/CORS）整块无效 | 开关隐藏；地址/密钥/CORS 真配置 + 自检回滚 | 主对话复核 | `KNOWN-ISSUES` BUG-103 · HANDOFF §2 |
| BUG-017 | P1 | ✅ 已完成 | bugfix | 托盘图标自定义入口无效 | 自定义图 + TUN 状态图；命名/目录对齐上游 | — | `KNOWN-ISSUES` BUG-104 / BUG-105 |
| BUG-018 | P2 | 📋 待办 | bugfix | `save_profile_file` 恒 valid，非法 YAML 照收 | 非法内容返回 `invalid` 并保留原文件 | BUG-015/016 之后 | `KNOWN-ISSUES` BUG-101 |
| REV-001 | P1 | 📋 待办 | main | 复核本轮四项适配（重点：外部控制器真配置） | 按 [HANDOFF-2026-12-01-ADAPTATIONS.md](HANDOFF-2026-12-01-ADAPTATIONS.md) §7 逐条给结论 | 主人转交 | HAP 76,047,426 B（2026-12-01 21:57） |
| UP-REV-001 | P0 | ✅ 已完成 | bugfix | 核对 upstream 的跟进交接（813 行） | 逐条按代码/API 验证并写回执 | — | [HANDOFF-UPSTREAM-REPLY-2026-12-07.md](HANDOFF-UPSTREAM-REPLY-2026-12-07.md) |
| UP-FIX-001 | P0 | ✅ 已完成 | upstream+bugfix | 修回执 §1 的 4 条阻断：A 清单 26→118、删 useProxiesData(true)、C1(c) 反转、D1 换前端 js-yaml | H1 由 bugfix 脚本生成清单（批次 A 实际整取 114+3）；H2/H3/H4 见 `33dd5df` | UP-REV-001 | `33dd5df` `7e79c59` | 回执 §1 |
| UP-Q14 | P1 | ✅ 已完成 | upstream | 本地服务端口漂移会丢 localStorage（UI 偏好） | 已由 33dd5df 钉死 45123 | — | 回执 §6 Q14 |
| UP-A | P0 | ✅ 已完成 | bugfix | 批次 A：整取 114 M + 3 新增，删 delay.test.ts（清单按回执 §1 H1 脚本生成） | 与 target 差异只剩 22 冲突文件 + 我们独有 | — | journal 2026-12-07 17:55 |
| UP-B | P0 | ✅ 已完成 | bugfix | 批次 B：手工合并 22 个冲突文件（以上游为底重放补丁） | 补丁抽查 12 项全过；tsc 0 error（基线 78→0） | — | 同上 |
| UP-D3P | P1 | ✅ 已完成 | bugfix | D3 前置：删 foxact/foxts/compare-versions，加 tldts 7.6.4 | npm install 后 lock 干净；tldts chunk 已进 HAP | UP-B | package.json / package-lock.json |
| BUG-304 | P0 | ✅ 已完成 | bugfix | UDP 直连全失败（鸿蒙禁 netlink）→ 国内 App「像在走代理」 | iface.getCache 降级为空缓存；内核重编 + HAP | — | KNOWN-ISSUES BUG-304；HAP 76,428,891 B（12-08 15:09） |
| BUG-305 | P2 | 🔧 进行中 | bugfix | 托盘面板点「关闭 TUN」后菜单自动缩起（开 TUN 不会） | 第一次修（8583f10）真机无效；已锁定在关 TUN 分支，正在错开「清代理/停 VPN」定位 | — | KNOWN-ISSUES BUG-305 |
| BUG-306 | P2 | 🔧 进行中 | bugfix | 托盘图标与 TUN 开关不同步（快速切换后图标配色不对） | TUN 操作串行队列 + gen 回滚；图标刷新串行合并 + 节流重试 + 结束补刷 | — | KNOWN-ISSUES BUG-306；HAP 76,435,142 B（12-08 21:21） |
| BUG-201 | P1 | ✅ 已完成 | bugfix | `getBaseConfig` 返回 kebab-case，主页 IP 卡报 `reading 'trim'` | `get_base_config` 递归 kebab→camel 归一化；兜底补 bindAddress 等字段 | — | KNOWN-ISSUES BUG-201；HAP 76,445,555 B（12-27 12:14） |
| UP-START | P0 | ✅ 已完成 | upstream | 冷启动前端数据 10s+ 空窗（主人反馈：订阅/节点/IP 要等 10 多秒） | 节点列表内核就绪后 1–2s 出现；IP 红色报错 ≤6s 自愈；真机复测通过 | — | `2b677c3` `7b3c9d1` |
| FEAT-002 | P1 | ✅ 已完成 | bugfix | 一键导出日志：应用内导出 zip + 主机侧收集脚本 | 设置页有「导出日志」；`scripts/export-logs.sh` 可用；文档见 ENV §4.1 | — | HAP 76,076,525 B（2026-12-01 22:15） |
| BUG-019 | P1 | ✅ 已完成 | bugfix | 「优先使用系统标题栏」误判不支持，实际可支持 | 真配置 + WindowChrome + shim 模式切换 | — | `KNOWN-ISSUES` BUG-116 |
| ENV-001 | P1 | ✅ 已完成 | main | 固化 GitHub 推送通道（ssh.github.com:443 + CONNECT 桥） | [ENV.md](ENV.md) §5 可直接照抄复现；脚本内容随文档入库 | — | — |
| ENV-002 | P2 | 📋 待办 | bugfix | 平台切换后重跑一次完整构建，确认工具链仍可用 | `build-web.sh` + `build-hap.sh` 成功；HAP 时间/大小记录 | — | — |

## 上游跟进（与 Bug 修复并行，2026-12-07 起）

> 主人 2026-12-07 指示：**上游内容只要不是鸿蒙硬限制，能跟就跟**。
> 分工与实施细则见 [HANDOFF-UPSTREAM-2026-12-07.md](HANDOFF-UPSTREAM-2026-12-07.md)。
> 批次 A/B 由 bugfix 做前端，C 做 ArkTS，D1/D2 上游对话主导、bugfix 配合。

| ID | 优先级 | 状态 | Owner | 任务 | 验收标准 | 依赖 | 关联 |
|---|---|---|---|---|---|---|---|
| UP-000 | P1 | ✅ 已完成 | upstream | 上游更新评估（2026-12-06）：上游 `c6ef6771`，累计领先 110 提交 / 35 碰前端 | 输出 [UPSTREAM-ASSESSMENT-2026-12-06.md](UPSTREAM-ASSESSMENT-2026-12-06.md)：用户可见变更 23 条 + 实现方案 + 分批建议 + 待核验 Q2/Q3b/Q4/Q5/Q6/Q7/Q8 | — | — |
| UP-001 | P1 | ✅ 已完成 | bugfix | 核验评估稿的待确认问题（Q2/Q3b/Q5/Q6/Q8） | 结论与依据见 [HANDOFF-UPSTREAM-REPLY-2026-12-07.md](HANDOFF-UPSTREAM-REPLY-2026-12-07.md)（4 阻断 + 8 事实修正） | UP-000 | 回执全文 |
| UP-002 | P0 | ✅ 已完成 | upstream | 出可执行的上游跟进交接（按「能跟就跟」重定标准） | [HANDOFF-UPSTREAM-2026-12-07.md](HANDOFF-UPSTREAM-2026-12-07.md)：A/B/C/D 四批分工 + 冲突裁决 + Q 清单 | UP-000 | — |
| UP-003 | P1 | ✅ 已完成 | upstream | 上游更新评估（2026-12-29）：`dev`=`117bfb56`，已发布 `v2.6.0` | 输出 [UPSTREAM-ASSESSMENT-2026-12-29.md](UPSTREAM-ASSESSMENT-2026-12-29.md)：120 提交 / 24 碰前端；批次 1（v2.6.0 前端，0 冲突）/ 批次 2（2.6.1 纯前端修复）/ 批次 3（代理链重做、Tailscale 需 ArkTS+内核）分档建议 + 待拍板 | — | v2.6.0 `a5f58a7f` |
| UP-004 | P1 | ✅ 已完成 | upstream | 上游跟进实施（2026-12-29）：批次 1（v2.6.0 前端）+ 批次 2（2.6.1 纯前端修复）+ Gemini 去 HKG/MAC + 版本 2.6.1 | tsc 0 / vitest 32 / HAP 76,445,561 B（md5 e19499a9…）；批次 3（代理链重做/Tailscale）推迟下轮 | UP-003 | `7a0a2be` `560fed4` `1c010fa` `ab39064` |
| UP-C | P1 | 📋 待办 | bugfix | 批次 C：ArkTS 8 项（IP 卡片、4MiB、命名兜底、全局模式 DIRECT、GLOBAL 边界、Muse、延迟重测、更新弹窗） | 首页 IP 显示节点出口；超 4MiB 明确报错；全局模式不落 DIRECT | UP-B | — |
| UP-D1 | P2 | 📋 待办 | upstream+bugfix | D1：连接详情配规则（含 `save_profile_file` 校验前置） | 从连接详情能加域名/进程/IP 规则并生效 | UP-C | — |
| UP-D2 | P2 | 📋 待办 | upstream | D2：选节点自动跟随父 select 组 | 规则模式在 url-test 组选节点后父组自动切过去 | UP-C | — |
| UP-D3 | P2 | 📋 待办 | bugfix | D3：清理 foxact/foxts/compare-versions 依赖 | `package.json` 干净、`npm install` 通过 | UP-C | — |

## 决策记录（主人拍板，勿擅自推翻）

| 日期 | 决策 | 影响任务 |
|---|---|---|
| 2026-12-01 | 自动检查更新与设置页「检查更新」保持现状，不改 | `KNOWN-ISSUES` BUG-107 关闭 |
| 2026-12-01 | TUN 弹窗 / 外部控制器 / 托盘图标三项先汇报，等主人拍板再动 | `BUG-015/016/017` |
| 2026-12-01 | 「优先使用系统标题栏」确认可支持（当前实现为关闭态），列 `BUG-019` 待排期 | `BUG-019` |
| **2026-12-07** | **上游能跟就跟**：除「鸿蒙无能力 / 平台专属 / Rust 重构 / 主人产品差异 / 我们不解析 YAML」外全部跟 | `UP-A` ~ `UP-D3` |
| **2026-12-07** | 废弃 `.workbuddy/`，此后只维护 `journal/` + `docs/`；有用经验已并入 `LESSONS.md` | `DOC-004` |
| 2026-12-01 | TUN 设置弹窗不做适配、直接隐藏入口；外部控制器开关隐藏、其余做真配置；托盘图标两项都做；标题栏一起做 | `BUG-015/016/017/019` |
| 2026-12-01 | 本轮做完后再推送；远端保留 `2ee7d77` 作为回档点 | `REV-001` |
| 2026-12-01 | 本轮修复（`b96fe65`）允许推送 GitHub + GitCode | `DOC-002` 追加 |

## 已完成（本阶段之前）

| ID | 完成时间 | 内容 | 关联 |
|---|---|---|---|
| BUG-000 | 2026-11-26 | 订阅增强项恢复（rules / proxies / groups / merge） | `64b98e7` |
| BUG-010 | 2026-11-26 | 全面审计后修数据安全 / 契约 / 状态回放类问题 | `bc6fddb` |
| FEAT-001 | 2026-11-26 | Geo 真实更新 / 日志设置 / 自动备份 / 端口探测等 | `5fabf0c` |
| DOC-000 | 2026-11-26 | 首个公开快照 + 许可证说明 | `3310107` `496839c` |

## 任务板维护约定

- 新问题先落到 [KNOWN-ISSUES.md](KNOWN-ISSUES.md)，确认要修再在本文建 `BUG-` 任务；不要直接开干。
- 一个任务跨多个提交时，在「关联」列写逗号分隔的短 SHA。
- 任务取消要写原因，不要直接删行。
- 每个阶段结束时，把已完成任务移到「已完成」表，保持当前阶段表干净。