#!/bin/sh
# gather-logs.sh — 一键导出 Clash Verge for HarmonyOS 真机诊断日志
#
# ═══════════════════════════════════════════════════════════════════════════════
# 为什么必须在你自己的系统终端里跑：
#   hdc 需要用户域/USB 权限，DSH 沙箱里连不上设备。本脚本只给你在自己的终端里
#   执行，agent 不代跑 hdc。
#
# 用法（cd 到 codes/ClashVerge_OHOS）：
#   sh scripts/gather-logs.sh                       # 事后抓 → logs/export-<时间戳>/
#   sh scripts/gather-logs.sh /path/to/out          # 指定输出目录
#   sh scripts/gather-logs.sh --from DIR            # 额外打包一个目录（如系统「日志」App 导出）
#   sh scripts/gather-logs.sh --keep-in-app         # 连应用内导出的 zip 一起打包
#   TAIL=60000 sh scripts/gather-logs.sh            # devecocli 多拉些 hilog（默认 40000 行）
#   CORE_TAIL=4194304 sh scripts/gather-logs.sh     # core.log 尾部字节上限（默认 2 MiB）
#   HDC=/path/to/hdc sh scripts/gather-logs.sh      # 显式指定 hdc（显式值不会被静默替换）
#
# ⭐ 要看一整段使用会话，必须用流式模式（hilog 环形缓冲只有 ~1MB ≈ 10 秒，
#    事后 `hilog -x` 基本抓不到应用日志——2026-12-01 的导出里应用日志只有零星几行）：
#   sh scripts/gather-logs.sh --start               # 开始后台流式抓
#   ... 正常使用 Clash Verge（冷启动 / 开关 TUN / 切订阅 / 测速 / 切节点…）...
#   sh scripts/gather-logs.sh --stop                # 停止 + 打包
#
# 采集内容：
#   1) hilog：hilog-full.txt（原始全量）+ hilog-app.txt（只留本应用相关行，先看这个）
#      + 可选 hilog-clashverge.txt（devecocli 按 bundle 过滤）
#   2) 应用内导出的日志 zip（在 ~/Downloads 或 --keep-in-app 指定；全部已脱敏）
#   3) 应用沙箱数据（有权限时）：app.log / core.log（大文件只取尾部）、
#      runtime 控制文件（status / vpn-status / reload / tun）、
#      profiles.json、clash-config.json、selected-nodes.json、proxy-chain.json、
#      dns_active / dns_config.yaml、backup-state.json、目录清单
#   4) 崩溃/冻屏取证：/data/log/faultlog 下本应用的 jscrash / cppcrash / appfreeze，
#      外加 crash-trace.txt（hilog 侧退出码/信号汇总，判闪退还是正常退出先看它）
#   5) TUN 取证：tun-trace.txt（TUN 全链路判据行，见 docs/ENV.md §4）
#   6) 设备信息、包信息、进程表、主机侧构建标识（HAP 大小 / md5）
#
# 安全边界（重要）：
#   · 沙箱内的 profiles.json / clash-config.json / selected-nodes.json 只含节点**名字**，
#     不含订阅链接与凭据；core-secret.txt（控制器密钥）与订阅原文一律**不拉**。
#   · 若沙箱可读，脚本仍会对拉回的文本跑一遍 URI 打码（双保险）。
#   · hilog 未脱敏，发送前请自行检查。
#   · 拉文件前先 `test -f`，失败细节写进 _hdc-errors.txt（只靠 [skip] 分不清没权限/路径错）。
#   · 每次拉取先删本地旧文件 —— hdc 失败时旧文件会被误当成"刚拉下来的"。
#   · 脚本**不用 `set -e`**：单文件拉取失败不能把整段导出截断。
# ═══════════════════════════════════════════════════════════════════════════════

BUNDLE=com.lyldeer.clashverge
PROJECT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MODE=once
FROM_DIR=""
KEEP_IN_APP=0

usage() {
  sed -n '2,42p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
}

while [ $# -gt 0 ]; do
  case "$1" in
    --start) MODE=start; shift ;;
    --stop) MODE=stop; shift ;;
    --from) FROM_DIR="$2"; shift 2 ;;
    --keep-in-app) KEEP_IN_APP=1; shift ;;
    -h|--help) usage ;;
    -*) echo "!! 未知参数：$1（-h 看用法）" >&2; exit 2 ;;
    *) OUT=$1; shift ;;
  esac
done

OUT=${OUT:-"$PROJECT/logs/export-$(date +%Y%m%d-%H%M%S)"}
TAIL=${TAIL:-40000}
CORE_TAIL=${CORE_TAIL:-2097152}          # core.log 尾部上限：2 MiB
APP_TAIL=${APP_TAIL:-2097152}            # app.log 尾部上限：2 MiB
LIVE_DIR="$PROJECT/logs/.live"
LOG_TAGS="ClashVerge ClashFdRelay"

# ── hdc 定位 ─────────────────────────────────────────────────────────────────
# 【显式指定必须被尊重】主人写 HDC=/wrong/path 时若被静默换掉，会掩盖"指定的不对"。
HDC_EXPLICIT=0
if [ -n "${HDC:-}" ]; then HDC_EXPLICIT=1; fi
if [ "$HDC_EXPLICIT" = 0 ]; then
  HDC=$(command -v hdc 2>/dev/null || true)
  if [ -z "$HDC" ] || [ ! -x "$HDC" ]; then
    for c in "$HOME/.harmonybrew/bin/hdc" \
             /data/service/hnp/hmos-clt.org/hmos-clt_1.0.0/sdk/default/openharmony/toolchains/hdc; do
      if [ -x "$c" ]; then HDC=$c; break; fi
    done
  fi
fi
if [ -z "${HDC:-}" ] || [ ! -x "$HDC" ]; then
  echo "!! 找不到 hdc${HDC_EXPLICIT:+（你显式指定的 $HDC 不可执行）}。请显式指定：" >&2
  echo "   HDC=<命令行工具>/sdk/default/openharmony/toolchains/hdc sh scripts/gather-logs.sh" >&2
  echo "   （没有 hdc 也能用：--from <应用内导出 zip 所在目录> 只打包现成材料）" >&2
  NO_HDC=1
fi

# ── 流式模式：--start ────────────────────────────────────────────────────────
if [ "$MODE" = start ]; then
  if [ -n "${NO_HDC:-}" ]; then echo "!! 没有 hdc，流式抓取不可用" >&2; exit 2; fi
  mkdir -p "$LIVE_DIR" || exit 2
  if [ -f "$LIVE_DIR/pid" ] && kill -0 "$(cat "$LIVE_DIR/pid")" 2>/dev/null; then
    echo "!! 已经在抓取中（PID $(cat "$LIVE_DIR/pid")）。结束请先跑： sh scripts/gather-logs.sh --stop" >&2
    exit 1
  fi
  : >"$LIVE_DIR/hilog-live.txt"
  # setsid：脱离当前终端会话，关掉终端也不断（没有 setsid 就用 nohup 兜底）
  if command -v setsid >/dev/null 2>&1; then
    setsid nohup "$HDC" shell "hilog" >>"$LIVE_DIR/hilog-live.txt" 2>&1 &
  else
    nohup "$HDC" shell "hilog" >>"$LIVE_DIR/hilog-live.txt" 2>&1 &
  fi
  echo $! >"$LIVE_DIR/pid"
  date '+%Y-%m-%d %H:%M:%S %z' >"$LIVE_DIR/started"
  echo "✅ 已开始流式抓取（PID $(cat "$LIVE_DIR/pid")）"
  echo "   设备日志 -> $LIVE_DIR/hilog-live.txt"
  echo "   现在去复现问题；结束后跑： sh scripts/gather-logs.sh --stop"
  echo "   ⚠ 顺手记录：当时 TUN 开/关、哪个订阅、什么操作序列（排障时这些和日志同样重要）。"
  exit 0
fi

# ── 流式模式：--stop ─────────────────────────────────────────────────────────
SKIP_HILOG=0
if [ "$MODE" = stop ]; then
  if [ -f "$LIVE_DIR/pid" ]; then
    LPID=$(cat "$LIVE_DIR/pid")
    kill "$LPID" 2>/dev/null || true
    for _i in 1 2 3 4 5; do kill -0 "$LPID" 2>/dev/null || break; sleep 1; done
    kill -9 "$LPID" 2>/dev/null || true
    rm -f "$LIVE_DIR/pid"
    echo "== 已停止流式抓取（PID $LPID） =="
  else
    echo "!! 没找到正在进行的抓取（$LIVE_DIR/pid 不存在），回退到事后抓取" >&2
  fi
fi

mkdir -p "$OUT" || exit 2
: >"$OUT/_hdc-errors.txt"
PULL_OK=0
PULL_FAIL=0

say() { echo ""; echo "== $* =="; }
note_err() {
  printf -- '--- %s\n%s\n' "$1" "${2:-（无输出）}" >>"$OUT/_hdc-errors.txt"
}
is_shell_error() {
  # 设备端 shell 的报错会被并入 stdout，不能当文件内容
  head -c 400 "$1" 2>/dev/null | grep -qiE 'No such file|Permission denied|not found|^/bin/sh:|cannot open|Operation not permitted'
}

if [ "$MODE" = stop ] && [ -s "$LIVE_DIR/hilog-live.txt" ]; then
  cp "$LIVE_DIR/hilog-live.txt" "$OUT/hilog-full.txt"
  echo "   [live] 流式 hilog $(wc -l <"$OUT/hilog-full.txt") 行 -> hilog-full.txt"
  PULL_OK=$((PULL_OK + 1))
  SKIP_HILOG=1
fi

# ── 设备在不在 ───────────────────────────────────────────────────────────────
if [ -z "${NO_HDC:-}" ]; then
  say "设备"
  "$HDC" list targets 2>/dev/null | sed -n '1,5p' | tee "$OUT/devices.txt" >/dev/null
  "$HDC" list targets 2>/dev/null >"$OUT/devices.txt" 2>&1 || true
  DEVICE_COUNT=$("$HDC" list targets 2>/dev/null | grep -c . || true)
  if [ "${DEVICE_COUNT:-0}" = 0 ]; then
    echo "!! hdc 没有发现设备：请确认设备已连接、调试授权已开。" >&2
    # hdc 在受限环境下会 rc=0 但零输出地"假成功"（本沙箱实测）：
    # 每条命令 3s 假往返，几十个文件能把脚本拖到几分钟。设备列表为空时
    # 直接关掉设备侧采集，只打包应用内导出 zip / --from 材料。
    NO_HDC=1
    echo "   本机 hdc 无设备响应（rc=0 零输出的假成功模式），跳过全部设备侧采集。" >&2
  fi
fi

# ── hilog ────────────────────────────────────────────────────────────────────
if [ -z "${NO_HDC:-}" ]; then
  say "hilog"
  if [ "$SKIP_HILOG" = 1 ]; then
    echo "   跳过事后 dump（已用 --start/--stop 的流式日志）"
  else
    echo "   抓全量 hdc shell hilog -x"
    if "$HDC" shell "hilog -x" >"$OUT/hilog-full.txt" 2>"$OUT/hilog.err"; then
      [ -s "$OUT/hilog-full.txt" ] && echo "   [ok] hilog-full.txt（$(wc -l <"$OUT/hilog-full.txt") 行）"
    fi
    # devecocli：按 bundle 过滤 + level D。退化了也没关系，hilog-full 是安全网。
    NODE=$(command -v node 2>/dev/null || true)
    if [ -z "$NODE" ] && [ -x "$HOME/.harmonybrew/bin/node" ]; then NODE="$HOME/.harmonybrew/bin/node"; fi
    if [ -z "$NODE" ] && [ -x /data/service/hnp/hmos-clt.org/hmos-clt_1.0.0/node/bin/node ]; then
      NODE=/data/service/hnp/hmos-clt.org/hmos-clt_1.0.0/node/bin/node
    fi
    CLI=${DEVECO_CLI:-"$HOME/.harmonybrew/lib/node_modules/@deveco/deveco-code/node_modules/@deveco/deveco-cli/cli.js"}
    if [ -n "$NODE" ] && [ -f "$CLI" ]; then
      echo "   devecocli log --bundle-name $BUNDLE --level D --tail $TAIL"
      if "$NODE" "$CLI" log --bundle-name "$BUNDLE" --level D --tail "$TAIL" \
          >"$OUT/hilog-clashverge.txt" 2>>"$OUT/hilog.err" && [ -s "$OUT/hilog-clashverge.txt" ]; then
        echo "   [ok] hilog-clashverge.txt（$(wc -l <"$OUT/hilog-clashverge.txt") 行）"
      else
        rm -f "$OUT/hilog-clashverge.txt"
        echo "   [skip] devecocli 没拿到（不致命，hilog-full.txt 兜底）"
      fi
    else
      echo "   [info] 没找到 node/devecocli，只靠 hilog-full.txt"
    fi
  fi

  # 应用相关行单独抽一份：全量 hilog 里绝大多数是系统噪音，排查先看这个
  if [ -s "$OUT/hilog-full.txt" ]; then
    grep -iE 'ClashVerge|ClashFdRelay|com\.lyldeer\.clashverge|clashverge' \
      "$OUT/hilog-full.txt" >"$OUT/hilog-app.txt" 2>/dev/null || true
    if [ -s "$OUT/hilog-app.txt" ]; then
      echo "   [ok] hilog-app.txt（应用相关 $(wc -l <"$OUT/hilog-app.txt") 行）"
    else
      echo "   [warn] hilog-app.txt 为空：这段窗口里应用没打日志（或已被缓冲冲掉）——"
      echo "          下次用 --start 流式抓。"
    fi
  fi
fi

# ── 定位应用沙箱数据根 ──────────────────────────────────────────────────────
# App 视角 /data/storage/el2/base → hdc 视角 /data/app/el2/100/base/<bundle>
# 【教训×2】
#  1) `test -d` 目录存在不代表可读；以"该候选下真有 verge/logs/app.log"为准。
#  2) 本机 hdc（沙箱/UDS 受限时）会**rc=0 但零输出**地假成功 → 探针不能只看
#     退出码，必须要求命令有真实输出。否则后面每个文件的 probe/recv/cat 全是
#     无效往返，一个文件 14s、几十个文件能把脚本拖到被 timeout 杀掉。
# 用 `echo PROBE_OK` 的输出做探针：能回显才算真的连通。
probe_remote() {  # probe_remote <远端文件> → 0=真的可读
  [ -n "${HDC:-}" ] || return 1
  OUTP=$("$HDC" shell "test -f $1 && echo PROBE_OK" 2>/dev/null | tr -d '\r' | head -1)
  [ "$OUTP" = "PROBE_OK" ]
}
if [ -z "${NO_HDC:-}" ]; then
  say "应用沙箱数据"
  for candidate in \
    /data/app/el2/100/base/$BUNDLE/haps/entry/files \
    /data/app/el2/0/base/$BUNDLE/haps/entry/files ; do
    if probe_remote "$candidate/verge/logs/app.log"; then
      ROOT="$candidate"
      SAND_OK=1
      echo "   [sandbox] 可读：$ROOT"
      break
    fi
  done
  if [ "$SAND_OK" = 0 ]; then
    echo "   [info] 沙箱日志读不到（普通应用通常无权限，或 hdc 假成功）——主路径是应用内「导出日志」zip。"
  fi
fi

# ── 拉取原语 ─────────────────────────────────────────────────────────────────
# pull <远端> <本地名>：删旧 → test -f → file recv → cat 兜底 → 校验不是 shell 报错
pull() {
  remote=$1; name=$2
  rm -f "$OUT/$name" "$OUT/.probe.tmp"
  # 探针要求真实回显：本机 hdc 会 rc=0 但零输出地假成功（不校验会白白往返 14s/文件）
  if ! probe_remote "$remote"; then
    note_err "$name:test" "probe_remote 未通过（不存在 / 无权限 / hdc 假成功）"
    echo "   [skip] $name（设备上不存在 / 无权限 / hdc 不通）"
    PULL_FAIL=$((PULL_FAIL + 1))
    return 1
  fi
  if "$HDC" file recv "$remote" "$OUT/$name" >"$OUT/.probe.tmp" 2>&1 && [ -s "$OUT/$name" ]; then
    rm -f "$OUT/.probe.tmp"
    echo "   [ok]   $name"
    PULL_OK=$((PULL_OK + 1))
    return 0
  fi
  note_err "$name:file-recv" "$(head -3 "$OUT/.probe.tmp" 2>/dev/null)"
  if "$HDC" shell "cat $remote" >"$OUT/$name" 2>"$OUT/.probe.tmp" && [ -s "$OUT/$name" ]; then
    if is_shell_error "$OUT/$name"; then
      note_err "$name:cat" "$(head -2 "$OUT/$name" 2>/dev/null)"
      rm -f "$OUT/$name"
      echo "   [skip] $name（cat 只拿回 shell 报错）"
      PULL_FAIL=$((PULL_FAIL + 1))
      return 1
    fi
    rm -f "$OUT/.probe.tmp"
    echo "   [cat]  $name"
    PULL_OK=$((PULL_OK + 1))
    return 0
  fi
  note_err "$name:cat" "$(head -3 "$OUT/.probe.tmp" 2>/dev/null)"
  rm -f "$OUT/.probe.tmp" "$OUT/$name"
  echo "   [skip] $name"
  PULL_FAIL=$((PULL_FAIL + 1))
  return 1
}

# pull_tail <远端> <本地名> <字节上限>：大文件只取尾部
pull_tail() {
  remote=$1; name=$2; bytes=$3
  rm -f "$OUT/$name"
  if ! probe_remote "$remote"; then
    echo "   [skip] $name（设备上不存在 / 无权限 / hdc 不通）"
    PULL_FAIL=$((PULL_FAIL + 1))
    return 1
  fi
  SIZE=$("$HDC" shell "stat -c %s $remote 2>/dev/null" 2>/dev/null | tr -d '\r' \
          | sed -n 's/^\([0-9][0-9]*\)$/\1/p' | head -1)
  case "$SIZE" in ''|*[!0-9]*) SIZE=0 ;; esac
  if [ "$SIZE" -gt "$bytes" ]; then
    if "$HDC" shell "tail -c $bytes $remote" >"$OUT/$name" 2>"$OUT/.probe.tmp" && [ -s "$OUT/$name" ] \
       && ! is_shell_error "$OUT/$name"; then
      rm -f "$OUT/.probe.tmp"
      echo "   [tail] $name（$SIZE B → 最后 $bytes B）"
      PULL_OK=$((PULL_OK + 1))
      return 0
    fi
    rm -f "$OUT/$name" "$OUT/.probe.tmp"
  fi
  pull "$remote" "$name"
}

# 脱敏：订阅/节点 URI 与密钥打码（结构保留）
redact_stream() {
  sed -E \
    -e 's#(ss|ssr|vmess|vless|trojan|hysteria2?|tuic|anytls|socks5?|http)://[^"'"'"' 　,)}\]]*#<redacted-uri>#g' \
    -e 's/("(webdav_password|webdav_username|external_controller_secret|secret|token|password|cookie)"[[:space:]]*:[[:space:]]*")[^"]*"/\1<redacted>"/g'
}

# pull_redacted <远端> <本地名>：取回后打码
pull_redacted() {
  remote=$1; name=$2
  if pull "$remote" "$name" && [ -s "$OUT/$name" ]; then
    if redact_stream <"$OUT/$name" >"$OUT/.redacted.tmp" && [ -s "$OUT/.redacted.tmp" ]; then
      mv "$OUT/.redacted.tmp" "$OUT/$name"
      echo "          ↳ 已脱敏（URI / 密钥）"
    else
      rm -f "$OUT/.redacted.tmp"
    fi
    return 0
  fi
  return 1
}

# ── 应用日志（大文件只取尾部）────────────────────────────────────────────────
if [ "$SAND_OK" = 1 ]; then
  say "应用日志（沙箱）"
  pull_tail "$ROOT/verge/logs/app.log" "app.log" "$APP_TAIL" || true
  for n in 1 2 3; do
    pull "$ROOT/verge/logs/app.log.$n" "app.log.$n" || true
  done
  pull_tail "$ROOT/verge/core/logs/core.log" "core.log" "$CORE_TAIL" || true

  # ── 运行时控制文件（排障核心：内核.phase / VPN 扩展状态 / 下发了什么）──────
  say "运行时控制文件"
  for f in status.json vpn-status.json reload.json tun.json; do
    pull "$ROOT/verge/runtime/$f" "$f" || true
  done

  # ── 配置与状态（无凭据；仍跑一遍脱敏双保险）─────────────────────────────────
  say "配置与状态（脱敏）"
  pull_redacted "$ROOT/verge/profiles.json" "profiles.redacted.json" || true
  pull_redacted "$ROOT/verge/clash-config.json" "clash-config.redacted.json" || true
  pull "$ROOT/verge/selected-nodes.json" "selected-nodes.json" || true
  pull "$ROOT/verge/proxy-chain.json" "proxy-chain.json" || true
  pull "$ROOT/verge/clash-mode.txt" "clash-mode.txt" || true
  pull "$ROOT/verge/dns_active" "dns_active.txt" || true
  pull "$ROOT/verge/dns_config.yaml" "dns_config.yaml" || true
  pull "$ROOT/verge/backup-state.json" "backup-state.json" || true
  pull "$ROOT/verge/enhance.json" "enhance.json" || true
  # ⚠️ 故意不拉：core-secret.txt（控制器密钥）、verge/profiles/*（订阅原文）、
  #             verge/core/geo*（12 MB geo 数据）、backups/（整份备份）

  # ── 目录清单（能看到还有哪些文件、多大）─────────────────────────────────────
  say "目录清单"
  {
    echo "## $ROOT/verge"
    "$HDC" shell "ls -la $ROOT/verge 2>/dev/null" 2>&1 | tr -d '\r' || true
    echo
    echo "## $ROOT/verge/logs"
    "$HDC" shell "ls -la $ROOT/verge/logs 2>/dev/null" 2>&1 | tr -d '\r' || true
    echo
    echo "## $ROOT/verge/runtime"
    "$HDC" shell "ls -la $ROOT/verge/runtime 2>/dev/null" 2>&1 | tr -d '\r' || true
    echo
    echo "## $ROOT/verge/core/logs"
    "$HDC" shell "ls -la $ROOT/verge/core/logs 2>/dev/null" 2>&1 | tr -d '\r' || true
  } >"$OUT/manifest.txt" 2>&1 || true
  echo "   [ok] manifest.txt"

  {
    echo "## 内核子进程（mihomo）与应用进程"
    "$HDC" shell "ps -A 2>/dev/null | grep -iE 'clashverge|mihomo|clash'" 2>&1 | tr -d '\r' || true
  } >"$OUT/processes.txt" 2>&1 || true
  echo "   [ok] processes.txt"
fi

# ── TUN 取证：把 TUN 全链路判据抽成一份小文件 ────────────────────────────────
# 判据表见 docs/ENV.md §4：publish fd → tun is up → mtu 1400 → config loaded
TUN_TRACE="$OUT/tun-trace.txt"
if [ -s "$OUT/hilog-full.txt" ] || [ -s "$OUT/app.log" ]; then
  : >"$TUN_TRACE"
  {
    echo "### 采集时间：$(date '+%Y-%m-%d %H:%M:%S %z')"
    echo
    echo "## 0) TUN 判据速查（对照 docs/ENV.md §4）"
    echo "  [VpnAbility] publish fd=N rc=0   ← 扩展建隧道并递 fd"
    echo "  [CoreHost] tun is up (child)    ← TUN 全链路通"
    echo "  core.log: [TUN] ... mtu: 1400   ← TUN 参数正确"
    echo "  [CoreHost] config loaded by child ← 订阅进内核，9090 开始监听"
    echo
    for f in "$OUT/hilog-full.txt" "$OUT/hilog-app.txt" "$OUT/hilog-clashverge.txt" "$OUT/app.log"; do
      [ -s "$f" ] || continue
      echo "## $(basename "$f") 里的 TUN / 内核相关行"
      grep -iE 'publish fd|tun is up|mtu|config loaded|core child|load-failed|tun-fd-failed|tun-start-failed|reload|VpnAbility|TunController|CoreHost|CoreFd' \
        "$f" 2>/dev/null | tail -200 || true
      echo
    done
    if [ -s "$OUT/status.json" ]; then
      echo "## runtime/status.json（内核心跳快照）"
      cat "$OUT/status.json"
      echo
    fi
    if [ -s "$OUT/vpn-status.json" ]; then
      echo "## runtime/vpn-status.json（VPN 扩展状态）"
      cat "$OUT/vpn-status.json"
    fi
  } >>"$TUN_TRACE" 2>&1
  [ -s "$TUN_TRACE" ] && echo "   [ok] tun-trace.txt（排查 TUN/代理不通先看它）"
fi

# ── 崩溃/冻屏取证（faultlog）─────────────────────────────────────────────────
# hilog 只是实时流水，进程被 kill/信号打死通常不留痕；死因在 /data/log/faultlog/。
# 文件名不一定是包名：cppcrash-<pid>-<ts>.json / jscrash-<包名>-<ts>.log / appfreeze-<包名>-<ts>.log
# 两段式判定：① 名字带包名直接收；② 否则取 pid，确认进程已消失或 hilog 里见过该 pid 才收。
say "崩溃/冻屏取证（faultlog）"
FAULT_DIRS="/data/log/faultlog/faultlogger /data/log/faultlog/temp /data/log/faultlog"
FAULT_FOUND=0
if [ -z "${NO_HDC:-}" ]; then
  for d in $FAULT_DIRS; do
    NAMES=$("$HDC" shell "ls -1t $d 2>/dev/null | head -40" 2>/dev/null | tr -d '\r' || true)
    [ -n "$NAMES" ] || continue
    for n in $NAMES; do
      KEEP=0
      case "$n" in
        *com.lyldeer.clashverge*) KEEP=1 ;;
        cppcrash-*|jscrash-*|appfreeze-*|*.dmp)
          FPID=$(printf '%s' "$n" | sed -n 's/^[a-z]*-\{0,1\}\([0-9][0-9]*\).*/\1/p')
          if [ -n "$FPID" ]; then
            # proc 消失判定同样要求真实回显（hdc 假成功时 rc=0 但无输出 → 视为"消失"）
            POUT=$("$HDC" shell "test -d /proc/$FPID && echo ALIVE" 2>/dev/null | tr -d '\r' | head -1)
            [ "$POUT" != "ALIVE" ] && KEEP=1
            if [ "$KEEP" = 0 ] && grep -q " $FPID " "$OUT/hilog-full.txt" 2>/dev/null; then KEEP=1; fi
          fi
          ;;
      esac
      [ "$KEEP" = 1 ] || continue
      pull "$d/$n" "faultlog_$(echo "$d" | tr '/' '_')_$n" || true
      FAULT_FOUND=$((FAULT_FOUND + 1))
    done
  done
  {
    echo "## /data/log/faultlog 目录清单"
    for d in $FAULT_DIRS; do
      echo "### $d"
      "$HDC" shell "ls -lat $d 2>/dev/null | head -20" 2>&1 | tr -d '\r' || true
      echo
    done
  } >"$OUT/faultlog-manifest.txt" 2>&1 || true
  if [ "$FAULT_FOUND" = 0 ]; then
    echo "   [info] 没采到本应用 faultlog 条目（看 faultlog-manifest.txt 判断是'没崩过'还是'读不到目录'）"
  else
    echo "   [ok] faultlog 条目 $FAULT_FOUND 个"
  fi
fi

# ── 崩溃/冻屏线索汇总（hilog 侧）─────────────────────────────────────────────
CRASH_TRACE="$OUT/crash-trace.txt"
if [ -s "$OUT/hilog-full.txt" ]; then
  {
    echo "### 采集时间：$(date '+%Y-%m-%d %H:%M:%S %z')"
    echo
    echo "## 0) 结论速览（先看这一段）"
    num() { printf '%s' "${1:-}" | tr -cd '0-9'; }
    CPPCRASH=$(num "$(grep -icE 'reason=Cpp Crash|cppcrash-' "$OUT/hilog-full.txt" 2>/dev/null)")
    JSCRASH=$(num "$(grep -icE 'jscrash-' "$OUT/hilog-full.txt" 2>/dev/null)")
    APPFREEZE=$(num "$(grep -icE 'appfreeze-' "$OUT/hilog-full.txt" 2>/dev/null)")
    CPPCRASH=${CPPCRASH:-0}; JSCRASH=${JSCRASH:-0}; APPFREEZE=${APPFREEZE:-0}
    [ "${CPPCRASH:-0}" -gt 0 ] && echo "!! CppCrash 事件 $CPPCRASH 条（见 faultlog 条目里的堆栈）"
    [ "${JSCRASH:-0}" -gt 0 ] && echo "!! JSCrash 事件 $JSCRASH 条"
    [ "${APPFREEZE:-0}" -gt 0 ] && echo "!! AppFreeze（冻屏）事件 $APPFREEZE 条"
    # Go 内核子进程 panic 的痕迹（stdout 重定向进 core.log，但 hilog 可能也有）
    if grep -qiE 'panic:|runtime error|SIGSEGV' "$OUT/hilog-full.txt" 2>/dev/null; then
      echo "!! hilog 里发现 panic / runtime error 痕迹（见下方明细）"
    fi
    [ "${CPPCRASH:-0}" -eq 0 ] && [ "${JSCRASH:-0}" -eq 0 ] && [ "${APPFREEZE:-0}" -eq 0 ] \
      && echo "（未发现崩溃/冻屏迹象）"
    echo
    echo "## 1) 进程退出 / 被杀（exit code：0=正常，非 0=异常）"
    grep -iE 'appspawn.*(com\.lyldeer\.clashverge|clashverge).*(exit with code|signal)' "$OUT/hilog-full.txt" 2>/dev/null | tail -20 \
      || echo "（没找到 appspawn 退出记录）"
    echo
    echo "## 2) PROCESS_KILL / PROCESS_CRASH / 崩溃相关 hisysevent"
    grep -iE 'PROCESS_KILL|PROCESS_CRASH|APP_CRASH|APP_FREEZE|JSCRASH|CPPCRASH|AppRecovery' "$OUT/hilog-full.txt" 2>/dev/null \
      | grep -iE 'clashverge|lyldeer' | tail -20 || echo "（没有本应用的 kill/crash 事件）"
    echo
    echo "## 3) 崩溃/冻屏关键字"
    grep -inE 'jscrash|cppcrash|appfreeze|faultlog|Fault thread|Reason:Signal|Reason:Error|Stacktrace|SIGSEGV|SIGABRT|panic:|runtime error' "$OUT/hilog-full.txt" 2>/dev/null \
      | grep -iE 'clashverge|lyldeer|mihomo' | tail -30 || echo "（没有崩溃/冻屏关键字）"
  } >> "$CRASH_TRACE" 2>&1
  [ -s "$CRASH_TRACE" ] && echo "   [ok] crash-trace.txt（判闪退还是正常退出先看它）"
fi

# ── 设备 / 包信息 / 主机侧构建标识 ───────────────────────────────────────────
if [ -z "${NO_HDC:-}" ]; then
  say "设备与包信息"
  {
    for p in const.product.model const.product.brand const.product.software.version \
             const.product.name const.ohos.fullname const.ohos.apiversion \
             const.ohos.version.security_patch persist.sys.locale; do
      printf '%s=' "$p"
      "$HDC" shell "param get $p" 2>/dev/null | tr -d '\r\n'
      echo
    done
    echo "bundle=$BUNDLE"
    echo "collected_at=$(date '+%Y-%m-%d %H:%M:%S %z')"
  } >"$OUT/device-info.txt" 2>&1 || true
  echo "   [ok] device-info.txt"

  "$HDC" shell "bm dump -n $BUNDLE" 2>/dev/null | tr -d '\r' | head -c 200000 >"$OUT/bundle-info.txt" || true
  if [ -s "$OUT/bundle-info.txt" ] && ! grep -qiE 'error|not found' "$OUT/bundle-info.txt"; then
    echo "   [ok] bundle-info.txt"
  else
    rm -f "$OUT/bundle-info.txt"
    echo "   [skip] bundle-info.txt（bm dump 不可用）"
  fi
fi

say "主机侧构建标识"
{
  echo "project=$PROJECT"
  echo "collect_script=gather-logs.sh"
  if [ -f "$PROJECT/AppScope/app.json5" ]; then
    grep -E '"(versionCode|versionName|bundleName)"' "$PROJECT/AppScope/app.json5" 2>/dev/null || true
  fi
  HAP="$PROJECT/entry/build/default/outputs/default/entry-default-signed.hap"
  if [ -f "$HAP" ]; then
    echo "local_hap=$(basename "$HAP")"
    echo "local_hap_size=$(wc -c <"$HAP" 2>/dev/null | tr -d ' ')"
    echo "local_hap_mtime=$(stat -c %y "$HAP" 2>/dev/null || true)"
    md5sum "$HAP" 2>/dev/null || md5 "$HAP" 2>/dev/null || true
  else
    echo "local_hap=（未构建）"
  fi
} >"$OUT/build-info.txt" 2>&1 || true
echo "   [ok] build-info.txt"

# ── 应用内导出的日志 zip（已脱敏，主路径）───────────────────────────────────
say "应用内导出的日志 zip"
IN_APP_SRC=""
for d in "$OUT" "$HOME/Downloads" "$FROM_DIR"; do
  [ -n "$d" ] && [ -d "$d" ] && ls "$d"/clash-verge-logs-*.zip >/dev/null 2>&1 && IN_APP_SRC="$d" && break
done
if [ -n "$IN_APP_SRC" ]; then
  mkdir -p "$OUT/in-app-export"
  COUNT=0
  for z in "$IN_APP_SRC"/clash-verge-logs-*.zip; do
    [ -f "$z" ] || continue
    [ "$COUNT" -lt 5 ] && cp -f "$z" "$OUT/in-app-export/" 2>/dev/null && COUNT=$((COUNT + 1))
  done
  [ "$COUNT" -gt 0 ] && echo "   [ok] 收集 $COUNT 个（来自 $IN_APP_SRC）"
fi
if [ "${COUNT:-0}" -eq 0 ]; then
  echo "   [info] 没找到应用内导出的 zip（设置 → Verge 高级设置 → 导出日志）。"
  echo "          有历史导出的话用 --from <目录> 一起打包。"
fi

# ── 额外目录 ─────────────────────────────────────────────────────────────────
if [ -n "$FROM_DIR" ]; then
  if [ -d "$FROM_DIR" ]; then
    say "额外目录：$FROM_DIR"
    mkdir -p "$OUT/extra"
    cp -R "$FROM_DIR"/. "$OUT/extra/" 2>/dev/null || true
    echo "   [ok] extra/"
  else
    echo "   [warn] --from 目录不存在：$FROM_DIR"
  fi
fi

# ── 收尾 ────────────────────────────────────────────────────────────────────
rm -f "$OUT"/.probe.tmp "$OUT"/.redacted.tmp "$OUT"/.read.tmp "$OUT"/hilog.err
[ -s "$OUT/_hdc-errors.txt" ] || rm -f "$OUT/_hdc-errors.txt"

if [ "$MODE" = stop ] && [ -d "$LIVE_DIR" ]; then
  rm -f "$LIVE_DIR/hilog-live.txt" "$LIVE_DIR/started"
fi

echo
echo "== 汇总 =="
echo "   成功拉取：$PULL_OK 个文件；跳过/失败：$PULL_FAIL 个"
[ -f "$OUT/_hdc-errors.txt" ] && echo "   失败细节见 _hdc-errors.txt（发日志时一起带上）"

ARCHIVE="${OUT%/}.tar.gz"
if tar -czf "$ARCHIVE" -C "$OUT" . 2>/dev/null; then
  echo ""
  echo "✅ 日志已导出：$ARCHIVE"
  echo "   目录：$OUT"
  echo "   先看：tun-trace.txt（TUN/代理不通）→ crash-trace.txt（闪退）→ hilog-app.txt → app.log / core.log 末尾"
  echo "   下次要抓整段会话：先 --start，复现完再 --stop（事后 dump 只有 ~10 秒）。"
else
  echo ""
  echo "✅ 日志已导出到目录：$OUT（tar 打包失败，直接发目录也行）"
fi

if [ "${PULL_OK:-0}" = 0 ] && [ "${COUNT:-0}" = 0 ] && [ ! -s "$OUT/hilog-full.txt" ]; then
  echo "!! 什么都没采到 —— hdc 连不上设备且没有应用内导出。" >&2
  exit 3
fi
exit 0
