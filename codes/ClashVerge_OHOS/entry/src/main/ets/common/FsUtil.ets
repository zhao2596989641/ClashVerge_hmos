import { fileIo as fs } from '@kit.CoreFileKit';

import { Log } from './Logger';

/** 文件/目录工具：统一吞掉「不存在」「已存在」这类可忽略异常。 */
export class FsUtil {
  static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  static ensureDir(path: string): void {
    if (path.length === 0) {
      return;
    }
    try {
      if (!fs.accessSync(path)) {
        fs.mkdirSync(path, true);
      }
    } catch (e) {
      Log.w('Fs', `mkdir failed ${path}: ${Log.err(e as Object)}`);
    }
  }

  static readText(path: string): string {
    try {
      if (!fs.accessSync(path)) {
        return '';
      }
      return fs.readTextSync(path);
    } catch (e) {
      Log.w('Fs', `read failed ${path}: ${Log.err(e as Object)}`);
      return '';
    }
  }

  static writeText(path: string, content: string): boolean {
    try {
      const dir = path.substring(0, path.lastIndexOf('/'));
      if (dir.length > 0) {
        FsUtil.ensureDir(dir);
      }
      const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, content);
      } finally {
        fs.closeSync(file);
      }
      return true;
    } catch (e) {
      Log.e('Fs', `write failed ${path}: ${Log.err(e as Object)}`);
      return false;
    }
  }

  /**
   * 写关键状态文件（profiles.json / verge.json 这类"整体覆盖"的小 JSON）。
   *
   * 为什么需要：`writeText` 是 TRUNC 之后写，进程在写一半时被杀/掉电就会留下半截 JSON；
   * 而读取方把解析失败当成"没有数据"→ 用默认值继续跑 → 下一次 save 把默认值覆盖回去，
   * 用户的订阅/设置就被永久抹掉了（2026-11-26 审计发现）。
   *
   * 做法：先把旧内容备份成 `<path>.bak` 再覆盖；读取方解析失败时回退 `.bak`。
   * 不用 rename（hmdfs 上 rename 覆盖行为与 POSIX 未必一致），只用跨平台稳定的读写。
   */
  static writeTextSafely(path: string, content: string): boolean {
    const previous = FsUtil.readText(path);
    if (previous.length > 0 && previous !== content) {
      FsUtil.writeText(`${path}.bak`, previous);
    }
    return FsUtil.writeText(path, content);
  }

  /** 读文本；主文件解析不了时由调用方决定是否回退 `.bak` */
  static readTextBackup(path: string): string {
    return FsUtil.readText(`${path}.bak`);
  }

  /** 写二进制（图标缓存、下载的 zip 等） */
  static writeBytes(path: string, bytes: ArrayBuffer): boolean {
    try {
      const dir = path.substring(0, path.lastIndexOf('/'));
      if (dir.length > 0) {
        FsUtil.ensureDir(dir);
      }
      const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, bytes);
      } finally {
        fs.closeSync(file);
      }
      return true;
    } catch (e) {
      Log.e('Fs', `writeBytes failed ${path}: ${Log.err(e as Object)}`);
      return false;
    }
  }

  static appendText(path: string, content: string): void {
    try {
      const dir = path.substring(0, path.lastIndexOf('/'));
      if (dir.length > 0) {
        FsUtil.ensureDir(dir);
      }
      const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.APPEND);
      try {
        fs.writeSync(file.fd, content);
      } finally {
        fs.closeSync(file);
      }
    } catch (e) {
      Log.w('Fs', `append failed ${path}: ${Log.err(e as Object)}`);
    }
  }

  static readBytes(path: string): ArrayBuffer | null {
    try {
      if (!fs.accessSync(path)) {
        return null;
      }
      const stat = fs.statSync(path);
      const buffer = new ArrayBuffer(stat.size);
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      try {
        fs.readSync(file.fd, buffer);
      } finally {
        fs.closeSync(file);
      }
      return buffer;
    } catch (e) {
      Log.w('Fs', `readBytes failed ${path}: ${Log.err(e as Object)}`);
      return null;
    }
  }

  static listDir(path: string): string[] {
    try {
      if (!fs.accessSync(path)) {
        return [];
      }
      return fs.listFileSync(path);
    } catch (e) {
      Log.w('Fs', `list failed ${path}: ${Log.err(e as Object)}`);
      return [];
    }
  }

  static remove(path: string): void {
    try {
      if (!fs.accessSync(path)) {
        return;
      }
      const stat = fs.statSync(path);
      if (stat.isDirectory()) {
        fs.rmdirSync(path);
      } else {
        fs.unlinkSync(path);
      }
    } catch (e) {
      Log.w('Fs', `remove failed ${path}: ${Log.err(e as Object)}`);
    }
  }

  /** 递归删除目录（`remove` 的 rmdirSync 只能删空目录） */
  static removeTree(path: string): void {
    try {
      if (!fs.accessSync(path)) {
        return;
      }
      const stat = fs.statSync(path);
      if (!stat.isDirectory()) {
        fs.unlinkSync(path);
        return;
      }
      const names = fs.listFileSync(path);
      for (let i = 0; i < names.length; i++) {
        FsUtil.removeTree(`${path}/${names[i]}`);
      }
      fs.rmdirSync(path);
    } catch (e) {
      Log.w('Fs', `removeTree failed ${path}: ${Log.err(e as Object)}`);
    }
  }

  /** 递归复制目录（备份暂存区用） */
  static copyTree(src: string, dst: string): boolean {
    try {
      if (!fs.accessSync(src)) {
        return false;
      }
      const stat = fs.statSync(src);
      if (!stat.isDirectory()) {
        return FsUtil.copyFile(src, dst);
      }
      FsUtil.ensureDir(dst);
      const names = fs.listFileSync(src);
      for (let i = 0; i < names.length; i++) {
        FsUtil.copyTree(`${src}/${names[i]}`, `${dst}/${names[i]}`);
      }
      return true;
    } catch (e) {
      Log.w('Fs', `copyTree failed ${src} -> ${dst}: ${Log.err(e as Object)}`);
      return false;
    }
  }

  static copyFile(src: string, dst: string): boolean {
    try {
      const dir = dst.substring(0, dst.lastIndexOf('/'));
      if (dir.length > 0) {
        FsUtil.ensureDir(dir);
      }
      fs.copyFileSync(src, dst);
      return true;
    } catch (e) {
      Log.w('Fs', `copy failed ${src} -> ${dst}: ${Log.err(e as Object)}`);
      return false;
    }
  }

  static rename(src: string, dst: string): boolean {
    try {
      FsUtil.remove(dst);
      fs.renameSync(src, dst);
      return true;
    } catch (e) {
      Log.w('Fs', `rename failed ${src} -> ${dst}: ${Log.err(e as Object)}`);
      return false;
    }
  }

  static size(path: string): number {
    try {
      if (!fs.accessSync(path)) {
        return 0;
      }
      return fs.statSync(path).size;
    } catch (e) {
      return 0;
    }
  }
}
