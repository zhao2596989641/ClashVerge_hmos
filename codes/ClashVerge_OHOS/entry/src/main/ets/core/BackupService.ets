import { zlib } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';

import { AppCtx } from '../common/AppCtx';
import { DIR_VERGE } from '../common/Constants';
import { FsUtil } from '../common/FsUtil';
import { Log } from '../common/Logger';

/**
 * 本地备份（对应上游 create/list/delete/restore/import/export_local_backup）。
 *
 * 备份内容 = `filesDir/verge/` 整目录（profiles.json + 各订阅 yaml + verge.json + dns 等）。
 * 备份文件放在 `filesDir/backups/`，**故意放在 verge 之外**，否则压缩时会把自己打进去。
 */
export class BackupService {
  static dir(): string {
    return AppCtx.path('backups');
  }

  private static ensureDir(): void {
    FsUtil.ensureDir(BackupService.dir());
  }

  private static stamp(): string {
    const now = new Date();
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}` +
      `-${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`;
  }

  /**
   * 备份**不该**包含的目录/文件：
   *   core/    —— 12MB geo 数据 + 内核日志（内核自会释放，进备份只会把 zip 撑大 10 倍）
   *   runtime/ —— 跨进程控制文件（reload/tun/status.json），恢复旧值会让子进程照旧路径执行
   *   logs/    —— 日志
   *   backups/ —— 备份自己
   *   tray-ip-cache.json / backup-state.json —— 纯运行期缓存
   */
  private static readonly EXCLUDED: string[] = [
    'core', 'runtime', 'logs', 'backups', 'tray-ip-cache.json', 'backup-state.json',
  ];

  /** 把 verge/（及 filesDir/icons）里需要备份的条目复制到暂存目录 */
  private static stage(stageRoot: string): string {
    FsUtil.removeTree(stageRoot);
    const stageVerge = `${stageRoot}/verge`;
    FsUtil.ensureDir(stageVerge);
    const names = FsUtil.listDir(AppCtx.path(DIR_VERGE));
    for (let i = 0; i < names.length; i++) {
      const name = names[i];
      if (BackupService.EXCLUDED.indexOf(name) >= 0) {
        continue;
      }
      if (name === 'icons') {
        // 用户自选图标（icons/*.png）属于配置要保留；icons/cache 是订阅图标缓存，
        // 随时可重新下载，备份时排除，避免 zip 被缓存撑大（C1 补完）。
        const iconNames = FsUtil.listDir(AppCtx.path(`${DIR_VERGE}/icons`));
        for (let j = 0; j < iconNames.length; j++) {
          if (iconNames[j] === 'cache') {
            continue;
          }
          FsUtil.copyTree(AppCtx.path(`${DIR_VERGE}/icons/${iconNames[j]}`),
            `${stageVerge}/icons/${iconNames[j]}`);
        }
        continue;
      }
      FsUtil.copyTree(AppCtx.path(`${DIR_VERGE}/${name}`), `${stageVerge}/${name}`);
    }
    // 用户自选的托盘图标在 filesDir/icons（上游 app_home/icons 约定），不在 verge/ 下：
    // 一并打包，但排除 icons/cache（订阅图标缓存，可重新下载）。
    const iconDir = `${AppCtx.filesDir}/icons`;
    if (FsUtil.exists(iconDir)) {
      const stageIcons = `${stageRoot}/icons`;
      FsUtil.ensureDir(stageIcons);
      const iconNames = FsUtil.listDir(iconDir);
      for (let i = 0; i < iconNames.length; i++) {
        if (iconNames[i] === 'cache') {
          continue;
        }
        FsUtil.copyTree(`${iconDir}/${iconNames[i]}`, `${stageIcons}/${iconNames[i]}`);
      }
    }
    return stageVerge;
  }

  /** 生成备份，返回文件名；失败抛错由上层转成日志 */
  static async create(): Promise<string> {
    BackupService.ensureDir();
    const filename = `harmonyos-backup-${BackupService.stamp()}.zip`;
    const zipPath = `${BackupService.dir()}/${filename}`;
    FsUtil.remove(zipPath);
    const stageVerge = BackupService.stage(`${AppCtx.cacheDir}/backup-stage`);
    const options: zlib.Options = {
      level: zlib.CompressLevel.COMPRESS_LEVEL_BEST_SPEED,
      memLevel: zlib.MemLevel.MEM_LEVEL_DEFAULT,
      keepTopLevelFolder: true,
    };
    try {
      await zlib.compressFile(stageVerge, zipPath, options);
    } finally {
      FsUtil.removeTree(`${AppCtx.cacheDir}/backup-stage`);
    }
    Log.i('Backup', `created ${filename} (${FsUtil.size(zipPath)} bytes)`);
    return filename;
  }

  /** 给 WebDAV 用：压到缓存目录（不占本地备份列表），返回路径 */
  static async createTemp(): Promise<string> {
    const zipPath = `${AppCtx.cacheDir}/webdav-backup.zip`;
    FsUtil.remove(zipPath);
    const stageVerge = BackupService.stage(`${AppCtx.cacheDir}/backup-stage`);
    const options: zlib.Options = {
      level: zlib.CompressLevel.COMPRESS_LEVEL_BEST_SPEED,
      memLevel: zlib.MemLevel.MEM_LEVEL_DEFAULT,
      keepTopLevelFolder: true,
    };
    try {
      await zlib.compressFile(stageVerge, zipPath, options);
    } finally {
      FsUtil.removeTree(`${AppCtx.cacheDir}/backup-stage`);
    }
    Log.i('Backup', `temp zip ${FsUtil.size(zipPath)} bytes`);
    return zipPath;
  }

  /** 把下载到的字节落成备份文件，返回文件名；失败返回空串 */
  static saveBytes(data: ArrayBuffer, prefix: string): string {
    BackupService.ensureDir();
    const filename = `${prefix}-${BackupService.stamp()}.zip`;
    const path = `${BackupService.dir()}/${filename}`;
    try {
      const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, data);
      } finally {
        fs.closeSync(file);
      }
      return filename;
    } catch (e) {
      Log.e('Backup', `saveBytes failed: ${Log.err(e as Object)}`);
      return '';
    }
  }

  /** 删除临时文件（WebDAV 上传后清理） */
  static removeTemp(path: string): void {
    FsUtil.remove(path);
  }

  static list(): Record<string, Object | null>[] {
    BackupService.ensureDir();
    const names = FsUtil.listDir(BackupService.dir());
    const items: Record<string, Object | null>[] = [];
    for (let i = 0; i < names.length; i++) {
      const name = names[i];
      if (!name.endsWith('.zip')) {
        continue;
      }
      const path = `${BackupService.dir()}/${name}`;
      const stat = fs.statSync(path);
      const item: Record<string, Object | null> = {};
      item['filename'] = name;
      item['path'] = path;
      item['last_modified'] = new Date(stat.mtime * 1000).toISOString();
      item['content_length'] = stat.size;
      items.push(item);
    }
    // 新的在前
    items.sort((a: Record<string, Object | null>, b: Record<string, Object | null>): number => {
      const ta = a['last_modified'];
      const tb = b['last_modified'];
      const sa = typeof ta === 'string' ? ta as string : '';
      const sb = typeof tb === 'string' ? tb as string : '';
      return sb.localeCompare(sa);
    });
    return items;
  }

  static remove(filename: string): void {
    if (filename.length === 0) {
      return;
    }
    FsUtil.remove(`${BackupService.dir()}/${filename}`);
    Log.i('Backup', `removed ${filename}`);
  }

  /**
   * 解压并恢复到 `filesDir/verge`；调用方负责让内存缓存失效。
   *
   * 先解到暂存目录再校验：不是本应用的备份（例如 Windows 版 Clash Verge 的
   * profiles.yaml/verge.yaml 结构）必须明确报错，不能"提示恢复成功、实际什么都没变、
   * 还在 filesDir 里散落一堆 YAML"。
   */
  static async restore(filename: string): Promise<string> {
    const zipPath = `${BackupService.dir()}/${filename}`;
    if (!FsUtil.exists(zipPath)) {
      return `backup not found: ${filename}`;
    }
    const stageRoot = `${AppCtx.cacheDir}/restore-stage`;
    FsUtil.removeTree(stageRoot);
    FsUtil.ensureDir(stageRoot);
    try {
      await zlib.decompressFile(zipPath, stageRoot);
      const stageVerge = `${stageRoot}/verge`;
      if (!FsUtil.exists(`${stageVerge}/profiles.json`) && !FsUtil.exists(`${stageVerge}/verge.json`)) {
        FsUtil.removeTree(stageRoot);
        return 'backup format not compatible (missing verge/profiles.json)';
      }
      FsUtil.copyTree(stageVerge, AppCtx.path(DIR_VERGE));
      // 新备份里若带顶层 icons/（用户自选托盘图标），一并恢复
      const stageIcons = `${stageRoot}/icons`;
      if (FsUtil.exists(stageIcons)) {
        FsUtil.copyTree(stageIcons, `${AppCtx.filesDir}/icons`);
      }
      FsUtil.removeTree(stageRoot);
      Log.i('Backup', `restored ${filename}`);
      return '';
    } catch (e) {
      FsUtil.removeTree(stageRoot);
      const message = Log.err(e as Object);
      Log.e('Backup', `restore failed: ${message}`);
      return message;
    }
  }

  /** 从外部文件导入备份（uri 来自系统选择器） */
  static importFrom(uri: string): string {
    if (uri.length === 0) {
      return '';
    }
    BackupService.ensureDir();
    const filename = `imported-${BackupService.stamp()}.zip`;
    const dest = `${BackupService.dir()}/${filename}`;
    const error = BackupService.copyAny(uri, dest);
    if (error.length > 0) {
      return '';
    }
    Log.i('Backup', `imported ${filename}`);
    return filename;
  }

  /** 导出备份到外部（uri 来自系统选择器） */
  static exportTo(filename: string, destination: string): string {
    const source = `${BackupService.dir()}/${filename}`;
    if (!FsUtil.exists(source)) {
      return `backup not found: ${filename}`;
    }
    const error = BackupService.copyAny(source, destination);
    if (error.length === 0) {
      Log.i('Backup', `exported ${filename} -> ${destination}`);
    }
    return error;
  }

  /** copyFileSync 对 uri 的支持视版本而定，失败则退化为手动读写。IconService 也复用这里 */
  static copyAny(source: string, destination: string): string {
    try {
      fs.copyFileSync(source, destination);
      return '';
    } catch (e) {
      // 文档选择器返回的是 URI，`copyFileSync` 对它本来就不支持（13900002），
      // 走手动读写是**正常路径**，不是异常 —— 之前用 warn 打日志，把导出的日志包弄得像出了错。
      Log.i('Backup', `copyFileSync unsupported target, fallback to manual write: ${Log.err(e as Object)}`);
    }
    try {
      const bytes = FsUtil.readBytes(source);
      if (bytes === null) {
        return 'read source failed';
      }
      const file = fs.openSync(destination, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, bytes);
      } finally {
        fs.closeSync(file);
      }
      return '';
    } catch (e) {
      const message = Log.err(e as Object);
      Log.e('Backup', `copy failed: ${message}`);
      return message;
    }
  }
}
