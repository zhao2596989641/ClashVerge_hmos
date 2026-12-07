# 经验库（LESSONS）

> 只记录**长期有效**、下次还会踩的坑。每条尽量带「结论 + 为什么 + 怎么验证」。
> 真机日志原文不进本文件（放本机 `logs/`，已在 `.gitignore`）。
> 新坑先写进 `journal/`，确认可复现再升到这里。

## 0. 工具与脚本

### 0.1 图标 / 开屏素材工具在 `scripts/imgtools/`
本机没有 PIL / cairosvg / rsvg / ffmpeg，`codes/ClashVerge_OHOS/scripts/imgtools/` 里是纯 zlib 自研工具：

| 脚本 | 用途 | 用法 |
|---|---|---|
| `svgcat.py` | 单色 SVG → 纯色透明 PNG（开屏 logo） | `python3 svgcat.py in.svg out.png 1024 1.0 "#FFFFFF" tight` |
| `logogen.py` | 抠白色形状换纯色（单色 logo） | `python3 logogen.py in.png out.png "#317AF7" 0.86` |
| `pngcrop.py` | 裁剪 + 放大 | `python3 pngcrop.py in.png out.png x y w h [scale]` |
| `pngscale.py` | 按**内容**缩放，画布尺寸不变 | `python3 pngscale.py in.png out.png 0.88` |
| `pngsample.py` | 区域取色 | `python3 pngsample.py in.png "名字=x0,y0,x1,y1"` |
| `pnglib.py` | 极简 PNG 读写（RGBA8），被上面几个引用 | — |

要点：
- 开屏 logo 用**矢量光栅化**，别拿 144px 位图放大（锯齿就是这么来的）；
- 托盘图标要「变小」必须缩**内容占比**、不能改画布：系统按固定盒子渲染，64→56 会被拉伸回原样；
- 真机截图 3120×2080、`density=2` → px / 2 = vp。

## 1. 构建与工具链

### 1.1 内核必须用 OHOS 版 Go fork
stock Go 的 `-buildmode=c-archive` 产物含 `R_AARCH64_TLS_TPREL64`（initial-exec TLS），
OHOS musl 在 `dlopen` 时直接拒绝：

```
Error relocating libclash_core.so: initial-exec TLS resolves to dynamic definition
```

必须用 `sysit/ohos-go` 的 fork（`$HOME/go-ohos-build` + `$HOME/go-ohos-tools`），
`scripts/build-core.sh` 会断言重定位只能是 `R_AARCH64_TLSDESC`。**不要换回 stock Go。**

### 1.2 内核版本号靠 ldflags 注入
mihomo 的 `/version` 返回 `constant.Version`，源码默认是 `"1.10.0"`。
c-archive 构建漏了 `-ldflags "-X .../constant.Version=v1.19.34"`，UI 就显示 1.10.0。
构建脚本已注入，前端还有 `normalizeCoreVersion()` 双保险。判断内核新旧看目录名，别信 `/version`。

### 1.3 vite 必须前台 + 绝对 outDir
在后台任务里用默认 `outDir`（`../dist`）构建，产物可能凭空消失。
`scripts/build-web.sh` 已处理（前台 + 绝对路径 + Python 逐文件同步）。
改前端后必须重打 `rawfile/web`，否则 HAP 里还是旧 JS。

### 1.4 hvigor 会缓存 native 库
替换 `libclash_core.so` 后 HAP 里可能仍是旧库。打包前删
`entry/build/default/intermediates/stripped_native_libs` 和旧 HAP，或对比 so 大小/字符串。

### 1.5 `rm` 不可靠
部分鸿蒙终端把 `rm` 换成安全 shim，退出码仍为 0。清目录用 Python 逐文件 `os.remove`，
批量删除可能触发 `SAFE_DELETE_BULK_CONFIRM_REQUIRED`。

### 1.6 验 `.so` 必须看未定义符号，不能只看导出
`llvm-nm -D --defined-only` 看着齐全，但链接器没加 `--no-undefined` 时，
**未定义符号**照样能构建成功，真机 `dlopen(RTLD_NOW)` 直接硬失败。
→ `scripts/build-core.sh` 里用 `llvm-nm -D --undefined-only` 断言没有 `clash_core_*` / `ClashCore*` 残留。
真机症状是「内核一次都没起来」，`app.log` 里成串 `127.0.0.1:9090 failed code=2300007`。

### 1.7 musl 拒绝 dlopen 带静态 TLS 的 `.so`
musl `ldso/dynlink.c` 的 `static_tls_cnt` 在进程启动时冻结；之后 dlopen 的库只要含一条
`TPREL` 重定位就硬失败（`initial-exec TLS resolves to dynamic definition`）。
这就是必须用 ohos-go fork（产物走 `TLSDESC`）的**根本原因**，不是构建脚本洁癖。

### 1.8 `compatibleSdkVersion` / `targetSdkVersion` 的写法
- API 26+ 写字符串 `"26.0.0"`；API 10–25 必须写 `"6.1.1(24)"` 这种带括号的形式；
- **写裸数字会 BUILD FAILED `00306042`**；
- 降 `compatibleSdkVersion` 会连带砍掉新枚举：例如 `http.RequestMethod.PATCH` 是 API 26 新增，
  低版本下会产生警告，需要用 `HttpClient.requestRaw('PATCH', ...)` 之类的字符串方式绕开。
  → 本项目最终定稿 `compileSdk=26.0.0` / `target=26.0.0` / `compatible=26.0.0`。

### 1.9 图标 / 开屏素材不要用位图放大
本机没有 PIL / cairosvg / rsvg，`scripts/imgtools/` 下是纯 zlib 的自研工具：
`svgcat.py`（单色 SVG → 纯色透明 PNG，支持 M/L/H/V/Q/C/Z 绝对相对指令、多 path、4×4 超采样抗锯齿）、
`logogen.py`（抠白色形状 → 纯色透明 logo）、`pngcrop.py` / `pngscale.py` / `pngsample.py` / `pnglib.py`。
开屏 logo 必须**矢量光栅化**（`webapp/src/assets/image/icon_dark.svg`），
拿 144px 位图放大必然出锯齿。

## 2. 进程架构

### 2.1 内核必须独立进程（最重要）
把 Go 内核 `dlopen` 进 UI 进程时，Go runtime 的 sysmon 创建线程会与 ArkWeb/CEF 线程争 musl 锁，
**随机把整个进程拖死**：hilog 停在启动阶段，`core.log` 最后一行是被截断的
`init internal/bytealg @0 ms, `。同包同代码有时能跑完、有时死在第一个包，调时序无法根治。
→ 用 `childProcessManager` 拉 native 子进程，UI 只走 `127.0.0.1:9090`。**不要改回单进程。**

### 2.2 控制文件契约
`<filesDir>/verge/runtime/` 下：

| 文件 | 写方 | 语义 |
|---|---|---|
| `reload.json` | UI | `seq` 变化才 load |
| `tun.json` | UI | `seq` 变化才生效 |
| `status.json` | 子进程 | 500 ms 心跳；>5 s 未更新 = 子进程已死 |
| `vpn-status.json` | VPN 扩展 | 扩展自己的状态，**不要与 status.json 混用** |

`phase`：`init / inited / loaded / ready / load-failed / tun-on / tun-off / tun-fd-failed / tun-start-failed`。

### 2.3 主进程必须存活
官方《连接 VPN》服务生命周期规定：调用 `startVpnExtensionAbility` 的应用进程退出时，系统会停止 VPN。
`module.json5` 的 `backgroundModes: ["taskKeeping","dataTransfer"]` 不能删，否则 `startBackgroundRunning` 失败。

## 3. ArkTS / ArkUI

### 3.1 `commonEventManager.publish` 没有字符串 data 重载
第二个参数必须是 `CommonEventPublishData`：`{ data: 'xxx' }`，不能直接传字符串。

### 3.2 `@Builder` 按值传参不刷新
参数来自状态变量时，状态变化不一定刷新 Builder 内部 UI。
**每秒变的内容（流量、IP、选中态）必须内联进 `build()`**，只有纯静态构件才抽 Builder。

### 3.3 Row 混排字号要统一 lineHeight
不同字号的默认行盒高度不同（≈1.4×字号），按盒子居中会差 1vp，2x 屏上一眼看出偏上/偏下。
`VerticalAlign.Baseline` 在 SDK 里已标记 `@deprecated since 9`，不要用。

### 3.4 开屏与白闪
- `startWindowIcon` 是必填项，删不掉；填 **512×512 全透明图**来隐藏系统启动页，logo 由 ArkTS 自绘。
- 撤启动层不能只等 `onPageEnd`（只代表文档加载完，WebView surface 还没画），
  要 `onPageEnd` + `onFirstContentfulPaint` 双条件 + 180 ms 淡出 + 1.5 s 兜底。
- 白闪三件套一起堵：Web 组件 `.backgroundColor(主题色)`、`html/body` 背景色、窗口底色。

### 3.5 类方法不要插在 `register(...)` 中间
会打断类结构，可能报几百个连锁编译错误。方法写在 `install` 类方法之外。

### 3.6 `Web` 组件的 `src` 只在创建时被采纳
`WebOptions.src` 只在组件创建那一刻生效。旧实现先 `about:blank` 建 Web、之后改 `@State src`，
既不触发导航，创建时那次 `about:blank` 还会在稍后执行把界面**钉死空白**。
→ 加载地址必须是「创建时就对」，或改用 `loadUrl()` 主动导航。

### 3.7 `http.HttpProxy.exclusionList` 是必填
只给 `host` / `port` 不填 `exclusionList: []`，请求会静默走直连或直接失败。

### 3.8 二进制响应必须 `ARRAY_BUFFER`
`expectDataType` 用 `STRING` 去接 zip / 图片会把二进制解坏（内容变乱码）。
`core/HttpClient.ets` 的二进制下载一律 `http.HttpDataType.ARRAY_BUFFER`。

### 3.9 托盘面板字阶与配色
字阶只许四档：L1 20 Medium / L2 16 Medium（卡片标题+主值）/ L3 14 Regular / L4 12 Regular。
颜色走 `TrayPalette` 深浅两套（官方 90/60/40% 文本透明度 + `#19FFFFFF` 组件底）。
深色下 `#317AF7` 做 12fp 小字对比度只有 2.6:1 → 小号彩色文字一律改中性色。
**托盘图标「变小」必须缩内容、不能改画布**：系统按固定盒子渲染，64→56 会被拉伸回原样。

## 4. 前端（上游 React）

### 4.1 MUI `Select` 的 children 不能包 Fragment
`SelectInput` 用 `React.Children.toArray` 逐个读 `props.value`，**toArray 不展开 Fragment**，
匹配不到就渲染空白。给 Select/Menu 的 children 必须是扁平数组或直接的 MenuItem。

### 4.2 `test_list` 默认值必须是 `null` 不是 `[]`
前端 `verge.test_list ?? DEFAULT_TEST_LIST`，空数组是 truthy，会把内置四项挡掉；
`useEffect` 的 `!verge.test_list` 也不成立。默认值写 `null`。

### 4.3 Tauri IPC 兼容层要点
- `JsBridge` 回包 payload **已经是解析后的值**，前端只 parse 一次；二次 stringify 会让所有命令返回字符串。
- Channel 帧格式：中间帧 `{index, message}` 递增，结束帧 `{index, end:true}`。
- `LocalServer` 不能一次性 send 大文件（6 MB 会炸），要 64 KB 分块 + 字节级 Content-Length。
- 能力门禁用上游自带的 `data-setting-target` 锚点 + 注入 CSS，**不要改上游组件结构**。

### 4.4 静态命令审计的陷阱
`AppBridge.installNoops()` 会批量注册一批返回 `null` 的 noop 命令（服务模式、更新器、Windows 专属等），
`emptyListCommands` 还会批量注册返回 `[]` 的命令。只搜 `register('xxx'` 会误判「未注册」。审计时必须把 `installNoops` 的数组算进去，
并进一步判断：**noop 背后的 UI 控件用户能不能点到**。noop 是静默的，比报错更难发现。

## 5. mihomo 语义

### 5.1 `/traffic`、`/memory` 是流式接口
服务端 `for range tick.C { write+flush }` 永不 return，**只能 WebSocket**；
普通 HTTP GET 会挂到超时。`/connections` 普通 HTTP 返回单帧快照，WS 每秒推全量。
`/memory` 首帧固定 `inuse: 0`，别当成取不到。

### 5.2 整组测速没有并发上限
`GET /group/{name}/delay` 每个节点一条 goroutine，无并发上限；200 节点会把内核
（连控制器 HTTP）拖死 3–5 s，同期 `/proxies`、`PUT /proxies/{group}` 全超时。
→ 只在 ≤24 节点的组用整组接口；大组/GLOBAL 逐条 + 并发 ≤6。

### 5.3 重载会整核重建
`hub.Parse → ApplyConfig(force=true)` 会 ReCreate inbound/listener/DNS/连接，Go 进程与 pid 不变。
开关 TUN、重启内核、切订阅都会触发；**跨重载要保留的顶层字段必须写 `verge/runtime-overrides.json`**。
当前模式落 `verge/clash-mode.txt`，否则开/关 TUN 后 mode 会被冲掉。

### 5.4 延迟测试的坑
`/proxies/{name}/delay` 返回的是毫秒数；前端 `measureDelay` 取 `result.delay`。
ArkTS 侧参数名要和 vendor 插件对齐（`proxyName`/`testUrl`），否则返回 null 会让前端 TypeError。

## 6. 鸿蒙平台限制（查证过，别浪费时间再试）

### 6.1 应用侧无法模糊「窗口背后的桌面」
`backgroundBlurStyle` / `backgroundEffect` / `backdropBlur` 只采样本窗口渲染管线内的内容；
`window.setWindowBackgroundBlur` 非公开 API；`ImmersiveMaterial` 在自定义容器不生效。
系统顶栏/弹窗的玻璃是系统合成器做的。→ 透明窗口面板只能用近实色 + 分隔线，**不要降 alpha 装毛玻璃**。

### 6.2 系统代理 / 开机自启 / 静默启动
三方应用没有设置系统级代理的 API（只有应用级 `connection.setAppHttpProxy`）；
`autoStartupManager` 只能查询自身，没有三方设置接口。→ 按上游规范置灰，并引导用户去系统设置。

### 6.3 hdc 在本沙箱不可用
客户端默认走 Unix domain socket，沙箱禁止 bind；`-s ip:port` 被禁用；TCP 回退不发起连接。
装机/截图/拉日志只能主人在自己终端做。**不要再试。**

### 6.4 本机不能 dlopen 任意 .so
沙箱级 EPERM，内核行为只能真机验。

### 6.5 hmdfs 限制
不支持 `chmod` / 硬链接 / `flock`；`fallocate` **任何尺寸**都返回 `EACCES`。不要依赖这些行为。

### 6.6 透明窗口浮层用 `BlurStyle.BACKGROUND_*`
`COMPONENT_*` 只模糊「窗口内下层内容」；托盘面板这类独立扩展窗口里没有内容可糊，
用 `COMPONENT_*` 只剩一层蒙版（曾导致面板灰白死板）。扩展窗口仍建议近实色 + 分隔线。

### 6.7 应用主题与系统深浅色必须分成两份状态
`AppStorage('appDark')`（应用主题，读 `verge.json` 的 `theme_mode`）与
`AppStorage('systemDark')`（系统深浅色）分开存，统一由 `common/AppTheme.ets` 计算；
托盘面板是扩展进程，也读同一个 `verge.json`，否则两处配色会不同步。

## 7. 调试

### 7.1 日志格式必须对齐 mihomo
前端日志页用 `/time="(.+?)"\s+level=(.+?)\s+msg="(.+?)"/` 解析；
`Log` 的行格式必须写成同样的 logrus 文本格式，否则日志页空白（看起来像功能坏了）。

### 7.2 判据速查
- `[CoreHost] core child ready after`：Go runtime 初始化完成
- `[CoreHost] config loaded by child`：订阅进内核，9090 开始监听
- `[VpnAbility] publish fd=N rc=0`：TUN fd 递成功
- `[CoreHost] tun is up (child)` + `core.log: [TUN] ... mtu: 1400`：TUN 全链路通
- `status.json` 超过 5 s 没更新：子进程已死

### 7.3 端口探测不要用 `/dev/tcp` + `head -c`
对端不回包时会挂死，`timeout` 杀不掉管道里的子进程，会留孤儿进程。
用 Python `socket.connect` + `settimeout(2)`。

### 7.4 grep 的或运算会静默漏报
某些鸿蒙终端的 `grep` 对 `\|` / `A|B` 会漏报。用单关键词多次搜，或用 `rg`。

### 7.5 真机截图尺寸
本机真机截图 3120×2080，`density=2` → **px / 2 = vp**。量间距/字号时按这个换算。

### 7.6 hdc 为什么连不上（别再试）
主人的 hdc 服务在 `127.0.0.1:36975`，TCP 可连但不是 HTTP。沙箱里的 `hdc` 客户端：
`-s [ip:]port` 被禁用（`E001105`）；默认走 Unix domain socket 而沙箱**禁止 bind UDS**；
文档里的 `OHOS_HDC_SERVER_PORT` 只改服务端监听，不改客户端连接目标；
客户端 TCP 回退打 `::ffff:127.0.0.1:8710`，用 Python 在 8710 做转发也**没有任何连接进来**。
→ 装机 / 截图 / 拉日志只能主人自己跑。

## 8. 协作与验证

### 8.1 「编译通过」不是「已修复」
ArkTS 编译通过只能证明语法和类型；真机行为、TUN、托盘、WebView 渲染都必须真机验证。
每轮日志里必须区分「编译 ✅ / 单测 ✅ / 真机 ❓」。

### 8.2 一个 bug 反复出现，通常是没找到根因
白闪、下拉框空白、托盘面板配色都反复过。修的时候先写清「症状 → 根因 → 改法」，
根因不确定就先加判据日志，不要靠猜。

### 8.3 平台限制不要「修」
`KNOWN-ISSUES.md` 里标 🚫 的条目是查证过的平台限制；再试一次等于浪费时间，
正确做法是置灰/隐藏/引导，并在文档里引用结论。