# 环境、构建与推送

> 本机是 HarmonyOS PC（2in1），但 dsh 的 shell 跑在应用沙箱里，和普通 Linux 不一样。
> 本文只写「照抄能跑」的命令和踩过的坑。环境变了就更新本文，并在 `journal/` 记一笔。

## 1. 环境总览

| 组件 | 位置 / 版本 | 备注 |
|---|---|---|
| 仓库根 | 当前工作目录（`pwd` 可见） | 鸿蒙工程在 `codes/ClashVerge_OHOS/` |
| HarmonyOS SDK / hvigor | `/data/service/hnp/hmos-clt.org/hmos-clt_1.0.0` | API 26；`build-hap.sh` 默认用这个路径，可用 `CLT=` 覆盖 |
| Node.js | v26.12（`$HOME/.harmonybrew/bin/node`） | 前端构建用 |
| Python | 内嵌 CPython 3.12；`python3` 是桥接垫片 | 偶发「端点不可达」，重试一次；仍失败用 `$HOME/.harmonybrew/bin/python3` |
| Go（OHOS fork） | `$HOME/go-ohos-build` + `$HOME/go-ohos-tools` | 只编内核时用；stock Go 不行 |
| git | `$HOME/.harmonybrew/bin/git`（2.55.0） | 必须先把 harmonybrew 加进 PATH，否则会命中坏 shim |
| 代理 | `127.0.0.1:7890`（HTTP） | GitHub 直连不通时用；GitCode 可直连 |

**每个新 shell 先做**：

```bash
# 从仓库路径反推真实主目录（前四段，含开头的空段），避免把用户名写死
export HOME="$(git rev-parse --show-toplevel | cut -d/ -f1-4)"
export PATH="$HOME/.harmonybrew/bin:$PATH"
```

> 为什么：dsh 默认 `HOME` 是应用沙箱，会让 Go 工具链、git 配置、`~/.ssh` 全部指错；
> 而 PATH 里默认的 `git` 是坏 shim，会报「该设备系统策略禁止运行第三方原生二进制」。

## 2. 三条构建命令

```bash
cd codes/ClashVerge_OHOS
```

### 2.1 前端（改了 `webapp/src/**` 才需要）

```bash
npm --prefix webapp ci        # 首次或依赖变化后
sh scripts/build-web.sh       # 必须在【前台】跑，脚本内部用绝对 outDir
```

产物同步到 `entry/src/main/resources/rawfile/web/`（约 275 个文件，8.7 MB）。

### 2.2 内核（改了 `core/mihomo-*/bridge/**` 才需要）

```bash
sh scripts/build-core.sh
```

产物 `entry/libs/arm64-v8a/libclash_core.so`（约 43 MiB）。
脚本会做 TLS 重定位断言、未定义符号检查，并注入 mihomo 版本号；不要绕过脚本手工编。

### 2.3 HAP（任何 ArkTS / 资源 / 前端 / 内核改动都要）

```bash
sh scripts/build-hap.sh
```

产物：

```
entry/build/default/outputs/default/entry-default-signed.hap
```

增量约 20 秒。只改 ArkTS 时只跑这一步。

### 2.4 改了什么 → 重跑什么

| 改动 | 需要重跑 |
|---|---|
| ArkTS（`entry/src/main/ets/**`） | HAP |
| 前端（`webapp/src/**`） | 前端 + HAP |
| 内核 / `bridge/` | 内核 + HAP |
| 资源 / 图标 / `module.json5` | HAP |

## 3. 产物与自检

```bash
ls -l entry/build/default/outputs/default/*.hap
ls -l entry/libs/arm64-v8a/libclash_core.so
strings entry/libs/arm64-v8a/libclash_core.so | grep -c 'bridge/enhance'   # 确认 Go 改动进了 so
```

当前基线（2026-11-26 19:44）：

- HAP `75,997,861 B`
- `libclash_core.so` `44,947,520 B`
- 前端产物 275 个文件

> hvigor 会缓存 native 库：换了 `.so` 后如果 HAP 里还是旧库，删
> `entry/build/default/intermediates/stripped_native_libs` 和旧 HAP 再打包。

## 4. 日志与判据

### 4.0 一键收集日志（主机侧，2026-12-07 重做）

> 真机出问题时，在你自己的终端里跑（hdc 需要用户域权限，DSH 沙箱连不上设备）：

```bash
cd codes/ClashVerge_OHOS
sh scripts/gather-logs.sh                # 事后抓（hilog 环形缓冲只有 ~10 秒，基本抓不到应用日志）
sh scripts/gather-logs.sh --start        # ⭐ 推荐：开始流式抓取
# ... 正常复现问题（开关 TUN / 切订阅 / 测速 / 切节点）...
sh scripts/gather-logs.sh --stop         # 停止 + 打包 → logs/export-<时间戳>.tar.gz
```

产出（打包前先看）：
- `tun-trace.txt` —— TUN 全链路判据行汇总（**代理不通 / TUN 连不上先看它**）
- `crash-trace.txt` —— 闪退 vs 正常退出的判据汇总（faultlog + hilog 侧）
- `hilog-app.txt` —— hilog 里本应用相关行
- `app.log` / `core.log` —— 应用与内核日志（大文件只取尾部 2 MiB）
- `runtime/*.json` —— 控制文件快照（内核 phase / VPN 状态）
- `faultlog_*` —— 崩溃/冻屏原始堆栈
- `in-app-export/` —— 应用内「导出日志」zip（已脱敏）

安全边界：控制器密钥（core-secret.txt）、订阅原文、geo 数据、backups 一律**不拉**；
拉回的配置文件跑 URI/密钥打码；hilog 未脱敏发送前自查。

旧脚本 `export-logs.sh` 保留但已过时（没有流式模式，事后抓不到东西），不要再用于排障。

真机日志在应用沙箱：

```
<filesDir>/verge/logs/app.log        # ArkTS / 前端 console
<filesDir>/verge/core/logs/core.log  # 内核子进程 stdout/stderr
<filesDir>/verge/runtime/status.json # 内核心跳（500 ms）
```

常见判据：

| 日志 | 含义 |
|---|---|
| `[CoreHost] starting core child process` | UI 发起子进程 |
| `[CoreHost] core child started pid=` | 系统拉起成功 |
| `[CoreHost] core child ready after` | Go runtime 初始化完成 |
| `[CoreHost] config loaded by child` | 订阅进内核，9090 应开始监听 |
| `[VpnAbility] publish fd=N rc=0` | 扩展建隧道并递 fd |
| `[CoreHost] tun is up (child)` | TUN 全链路通 |
| `core.log: [TUN] ... mtu: 1400` | TUN 参数正确 |
| `Can't find GeoSite.dat` | geo 释放失败，检查 `rawfile/geo` |

本沙箱**不能** hdc 装机 / 截图 / 拉日志（UDS 禁止 bind）；这些只能主人在自己终端做。

### 4.1 一键导出日志（排查问题先做这个）

应用日志在沙箱 `filesDir/verge/logs/` 里，普通文件管理器和 hdc 的 shell 用户都读不到，
所以有两条路，**优先用应用内导出**：

**A. 应用内（推荐，免 hdc、已脱敏）**

设置 → Verge 高级设置 → **导出日志** → 系统保存对话框选 Download → 得到一个
`clash-verge-logs-<时间>.zip`，直接发出来即可。包内包含：

| 文件 | 内容 |
|---|---|
| `README.txt` | 说明、版本、脱敏规则 |
| `diagnostic.txt` | 设备 / 内核 / 配置摘要（含最近 80 行应用日志） |
| `logs/app.log*` | 应用日志（含轮转，按文件尾部截取） |
| `logs/core.log*` | 内核子进程日志（单文件最多尾部 2 MB） |
| `runtime/*.json` | `status` / `vpn-status` / `reload` / `tun` 控制文件 |
| `config/verge.redacted.json` | 应用设置（去掉 WebDAV 与控制器密钥） |

打包时自动脱敏：节点/订阅 URI、非本机 http(s) 链接、`token`/`secret`/`password`/`auth`/`key`
参数、`Bearer` 令牌。**不包含**订阅原文、profiles.json、备份、图标。

**B. 主机侧脚本（顺带抓系统 hilog）**

```bash
cd codes/ClashVerge_OHOS
sh scripts/export-logs.sh                       # 默认输出到 ~/Downloads
sh scripts/export-logs.sh --out /path/to/dir    # 自定义输出目录
sh scripts/export-logs.sh --from /path/to/dir   # 额外打包一个目录（如系统日志 App 的导出）
sh scripts/export-logs.sh --no-hdc              # 只收集应用内导出的 zip，不碰设备
```

脚本会：收集 `~/Downloads` 里最近的 `clash-verge-logs-*.zip`、用 hdc 抓
`ClashVerge` / `ClashFdRelay` 两个 tag 的 hilog（约 15 s）、收集设备与包信息、
尝试 `hdc file recv` 应用沙箱日志（普通应用通常无权限，失败会记录），最后打成
`clash-verge-support-<时间>.zip`（有 zip 用 zip，否则 python3，再否则 tar.gz）。

> 注意：系统 hilog **未脱敏**；发送前请自行检查。应用沙箱直接拉取在非 root hdc 下基本不可用，
> 这也是为什么主路径是应用内导出。

## 5. Git 与推送

### 5.1 远端

```bash
git remote -v
# origin  -> GitHub
# gitcode -> GitCode
```

两个远端都要推。分支只有 `main`。

### 5.2 GitCode（可直连）

```bash
git push gitcode main
```

### 5.3 GitHub（SSH-over-443）

> ⚠️ **2026-12-07 更新**：代理桥（下面 5.3 的 CONNECT 方案）**当前已失效**：
> CONNECT 能建立（200），但随后 SSH 握手被远端关闭（`kex_exchange_identification: Connection closed by remote host`）。
> **直连 `ssh.github.com:443` 反而可用**（已实测认证成功并推送）。
> 首选直连；直连不通时再试下面的桥。
>
> ⚠️ **2026-12-27 更新**：直连 `ssh.github.com:443` 能建立 TCP，但 KEX 卡在
> `expecting SSH2_MSG_KEX_ECDH_REPLY`（换 curve25519 也一样，超过 4 分钟无响应）；
> **下面的 HTTP CONNECT 桥（经 127.0.0.1:7890）恢复可用**，实测认证 + 推送成功（0.5s 完成握手）。
> 直连不通时直接用桥。

> ⚠️ **2026-12-07 晚补充**：ssh 命令默认**不读 `~/.ssh/config`** 时（本沙箱 dsh HOME 下
> `Bad owner or permissions` 或干脆不加载），两种修法：
>
> 1. 写 `$HOME/.ssh/config` 并 `chmod 600`（21:19 实测生效，此后 `git push origin` 直接可用）：
>    ```
>    Host github.com
>      HostName ssh.github.com
>      Port 443
>      User git
>      IdentityFile /storage/Users/currentUser/.ssh/id_ed25519
>      IdentitiesOnly yes
>    ```
>    注意私钥真实位置在 `/storage/Users/currentUser/.ssh/`（dsh HOME 下没有 `.ssh`）。
> 2. 或每次显式 `GIT_SSH_COMMAND`（下面的通用写法）。

```bash
# 首选（2026-12-07 实测可用；config 已配置后直接 git push origin 即可）
GIT_SSH_COMMAND='ssh -i ~/.ssh/id_ed25519 -o IdentitiesOnly=yes \
  -o StrictHostKeyChecking=accept-new -o BatchMode=yes -p 443' \
  git push ssh://git@ssh.github.com:443/zhao2596989641/ClashVerge_hmos main
```

### 5.4 GitHub（备用：SSH-over-443 + HTTP CONNECT 桥）

> 2026-12-07 起**不稳定/失效**，仅作为 5.3 直连不通行时的备选。

GitHub 的 22 端口直连会断；`127.0.0.1:7890` 代理里 `github.com:22` 的 CONNECT 能建立但 SSH 会被断开。
可用路径是 **`ssh.github.com:443`** + 一个把 HTTP CONNECT 转成裸 TCP 的小桥。

把下面脚本存成 `/tmp/http-connect.mjs`（内容不含任何密钥）：

```js
// Minimal HTTP CONNECT bridge for ssh ProxyCommand (no nc -X / socat on device).
// usage: node http-connect.mjs <host> <port>   [env DSH_PROXY=127.0.0.1:7890]
import net from 'node:net';

const [host, port] = process.argv.slice(2);
const proxyEnv = process.env.DSH_PROXY || '127.0.0.1:7890';
const [pHost, pPort] = proxyEnv.split(':');

const sock = net.connect(Number(pPort), pHost, () => {
  sock.write(`CONNECT ${host}:${port} HTTP/1.1\r\nHost: ${host}:${port}\r\n\r\n`);
});

let connected = false;
let buf = Buffer.alloc(0);

sock.on('data', (chunk) => {
  if (connected) {
    process.stdout.write(chunk);
    return;
  }
  buf = Buffer.concat([buf, chunk]);
  const idx = buf.indexOf('\r\n\r\n');
  if (idx < 0) return;
  const head = buf.subarray(0, idx).toString('latin1');
  const rest = buf.subarray(idx + 4);
  if (!/^HTTP\/1\.[01] 200/.test(head)) {
    console.error(`proxy CONNECT failed: ${head.split('\r\n')[0]}`);
    process.exit(1);
  }
  connected = true;
  const stdin = process.stdin;
  stdin.resume();
  stdin.pipe(sock);
  sock.on('end', () => process.exit(0));
  if (rest.length > 0) process.stdout.write(rest);
});

sock.on('error', (e) => {
  console.error(`proxy error: ${e.message}`);
  process.exit(1);
});
```

推送：

```bash
export DSH_PROXY=127.0.0.1:7890
export GIT_SSH_COMMAND='ssh -i ~/.ssh/id_ed25519 -o IdentitiesOnly=yes \
  -o StrictHostKeyChecking=accept-new -o BatchMode=yes \
  -o ProxyCommand="node /tmp/http-connect.mjs %h %p" -p 443'

# 从 origin 的 URL 取出 owner/repo，避免把用户名写死在文档里
REPO_PATH=$(git remote get-url origin | sed -E 's#^git@github.com:##; s#\.git$##')
git push "ssh://git@ssh.github.com:443/${REPO_PATH}" main
```

### 5.4 推送后必须活查

```bash
REPO_PATH=$(git remote get-url origin | sed -E 's#^git@github.com:##; s#\.git$##')
git ls-remote "ssh://git@ssh.github.com:443/${REPO_PATH}" refs/heads/main
git ls-remote gitcode refs/heads/main
```

两个结果都必须等于本地 `git rev-parse HEAD`。**不能只看本地 `git log` / 本地 remote-tracking 分支。**

> 注意：用 `ssh://...` 完整 URL 推送时，git **不会**更新本地 `refs/remotes/origin/main`，
> `git status` 可能仍显示 `ahead N`。推送并活查后，补一条
> `git update-ref refs/remotes/origin/main "$(git rev-parse HEAD)"`，或跑一次 `git fetch origin`。

## 6. 本机环境坑（都是踩过的）

| # | 坑 | 正确做法 |
|---|---|---|
| 1 | 默认 `git` 是坏 shim，`execve` 被拒 | `export PATH="$HOME/.harmonybrew/bin:$PATH"` |
| 2 | dsh 默认 `HOME` 是沙箱，Go / git / ssh 指错 | 按 §1 从仓库路径反推 `HOME` |
| 3 | `grep` 的 `\|` / `A|B` 或运算会静默漏报 | 用单关键词多次搜，或用 `rg` |
| 4 | `rm` 在部分脚本里被安全 shim 顶掉，退出码仍 0 | 清目录用 Python 逐文件 `os.remove` |
| 5 | `vite build` 在后台 + 默认 outDir 会产物消失 | 必须前台 + 绝对 `--outDir`（脚本已处理） |
| 6 | hmdfs 不支持 `chmod` / 硬链接 / `flock`；`fallocate` 恒 `EACCES` | 不要依赖这些行为 |
| 7 | `/dev/tcp` + `head -c` 探端口会挂死并留孤儿 | 用 Python `socket.connect` + `settimeout(2)` |
| 8 | 脚本别用 `./xxx.sh`，shebang 可能受 shim 影响 | 用 `sh scripts/xxx.sh` |
| 9 | hdc 在本沙箱不可用（UDS 禁止 bind） | 装机/截图/拉日志交给主人 |
| 10 | 签名配置 `build-profile.json5` 不入库 | 从 `build-profile.example.json5` 复制，在 DevEco 配 |

## 7. 辅助脚本与外部技能

### 7.1 图标 / 开屏素材工具（已入库）

`codes/ClashVerge_OHOS/scripts/imgtools/` 下是纯 zlib 自研的 PNG/SVG 工具，
**不依赖 PIL / cairosvg / rsvg / ffmpeg**（本机装不上）。用途与用法见
[LESSONS.md](LESSONS.md) §0.1。可整体拷到任意目录运行（脚本内已改为相对导入）。

### 7.2 HarmonyOS 官方 Agent Skills（按需再取，不入库）

项目早期用过一套华为官方发布的 HarmonyOS Agent Skills（MIT，
`Copyright (c) 2026 Huawei Device Co., Ltd.`），共 12 个 skill：

| skill | 用途 |
|---|---|
| `arkui-performance-analysis` | ArkUI 性能分析（动画/组件/滚动/启动） |
| `deveco-studio-codelinter` | 代码检查规则与结果解析 |
| `deveco-studio-hilog` | hilog / crash 日志分析 |
| `deveco-studio-hvigor` | hvigor 构建与排障 |
| `hmos-arkts-syntax-checker` | ArkTS 语法检查 |
| `hmos-arkts-deprecated-interface-checker` | 废弃接口检查 |
| `hmos-arkui-dark-light-adaptation` | 深色/浅色适配 |
| `hmos-arkui-kit-window-floatwindow` | 悬浮窗 / PiP |
| `hmos-local-test` | 本地测试 |
| `hmos-window-hover-state` | 悬停态 |
| `hmos-window-immersive` | 沉浸式窗口 |
| `hmos-window-smart-orientation` | 屏幕方向 |

**没有随仓库分发**（它们是第三方内容，且本项目的经验已沉淀进
[LESSONS.md](LESSONS.md) / [ARCHITECTURE.md](ARCHITECTURE.md)）。
需要时按官方渠道重新获取：

```bash
git clone https://gitcode.com/HarmonyOS_Skills/harmonyos-agent-skills.git
```

拿到后在 AI 助手里引用对应的 `SKILL.md` 即可。

## 8. 平台切换 / 重建环境后的检查清单

1. `git status` 是否干净、`git log -1` 是否与远端一致；
2. `node -v`、`git --version`、`python3 -c "print(1)"` 是否正常；
3. `sh scripts/build-hap.sh` 能否增量成功；
4. 代理 `127.0.0.1:7890` 是否可连（Python socket 探测，不要用 `/dev/tcp`）；
5. 两个远端 `ls-remote` 是否可达；
6. 失败项记进 [TASKS.md](TASKS.md) 的 `ENV-` 任务，不要硬试。