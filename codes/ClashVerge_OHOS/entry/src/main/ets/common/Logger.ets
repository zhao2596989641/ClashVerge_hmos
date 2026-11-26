import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

import { LOG_DOMAIN, LOG_TAG } from './Constants';

/**
 * 统一日志出口。
 *
 * 三层同时输出：
 *   1. hilog  —— `hdc shell hilog | grep ClashVerge`（开发者用）
 *   2. 内存环形缓冲 —— 应用内「日志」页通过 `get_clash_logs` 读取（**主人实机验证时唯一能自救的信息源**）
 *   3. 文件 `verge/logs/app.log` —— 崩溃/被杀后还能捞回来
 *
 * 行格式刻意对齐 mihomo 的 logrus 文本格式，因为前端
 * `services/cmds.ts:getClashLogs` 用 `/time="(.+?)"\s+level=(.+?)\s+msg="(.+?)"/` 解析，
 * 格式不对日志页就是空白（看起来像功能坏了）。
 */
export class Log {
  private static buffer: string[] = [];
  private static pending: string[] = [];
  private static filePath: string = '';
  private static flushTimer: number = -1;
  private static readonly MAX_LINES: number = 600;
  private static readonly MAX_PENDING: number = 40;
  /** 默认值对齐上游 IVerge：app_log_max_size=128(KiB) / app_log_max_count=8 */
  private static maxFileBytes: number = 128 * 1024;
  private static maxFileCount: number = 8;
  /** silent=-1 error=0 warn=1 info=2 debug=3 trace=4 */
  private static levelRank: number = 2;

  /**
   * 设置日志文件路径（由 AppCtx 在拿到 filesDir 后调用）。
   * 文件过大时先清空，避免无限增长。
   */
  static init(filePath: string): void {
    if (Log.filePath === filePath) {
      return;
    }
    Log.filePath = filePath;
    try {
      const dir = filePath.substring(0, filePath.lastIndexOf('/'));
      if (dir.length > 0 && !fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      Log.rotateIfNeeded();
    } catch (e) {
      // 打不开就只走 hilog + 内存，不影响主流程
      Log.filePath = '';
    }
  }

  /**
   * 应用「设置 → 杂项」里的日志配置（上游字段：
   * app_log_level / app_log_max_size(KiB) / app_log_max_count / auto_log_clean）。
   * 之前这四个键只有默认值没人读，用户怎么调日志行为都不变（2026-11-26 审计）。
   */
  static configure(level: string, maxSizeKb: number, maxCount: number, cleanMode: number): void {
    Log.levelRank = Log.rankOf(level);
    Log.maxFileBytes = Math.max(16, Math.min(10240, maxSizeKb)) * 1024;
    Log.maxFileCount = Math.max(1, Math.min(32, maxCount));
    Log.cleanOldFiles(cleanMode);
    Log.rotateIfNeeded();
    Log.i('Log', `configured level=${level} maxSize=${maxSizeKb}KiB maxCount=${maxCount} clean=${cleanMode}`);
  }

  private static rankOf(level: string): number {
    if (level === 'silent') {
      return -1;
    }
    if (level === 'error') {
      return 0;
    }
    if (level === 'warn' || level === 'warning') {
      return 1;
    }
    if (level === 'debug') {
      return 3;
    }
    if (level === 'trace') {
      return 4;
    }
    return 2;
  }

  private static rankOfRecord(level: string): number {
    if (level === 'error') {
      return 0;
    }
    if (level === 'warning' || level === 'warn') {
      return 1;
    }
    if (level === 'debug') {
      return 3;
    }
    return 2;
  }

  /** 文件超过 app_log_max_size 时轮转：app.log → app.log.1 → … → app.log.<maxCount> */
  private static rotateIfNeeded(): void {
    if (Log.filePath.length === 0) {
      return;
    }
    try {
      if (!fs.accessSync(Log.filePath)) {
        return;
      }
      if (fs.statSync(Log.filePath).size <= Log.maxFileBytes) {
        return;
      }
      const oldest = `${Log.filePath}.${Log.maxFileCount}`;
      if (fs.accessSync(oldest)) {
        fs.unlinkSync(oldest);
      }
      for (let i = Log.maxFileCount - 1; i >= 1; i--) {
        const from = `${Log.filePath}.${i}`;
        if (fs.accessSync(from)) {
          fs.renameSync(from, `${Log.filePath}.${i + 1}`);
        }
      }
      fs.renameSync(Log.filePath, `${Log.filePath}.1`);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'app.log rotated');
    } catch (e) {
      // 轮转失败不影响写日志
    }
  }

  /** auto_log_clean: 0=不清理 1=1天 2=7天 3=30天 4=90天 */
  private static cleanOldFiles(cleanMode: number): void {
    const daysTable: number[] = [0, 1, 7, 30, 90];
    const mode = Math.max(0, Math.min(4, Math.floor(cleanMode)));
    const days = daysTable[mode];
    if (days <= 0 || Log.filePath.length === 0) {
      return;
    }
    try {
      const dir = Log.filePath.substring(0, Log.filePath.lastIndexOf('/'));
      const base = Log.filePath.substring(Log.filePath.lastIndexOf('/') + 1);
      const files = fs.listFileSync(dir);
      const deadline = Date.now() - days * 24 * 3600 * 1000;
      for (let i = 0; i < files.length; i++) {
        const name = files[i];
        if (name.indexOf(`${base}.`) !== 0) {
          continue;
        }
        const full = `${dir}/${name}`;
        try {
          if (fs.statSync(full).mtime * 1000 < deadline) {
            fs.unlinkSync(full);
          }
        } catch (e) {
          // ignore single file
        }
      }
    } catch (e) {
      // 目录读不到就算了
    }
  }

  static i(tag: string, message: string): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, '[%{public}s] %{public}s', tag, message);
    Log.record('info', tag, message);
  }

  static w(tag: string, message: string): void {
    hilog.warn(LOG_DOMAIN, LOG_TAG, '[%{public}s] %{public}s', tag, message);
    Log.record('warning', tag, message);
  }

  static e(tag: string, message: string): void {
    hilog.error(LOG_DOMAIN, LOG_TAG, '[%{public}s] %{public}s', tag, message);
    Log.record('error', tag, message);
  }

  static d(tag: string, message: string): void {
    hilog.debug(LOG_DOMAIN, LOG_TAG, '[%{public}s] %{public}s', tag, message);
    Log.record('debug', tag, message);
  }

  /** 供 `get_clash_logs` 取快照（返回副本，调用方随便改） */
  static snapshot(): string[] {
    Log.flush();
    return Log.buffer.slice();
  }

  static clear(): void {
    Log.buffer = [];
    Log.pending = [];
    if (Log.filePath.length > 0) {
      try {
        if (fs.accessSync(Log.filePath)) {
          fs.truncateSync(Log.filePath, 0);
        }
      } catch (e) {
        // ignore
      }
    }
  }

  /** 把任意异常转成可读字符串（ArkTS 的 BusinessError 不继承 Error 的 message 展示习惯） */
  static err(e: Object): string {
    try {
      const rec = e as Record<string, Object>;
      const code = rec['code'];
      const msg = rec['message'];
      // ⚠️ 只判断 message 是否存在：普通 `new Error('x')` 没有 code，
      // 之前要求两者都有才走这条分支，结果 Error 落到 JSON.stringify → "{}"，
      // 日志里就只剩 `failed: {}`（本次实机日志里 set_dns_override 就是这样丢的信息）。
      if (typeof msg === 'string' && (msg as string).length > 0) {
        return (code !== undefined && code !== null) ? `code=${code} message=${msg}` : (msg as string);
      }
    } catch (_ignored) {
      // fallthrough
    }
    try {
      const text = JSON.stringify(e);
      if (text !== undefined && text !== null && text.length > 0 && text !== '{}') {
        return text;
      }
    } catch (_ignored) {
      // fallthrough
    }
    try {
      return `${e}`;
    } catch (_ignored) {
      return 'unknown error';
    }
  }

  // ---------------- 内部 ----------------

  private static record(level: string, tag: string, message: string): void {
    if (Log.rankOfRecord(level) > Log.levelRank) {
      return;
    }
    const line = `time="${new Date().toISOString()}" level=${level} msg="[${tag}] ${Log.escape(message)}"`;
    Log.buffer.push(line);
    if (Log.buffer.length > Log.MAX_LINES) {
      Log.buffer.splice(0, Log.buffer.length - Log.MAX_LINES);
    }
    Log.pending.push(line);
    if (Log.pending.length >= Log.MAX_PENDING) {
      Log.flush();
      return;
    }
    if (Log.flushTimer < 0) {
      Log.flushTimer = setTimeout(() => {
        Log.flushTimer = -1;
        Log.flush();
      }, 3000);
    }
  }

  /** 换行与引号会破坏「一行一条」和前端正则，统一转义 */
  private static escape(message: string): string {
    let out = message;
    out = out.replace(new RegExp('\\n', 'g'), ' ⏎ ');
    out = out.replace(new RegExp('"', 'g'), `'`);
    out = out.replace(new RegExp('\\\\', 'g'), '/');
    return out;
  }

  private static flush(): void {
    if (Log.pending.length === 0 || Log.filePath.length === 0) {
      Log.pending = [];
      return;
    }
    const chunk = Log.pending.join('\n') + '\n';
    Log.pending = [];
    try {
      const file = fs.openSync(Log.filePath,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.APPEND);
      try {
        fs.writeSync(file.fd, chunk);
      } finally {
        fs.closeSync(file);
      }
      Log.rotateIfNeeded();
    } catch (e) {
      // 写文件失败不影响 hilog 与内存缓冲
    }
  }
}
