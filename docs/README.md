# 项目文档导航

Clash Verge Rev 的 HarmonyOS 移植工程的**协作文档层**。技术文档（架构、构建、移植说明）在下面「技术文档」一节，
本层解决的是另一件事：**多对话协作、任务追踪、经验沉淀、防上下文丢失**。

> 一句话规矩：**每轮结束前，把「做了什么 / 结论 / 验证 / 未做」写进 `journal/`，和代码一起提交。**
> 下一轮（或下一个对话）只读文档就能接手，不需要主人重讲一遍。

---

## 新对话从这里开始

按顺序读，不要跳：

| # | 文件 | 读它是为了知道 |
|---|---|---|
| 1 | [STATUS.md](STATUS.md) | 项目现在什么状态、基线版本、哪些验证过、哪些是当前优先事项 |
| 2 | [WORKFLOW.md](WORKFLOW.md) | 你能改什么、不能改什么、提交和推送的规矩、日志怎么写 |
| 3 | [TASKS.md](TASKS.md) | 当前有哪些任务、谁负责、依赖关系、验收标准 |
| 4 | [KNOWN-ISSUES.md](KNOWN-ISSUES.md) | 已知的 bug / 死按钮 / 假实现，**修的时候按这里的优先级来** |

只有四篇，读完就能开工。需要细节再往下查：

| 文件 | 内容 |
|---|---|
| [ENV.md](ENV.md) | 本机构建环境、三条构建命令、git 与推送（含 GitHub 代理通道）、环境坑 |
| [LESSONS.md](LESSONS.md) | 踩过的坑与查证过的平台/内核语义（改代码前必看） |
| [UPSTREAM.md](UPSTREAM.md) | 上游基线、补丁清单、冲突、跟进决策 |
| [UPSTREAM-DISCUSSION.md](UPSTREAM-DISCUSSION.md) | **上游跟进的待商定事项**（上游对话 ↔ Bug 对话的讨论板，两边一致就执行） |
| [HANDOFF-UPSTREAM-2026-12-07.md](HANDOFF-UPSTREAM-2026-12-07.md) | 上游跟进的可执行分工方案（A/B/C/D 四批） |
| [HANDOFF-2026-12-01-ADAPTATIONS.md](HANDOFF-2026-12-01-ADAPTATIONS.md) | 2026-12-01 四项适配（TUN 入口隐藏 / 外部控制器 / 托盘图标 / 标题栏）的实施说明与评审重点 |
| [HANDOFF-UPSTREAM-2026-12-07.md](HANDOFF-UPSTREAM-2026-12-07.md) | （upstream 对话）上游跟进分工方案：A/B/C/D 分批 |
| [HANDOFF-UPSTREAM-REPLY-2026-12-07.md](HANDOFF-UPSTREAM-REPLY-2026-12-07.md) | （bugfix 对话）上文的逐条核对回执：4 条阻断问题 + 8 条事实修正 + 讨论板答复 |
| [UPSTREAM-DISCUSSION.md](UPSTREAM-DISCUSSION.md) | 两个对话之间商定技术选择用的讨论板 |
| [journal/](journal/) | 逐轮工作日志，按对话分流，只追加 |

## 技术文档（公开，随仓库发布）

| 文件 | 内容 |
|---|---|
| [ARCHITECTURE.md](ARCHITECTURE.md) | 三进程架构、控制文件契约、端口常量、TUN 全链路、托盘 |
| [BUILD.md](BUILD.md) | 构建细节（工具链、签名、常见坑） |
| [PORTING.md](PORTING.md) | 相对上游的全部改动清单、与上游的行为差异 |
| [FAQ.md](FAQ.md) | 常见问题与平台限制的结论 |

根目录的 `README.md`（项目介绍）、`NOTICE.md`（第三方与许可）、`CHANGELOG.md`（版本变更）在仓库根。

---

## 目录约定

```
docs/
├── README.md          ← 本文件：导航
├── STATUS.md          ← 现状快照（每轮更新）
├── WORKFLOW.md        ← 协作规约（很少改）
├── TASKS.md           ← 任务板（每轮更新）
├── KNOWN-ISSUES.md    ← 已知问题（修一个改一条状态）
├── ENV.md             ← 环境与推送（环境变了才改）
├── LESSONS.md         ← 经验库（有新坑就追加）
├── UPSTREAM.md        ← 上游跟进手册
├── HANDOFF-2026-12-01-ADAPTATIONS.md  ← 本轮四项适配交接（含评审重点）
├── journal/           ← 逐轮日志（只追加，不修改历史）
│   ├── README.md      ← 日志格式与规矩
│   ├── main.md        ← 主对话（协调、评审、跨界修改）
│   ├── upstream.md    ← 上游跟进对话
│   └── bugfix.md      ← Bug 修复对话
├── ARCHITECTURE.md / BUILD.md / PORTING.md / FAQ.md   ← 技术文档
└── assets/            ← 文档配图
```

## 两条底线

1. **没验证的事必须标 ❓。** 写「编译通过」就只写编译通过；真机没跑就不许写「已修复」。
2. **公开仓库不写敏感信息。** 订阅链接、节点、token、私钥、个人绝对路径、设备日志原文，一律不写进本目录。
   真机日志原文留在本机 `logs/`（已被 `.gitignore` 排除），文档里只写结论和判据。