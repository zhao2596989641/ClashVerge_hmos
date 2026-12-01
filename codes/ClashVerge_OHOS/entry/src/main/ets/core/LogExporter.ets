import { common } from '@kit.AbilityKit';
import { zlib } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';

import { AppCtx } from '../common/AppCtx';
import { MIHOMO_VERSION } from '../common/Constants';
import { FsUtil } from '../common/FsUtil';
import { Log } from '../common/Logger';
import { BackupService } from './BackupService';
import { Diagnostic } from './Diagnostic';
import { RuntimeStatusStore } from './RuntimeStatus';

/**
 * 一键导出日志包（对应设置页「导出日志」）。
 *
 * 为什么要有它：应用日志在沙箱 `<filesDir>/verge/logs/` 里，普通文件管理器和
 * hdc 的 shell 用户都读不到；让用户手抄日志不现实。这里把排查需要的东西打成一个 zip，
 * 经系统「保存」选择器**落到用户可见的位置**（如 Download），用户直接把 zip 发过来即可。
 *
 * 内容（**全部脱敏**，订阅链接 / 节点 URI / token / 密钥一律打码）：
 *   README.txt            说明、版本、脱敏规则
 *   diagnostic.txt        设备/内核/配置摘要（在原「导出诊断信息」基础上加配置摘要）
 *   logs/app.log*         应用日志（含轮转文件，各取尾部）
 *   logs/core.log*        内核日志（各取尾部 2 MB）
 *   runtime/*.json        reload/tun/status/vpn-status 控制文件
 *   config/verge.redacted.json  设置（去掉 WebDAV 密码与控制器密钥）
 *
 * 不打包：订阅原文（clash-verge.yaml / profiles/*.yaml）、profiles.json、备份、图标。
 * 这些含节点与机场信息，属于公开仓库红线，排障一般不需要。
 */
export class LogExporter {
  /** 单个日志文件最多保留的尾部字节数（core.log 可能很大） */
  private static readonly MAX_LOG_BYTES: number = 2 * 1024 * 1024;

  static async export(context: common.UIAbilityContext): Promise<string> {
    const stamp = LogExporter.stamp();
    const stageRoot = `${AppCtx.cacheDir}/log-export-${stamp}`;
    const zipPath = `${AppCtx.cacheDir}/clash-verge-logs-${stamp}.zip`;
    try {
      FsUtil.removeTree(stageRoot);
      FsUtil.ensureDir(stageRoot);
      LogExporter.collectLogs(`${stageRoot}/logs`);
      LogExporter.collectRuntime(`${stageRoot}/runtime`);
      LogExporter.collectConfig(`${stageRoot}/config`);
      FsUtil.writeText(`${stageRoot}/diagnostic.txt`, LogExporter.diagnosticText());
      FsUtil.writeText(`${stageRoot}/README.txt`, LogExporter.readmeText(stamp));

      FsUtil.remove(zipPath);
      const options: zlib.Options = {
        level: zlib.CompressLevel.COMPRESS_LEVEL_BEST_SPEED,
        memLevel: zlib.MemLevel.MEM_LEVEL_DEFAULT,
        keepTopLevelFolder: true,
      };
      await zlib.compressFile(stageRoot, zipPath, options);
      if (!FsUtil.exists(zipPath) || FsUtil.size(zipPath) === 0) {
        throw new Error('打包失败：生成的 zip 为空');
      }
      Log.i('LogExport', `zip ready ${FsUtil.size(zipPath)} bytes`);

      const saveOptions = new picker.DocumentSaveOptions();
      saveOptions.newFileNames = [`clash-verge-logs-${stamp}.zip`];
      saveOptions.fileSuffixChoices = ['.zip'];
      const documentPicker = new picker.DocumentViewPicker(context);
      const uris = await documentPicker.save(saveOptions);
      if (uris === undefined || uris.length === 0) {
        Log.i('LogExport', 'user cancelled save dialog');
        return '';
      }
      const error = BackupService.copyAny(zipPath, uris[0]);
      if (error.length > 0) {
        throw new Error(`写入所选位置失败：${error}`);
      }
      Log.i('LogExport', `saved -> ${uris[0]}`);
      return uris[0];
    } finally {
      FsUtil.removeTree(stageRoot);
      FsUtil.remove(zipPath);
    }
  }

  private static stamp(): string {
    const now = new Date();
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}` +
      `-${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`;
  }

  // ---------------- 各类文件 ----------------

  private static collectLogs(destDir: string): void {
    FsUtil.ensureDir(destDir);
    const sources: string[] = [
      `${AppCtx.filesDir}/verge/logs/app.log`,
      `${AppCtx.filesDir}/verge/core/logs/core.log`,
    ];
    for (let i = 0; i < sources.length; i++) {
      const base = sources[i];
      // 主文件 + 轮转文件（app.log.1 / app.log.2 …）
      LogExporter.exportOne(base, `${destDir}/${LogExporter.baseName(base)}`);
      for (let n = 1; n <= 10; n++) {
        const rotated = `${base}.${n}`;
        if (!FsUtil.exists(rotated)) {
          break;
        }
        LogExporter.exportOne(rotated, `${destDir}/${LogExporter.baseName(base)}.${n}`);
      }
    }
  }

  private static exportOne(source: string, dest: string): void {
    if (!FsUtil.exists(source)) {
      return;
    }
    const text = LogExporter.readTail(source, LogExporter.MAX_LOG_BYTES);
    FsUtil.writeText(dest, LogExporter.redact(text));
  }

  private static collectRuntime(destDir: string): void {
    FsUtil.ensureDir(destDir);
    const runtimeDir = `${AppCtx.filesDir}/verge/runtime`;
    const names: string[] = FsUtil.listDir(runtimeDir);
    for (let i = 0; i < names.length; i++) {
      const name = names[i];
      if (!name.endsWith('.json')) {
        continue;
      }
      const text = FsUtil.readText(`${runtimeDir}/${name}`);
      FsUtil.writeText(`${destDir}/${name}`, LogExporter.redact(text));
    }
  }

  private static collectConfig(destDir: string): void {
    FsUtil.ensureDir(destDir);
    const raw = FsUtil.readText(`${AppCtx.filesDir}/verge/verge.json`);
    if (raw.length === 0) {
      return;
    }
    try {
      const data = JSON.parse(raw) as Record<string, Object | null>;
      // 密钥类字段不进日志包（控制器密钥、WebDAV 密码、订阅密钥）
      data['external_controller_secret'] = '<redacted>';
      data['webdav_password'] = '<redacted>';
      data['webdav_username'] = '<redacted>';
      FsUtil.writeText(`${destDir}/verge.redacted.json`, JSON.stringify(data));
    } catch (e) {
      // 解析失败就只导出脱敏后的原文
      FsUtil.writeText(`${destDir}/verge.redacted.json`, LogExporter.redact(raw));
    }
  }

  // ---------------- 文本生成 ----------------

  private static diagnosticText(): string {
    const lines: string[] = [];
    lines.push(Diagnostic.buildText());
    lines.push('');
    lines.push('[ConfigSummary]');
    lines.push(`mihomo: ${MIHOMO_VERSION}`);
    lines.push(`controller: ${RuntimeStatusStore.read().controller}`);
    lines.push(`tun_connected: ${RuntimeStatusStore.read().connected}`);
    lines.push(LogExporter.profileSummary());
    return lines.join('\n');
  }

  private static profileSummary(): string {
    const raw = FsUtil.readText(`${AppCtx.filesDir}/verge/profiles.json`);
    if (raw.length === 0) {
      return 'profiles: 0 (index missing)';
    }
    try {
      const data = JSON.parse(raw) as Record<string, Object | null>;
      const items = data['items'];
      const current = data['current'];
      const count = Array.isArray(items) ? (items as Object[]).length : 0;
      let currentIndex = -1;
      if (Array.isArray(items) && typeof current === 'string') {
        const list = items as Record<string, Object | null>[];
        for (let i = 0; i < list.length; i++) {
          if (list[i]['uid'] === current) {
            currentIndex = i;
            break;
          }
        }
      }
      // 只给序号和数量，不给订阅名/URL（含机场信息）
      return `profiles_count: ${count}\ncurrent_profile_index: ${currentIndex}`;
    } catch (e) {
      return 'profiles: unreadable (corrupt index)';
    }
  }

  private static readmeText(stamp: string): string {
    const lines: string[] = [];
    lines.push('Clash Verge for HarmonyOS · 日志导出包');
    lines.push(`exported_at: ${stamp}`);
    lines.push('');
    lines.push('目录说明：');
    lines.push('  README.txt                 本文件');
    lines.push('  diagnostic.txt             设备 / 内核 / 配置摘要（含最近 80 行应用日志）');
    lines.push('  logs/app.log*              应用日志（ArkTS / 前端），已按文件大小轮转');
    lines.push('  logs/core.log*             内核（mihomo）子进程日志，单文件最多保留尾部 2 MB');
    lines.push('  runtime/*.json             控制文件：status / vpn-status / reload / tun');
    lines.push('  config/verge.redacted.json 应用设置（已去掉 WebDAV 配置与控制器密钥）');
    lines.push('');
    lines.push('脱敏说明（打包时自动执行）：');
    lines.push('  · 节点/订阅 URI（ss/vmess/vless/trojan/hysteria2/tuic/anytls 等）→ <redacted>');
    lines.push('  · 非本机 http(s) 链接 → <redacted>');
    lines.push('  · token / secret / password / auth / key 等参数 → <redacted>');
    lines.push('  · Bearer 令牌 → <redacted>');
    lines.push('  · 订阅原文、profiles.json、备份、图标**不包含**在本包内');
    lines.push('');
    lines.push('仍未覆盖：日志里出现的节点名称、机场域名等文本不会自动打码；');
    lines.push('发送前如介意，请手动搜索替换。');
    return lines.join('\n');
  }

  // ---------------- 工具 ----------------

  /** 读文件尾部（日志可能很大，避免整份读进内存） */
  private static readTail(path: string, maxBytes: number): string {
    try {
      const size = FsUtil.size(path);
      if (size <= 0) {
        return '';
      }
      const readSize = size > maxBytes ? maxBytes : size;
      const offset = size - readSize;
      const buffer = new ArrayBuffer(readSize);
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      try {
        // 直接用对象字面量：ArkTS 下 `fileIo` 命名空间的 ReadOptions 类型无法通过别名引用
        fs.readSync(file.fd, buffer, { offset: offset, length: readSize });
      } finally {
        fs.closeSync(file);
      }
      const decoder = util.TextDecoder.create('utf-8');
      return decoder.decodeToString(new Uint8Array(buffer));
    } catch (e) {
      Log.w('LogExport', `read ${path} failed: ${Log.err(e as Object)}`);
      return '';
    }
  }

  private static baseName(path: string): string {
    const idx = path.lastIndexOf('/');
    return idx >= 0 ? path.substring(idx + 1) : path;
  }

  /** 统一脱敏：日志/文本里不许出现订阅链接、节点 URI、token、Bearer */
  private static redact(text: string): string {
    if (text.length === 0) {
      return text;
    }
    let out = text;
    // 1) 节点/订阅 URI
    out = out.replace(
      /(ss|ssr|vmess|vless|trojan|hysteria2?|hy2|tuic|anytls|wireguard):\/\/[^\s"'<>]+/gi,
      '$1://<redacted>');
    // 2) 本机地址先留占位，避免被下一步一起打掉（排障常看 127.0.0.1:9090）
    out = out.replace(/https?:\/\/(?:127\.0\.0\.1|localhost)[^\s"'<>]*/gi, '__LOCAL_URL__');
    // 3) 其余 http(s) 链接（订阅、WebDAV、图标源…）
    out = out.replace(/https?:\/\/[^\s"'<>]+/gi, 'http(s)://<redacted>');
    out = out.replace(/__LOCAL_URL__/g, 'http://127.0.0.1/<local>');
    // 4) 查询参数/键值里的密钥
    out = out.replace(/(token|secret|password|passwd|auth|key)=([^&\s"'<>]+)/gi, '$1=<redacted>');
    // 5) Authorization 头
    out = out.replace(/Bearer\s+[A-Za-z0-9._~+\/=-]+/g, 'Bearer <redacted>');
    return out;
  }
}