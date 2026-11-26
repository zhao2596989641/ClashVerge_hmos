import { FsUtil } from '../common/FsUtil';
import { Log } from '../common/Logger';
import { HttpClient, BinaryResult } from './HttpClient';
import { CoreHost } from './CoreHost';

/**
 * 更新内核的 GeoIP / GeoSite 数据（对应上游 `plugin:mihomo|update_geo`）。
 *
 * 与上游的差异：上游由 Rust 侧下载，鸿蒙这边由 ArkTS 下载后写进内核工作目录
 * （`<home>/GeoSite.dat` / `<home>/Country.mmdb`），再让内核重载配置重新索引。
 *
 * 为什么必须经代理：jsDelivr 在国内经常连不上，而用户的节点本来就是通的。
 * 走本机 mixed-port 既符合上游"用 Clash 网络更新"的语义，又不用另建通道。
 */
export class GeoUpdater {
  /** 由 AppBridge 在拿到 verge 配置后写入（mixed-port） */
  static proxyPort: number = 0;
  /** 数据替换成功后让内核重新解析配置（由 AppBridge 注入） */
  static onApplied: (() => void) | null = null;

  private static readonly MIN_SITE_BYTES: number = 1024 * 1024;
  private static readonly MIN_MMDB_BYTES: number = 64 * 1024;
  private static readonly TIMEOUT_MS: number = 120000;

  private static target(file: string): string {
    return `${CoreHost.home()}/${file}`;
  }

  private static async downloadTo(url: string, dest: string, minBytes: number): Promise<string> {
    const headers: Record<string, string> = {};
    headers['Accept'] = 'application/octet-stream';
    let result: BinaryResult = await HttpClient.requestBinaryRaw('GET', url, null, headers,
      GeoUpdater.TIMEOUT_MS, GeoUpdater.proxyPort);
    if ((result.error.length > 0 || result.code < 200 || result.code >= 300) &&
      GeoUpdater.proxyPort > 0) {
      // 代理不通时直连再试一次（有些网络反而直连 jsDelivr 更快）
      Log.w('Geo', `via proxy failed (${result.error.length > 0 ? result.error : `http ${result.code}`}), retry direct`);
      result = await HttpClient.requestBinaryRaw('GET', url, null, headers, GeoUpdater.TIMEOUT_MS, 0);
    }
    if (result.error.length > 0) {
      return `${dest}: ${result.error}`;
    }
    if (result.code < 200 || result.code >= 300) {
      return `${dest}: http ${result.code}`;
    }
    if (result.body.byteLength < minBytes) {
      return `${dest}: response too small (${result.body.byteLength} bytes)`;
    }
    // 先写临时文件，校验通过再覆盖，避免半截数据把内核搞崩
    const tmp = `${dest}.download`;
    if (!FsUtil.writeBytes(tmp, result.body)) {
      return `${dest}: write temp failed`;
    }
    // hmdfs 上 rename 覆盖行为不确定：先删旧的再改名（tmp 已校验，窗口极短）
    FsUtil.remove(dest);
    if (!FsUtil.rename(tmp, dest)) {
      return `${dest}: replace failed`;
    }
    Log.i('Geo', `updated ${dest} (${result.body.byteLength} bytes)`);
    return '';
  }

  /** 返回空串=成功，否则是错误信息（调用方负责抛给前端） */
  static async update(): Promise<string> {
    const jobs: GeoJob[] = [
      {
        url: 'https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/geosite.dat',
        dest: GeoUpdater.target('GeoSite.dat'),
        minBytes: GeoUpdater.MIN_SITE_BYTES,
      } as GeoJob,
      {
        url: 'https://cdn.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@release/country.mmdb',
        dest: GeoUpdater.target('Country.mmdb'),
        minBytes: GeoUpdater.MIN_MMDB_BYTES,
      } as GeoJob,
    ];
    for (let i = 0; i < jobs.length; i++) {
      const job = jobs[i];
      const error = await GeoUpdater.downloadTo(job.url, job.dest, job.minBytes);
      if (error.length > 0) {
        return error;
      }
    }
    // 让内核重新解析配置，规则里的 GEOSITE/GEOIP 才会立刻用上新数据
    Log.i('Geo', `geo updated under ${CoreHost.home()}, requesting core reload`);
    if (GeoUpdater.onApplied !== null) {
      GeoUpdater.onApplied();
    }
    return '';
  }
}

class GeoJob {
  url: string = '';
  dest: string = '';
  minBytes: number = 0;
}