#!/bin/sh
# =============================================================================
# Clash Verge for HarmonyOS · 一键导出日志（主机侧收集脚本）
# =============================================================================
# 用途：一条命令把「能拿到的全部排障材料」收进一个压缩包，方便发给维护者。
#
# 它收什么：
#   1. 应用内「导出日志」生成的 zip（在 ~/Downloads 里找最近的几份）；
#   2. 系统 hilog（按 tag 过滤：ClashVerge / ClashFdRelay）；
#   3. 设备与应用信息（param get / bm dump）；
#   4. 用 hdc 尝试直接拉取应用沙箱日志（普通应用通常没权限，失败会写进说明）；
#   5. `--from DIR` 指定的额外目录（例如系统「日志」App 导出的 txt）。
#
# 用法：
#   sh scripts/export-logs.sh                 # 默认：收集 + 打包到 ~/Downloads
#   sh scripts/export-logs.sh --out /path     # 自定义输出目录
#   sh scripts/export-logs.sh --from DIR      # 额外打包一个目录
#   sh scripts/export-logs.sh --no-hdc        # 跳过设备侧收集（只包应用内导出）
#   sh scripts/export-logs.sh --help
#
# 说明：
#   · 应用沙箱（/data/app/el2/...）在非 root 的 hdc shell 下通常读不到；
#     所以**主路径是应用内「设置 → 导出日志」**，脚本负责把导出的 zip 和 hilog 汇总。
#   · 脚本不读取/打包任何订阅原文；应用内导出的日志已经过脱敏。
#   · 依赖：hdc（可选）、zip 或 python3 或 tar（至少一个）、date、mkdir、cp、ls。
# =============================================================================

set -u

BUNDLE_NAME="com.lyldeer.clashverge"
HDC_TIMEOUT="${HDC_TIMEOUT:-20}"
HILOG_SECONDS="${HILOG_SECONDS:-15}"
LOG_TAGS="ClashVerge ClashFdRelay"

if [ -n "${HOME:-}" ]; then
  OUT_DIR="$HOME/Downloads"
else
  OUT_DIR="./clash-verge-logs-export"
fi
FROM_DIR=""
USE_HDC="auto"

usage() {
  sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
}

while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT_DIR="$2"; shift 2 ;;
    --from) FROM_DIR="$2"; shift 2 ;;
    --no-hdc) USE_HDC="no"; shift ;;
    --with-hdc) USE_HDC="yes"; shift ;;
    -h|--help) usage ;;
    *) echo "未知参数：$1（用 --help 看用法）" >&2; exit 2 ;;
  esac
done

TS=$(date +%Y%m%d-%H%M%S)
NAME="clash-verge-support-$TS"
WORK="$OUT_DIR/$NAME"
mkdir -p "$WORK" || { echo "无法创建输出目录：$WORK" >&2; exit 1; }

say() { echo "[export-logs] $*"; }
write_note() { echo "$*" >> "$WORK/README.txt"; }

# ---------------------------------------------------------------- 说明文件
{
  echo "Clash Verge for HarmonyOS · 日志收集包"
  echo "collected_at: $TS"
  echo "host: $(uname -a 2>/dev/null || echo unknown)"
  echo ""
  echo "目录内容："
  echo "  README.txt          本文件"
  echo "  device-info.txt     设备/系统参数（hdc param get）"
  echo "  app-info.txt        应用包信息（hdc bm dump）"
  echo "  hilog-*.txt         系统日志（按 tag 过滤）"
  echo "  in-app-export/*     应用内「设置 → 导出日志」生成的 zip（已脱敏）"
  echo "  本包本身命名为 clash-verge-support-<时间>.zip，与应用内导出的 clash-verge-logs-* 区分"
  echo "  app-data/**         hdc 直接拉取的应用沙箱日志（有权限时才有）"
  echo "  extra/**            --from 指定的额外目录"
  echo ""
  echo "拿到日志的主路径："
  echo "  应用内：设置 → Verge 高级设置 → 「导出日志」→ 保存到 Download。"
  echo "  应用沙箱普通 hdc shell 读不到，因此本脚本优先收集上面导出的 zip。"
  echo ""
  echo "隐私：应用内导出的日志已对订阅链接 / 节点 URI / token / 密钥打码；"
  echo "系统 hilog 未脱敏，发送前请自行检查是否包含敏感信息。"
} > "$WORK/README.txt"

# ---------------------------------------------------------------- hdc 定位
find_hdc() {
  if command -v hdc >/dev/null 2>&1; then
    command -v hdc
    return 0
  fi
  for c in \
    "${CLT:-}/sdk/default/openharmony/toolchains/hdc" \
    "/data/service/hnp/hmos-clt.org/hmos-clt_1.0.0/sdk/default/openharmony/toolchains/hdc" \
    "${HOME:-}/.harmonybrew/bin/hdc"; do
    if [ -n "$c" ] && [ -x "$c" ]; then
      echo "$c"
      return 0
    fi
  done
  return 1
}

HDC=""
if [ "$USE_HDC" != "no" ]; then
  HDC=$(find_hdc 2>/dev/null || true)
fi

if [ "$USE_HDC" = "yes" ] && [ -z "$HDC" ]; then
  say "指定了 --with-hdc 但没找到 hdc，跳过设备侧收集"
  USE_HDC="no-skip"
fi

# ---------------------------------------------------------------- hdc 收集
collect_hdc() {
  say "使用 hdc：$HDC"
  TARGETS=$("$HDC" list targets 2>&1 | tr -d '\r')
  echo "hdc list targets:" > "$WORK/device-info.txt"
  echo "$TARGETS" >> "$WORK/device-info.txt"
  echo "" >> "$WORK/device-info.txt"
  if [ -z "$TARGETS" ] || echo "$TARGETS" | grep -qi "empty"; then
    echo "hdc 没有可用设备（可能未开启调试授权）。" >> "$WORK/device-info.txt"
    say "hdc 没有可用设备，跳过设备侧收集"
    return 0
  fi

  # 设备/系统参数
  say "收集设备参数…"
  for p in \
    const.product.model const.product.brand const.product.name \
    const.ohos.version.security_patch const.software.version \
    const.product.software.version const.build.characteristics \
    persist.sys.locale; do
    printf '%-40s = ' "$p" >> "$WORK/device-info.txt"
    ("$HDC" shell "param get $p" 2>/dev/null | tr -d '\r' | head -1) >> "$WORK/device-info.txt" || echo "n/a" >> "$WORK/device-info.txt"
  done

  # 应用包信息（可能被权限拒绝，失败也保留输出）
  say "收集应用包信息…"
  ("$HDC" shell "bm dump -n $BUNDLE_NAME" 2>&1 | tr -d '\r' | head -200) > "$WORK/app-info.txt" || true
  if [ -s "$WORK/app-info.txt" ] && grep -qiE "error|fail" "$WORK/app-info.txt"; then
    echo "（bm dump 可能被系统权限拒绝，属正常）" >> "$WORK/app-info.txt"
  fi

  # hilog：按 tag 抓取一段时间的实时日志
  say "抓取 hilog（约 ${HILOG_SECONDS}s）…"
  for tag in $LOG_TAGS; do
    file="$WORK/hilog-$tag.txt"
    if command -v timeout >/dev/null 2>&1; then
      timeout "$HILOG_SECONDS" "$HDC" shell "hilog -T $tag" 2>&1 | tr -d '\r' > "$file" || true
    else
      "$HDC" shell "hilog -T $tag | head -n 2000" 2>&1 | tr -d '\r' > "$file" || true
    fi
    # 空文件留一行说明，避免误以为抓取失败
    if [ ! -s "$file" ]; then
      echo "(没有抓到 $tag 的 hilog；可能应用未运行或日志已滚动)" > "$file"
    fi
  done

  # 尝试直接拉应用沙箱（普通应用通常无权限，失败记录）
  say "尝试拉取应用沙箱日志…"
  for base in \
    "/data/app/el2/100/base/$BUNDLE_NAME/haps/entry/files/verge" \
    "/data/app/el2/0/base/$BUNDLE_NAME/haps/entry/files/verge"; do
    if "$HDC" shell "test -d $base" >/dev/null 2>&1; then
      say "  found $base"
      mkdir -p "$WORK/app-data"
      if "$HDC" file recv "$base" "$WORK/app-data/" >/dev/null 2>&1; then
        say "  pulled $base"
      else
        echo "拉取失败（普通应用通常无权限）：$base" >> "$WORK/app-data/README.txt"
      fi
    fi
  done
}

if [ "$USE_HDC" = "auto" ] && [ -n "$HDC" ]; then
  collect_hdc
elif [ "$USE_HDC" = "yes" ]; then
  collect_hdc
else
  say "跳过设备侧收集（--no-hdc 或未找到 hdc）"
  {
    echo "本次未使用 hdc。"
    echo "如果需要有系统 hilog：确认开启开发者模式与调试授权后重跑，或使用系统「日志」App 导出后"
    echo "用 --from <导出目录> 一起打包。"
  } >> "$WORK/README.txt"
fi

# ---------------------------------------------------------------- 应用内导出 zip
say "收集应用内导出的日志 zip…"
mkdir -p "$WORK/in-app-export"
COUNT=0
for z in "$OUT_DIR"/clash-verge-logs-*.zip; do
  [ -f "$z" ] || continue
  if [ "$COUNT" -lt 5 ]; then
    cp -f "$z" "$WORK/in-app-export/" 2>/dev/null && COUNT=$((COUNT + 1))
  fi
done
if [ "$COUNT" -eq 0 ]; then
  {
    echo ""
    echo "没有在 $OUT_DIR 找到应用内导出的 zip。"
    echo "请在应用里点：设置 → Verge 高级设置 → 导出日志 → 保存到 Download。"
  } >> "$WORK/README.txt"
else
  say "已收集 $COUNT 个应用内导出 zip"
fi

# ---------------------------------------------------------------- 额外目录
if [ -n "$FROM_DIR" ]; then
  if [ -d "$FROM_DIR" ]; then
    say "打包额外目录：$FROM_DIR"
    mkdir -p "$WORK/extra"
    cp -R "$FROM_DIR"/. "$WORK/extra/" 2>/dev/null || true
  else
    say "警告：--from 指定的目录不存在：$FROM_DIR"
  fi
fi

# ---------------------------------------------------------------- 压缩
ARCHIVE_BASE="$OUT_DIR/$NAME"
say "打包…"
if command -v zip >/dev/null 2>&1; then
  ( cd "$OUT_DIR" && zip -qr "$NAME.zip" "$NAME" ) && ARCHIVE="$ARCHIVE_BASE.zip"
elif command -v python3 >/dev/null 2>&1; then
  python3 - "$OUT_DIR" "$NAME" <<'PYEOF'
import os, sys, zipfile
out_dir, name = sys.argv[1], sys.argv[2]
root = os.path.join(out_dir, name)
with zipfile.ZipFile(os.path.join(out_dir, name + '.zip'), 'w', zipfile.ZIP_DEFLATED) as z:
    for base, _dirs, files in os.walk(root):
        for f in files:
            full = os.path.join(base, f)
            z.write(full, os.path.relpath(full, out_dir))
PYEOF
  ARCHIVE="$ARCHIVE_BASE.zip"
elif command -v tar >/dev/null 2>&1; then
  ( cd "$OUT_DIR" && tar -czf "$NAME.tar.gz" "$NAME" ) && ARCHIVE="$ARCHIVE_BASE.tar.gz"
else
  ARCHIVE=""
fi

if [ -n "${ARCHIVE:-}" ] && [ -f "$ARCHIVE" ]; then
  say "完成：$ARCHIVE"
  ls -l "$ARCHIVE" 2>/dev/null || true
  say "目录副本保留在：$WORK"
  say "把压缩包发给维护者即可；应用内导出的日志已脱敏，hilog 未脱敏请先检查。"
else
  say "未找到 zip/tar，已保留目录：$WORK"
  say "请手动压缩该目录后发送。"
fi