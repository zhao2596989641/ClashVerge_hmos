import { CONTROLLER_HOST, CONTROLLER_PORT } from '../common/Constants';
import { Log } from '../common/Logger';

/**
 * mihomo external-controller 的**唯一运行时真源**。
 *
 * 为什么需要单独一个模块：
 *   控制器地址/密钥原先散落在 7 处硬编码（AppBridge 的 REST URL、MihomoBridge、
 *   MihomoWsHost、MediaUnlockService、TrayWs/TrayPanel 的独立进程 …）。
 *   「外部控制器」设置要么全按一处生效、要么就是假开关，所以统一收敛到这里。
 *
 * 落盘真源是 `verge.json` 的 `external_controller_port` / `external_controller_secret`
 * （AppBridge 启动时读取并 apply 到这里）；本模块只保存**当前生效值**。
 * 托盘扩展是独立进程，直接读 verge.json，不共享这份内存。
 */
export class ControllerInfo {
  private static host: string = CONTROLLER_HOST;
  private static port: number = CONTROLLER_PORT;
  private static secret: string = '';

  /** 由 AppBridge 在配置加载/修改后调用 */
  static apply(host: string, port: number, secret: string): void {
    if (host.length > 0) {
      ControllerInfo.host = host;
    }
    if (port > 0) {
      ControllerInfo.port = port;
    }
    ControllerInfo.secret = secret;
    Log.i('Controller', `effective ${ControllerInfo.host}:${ControllerInfo.port} secret=${secret.length > 0 ? 'set' : 'empty'}`);
  }

  static getHost(): string {
    return ControllerInfo.host;
  }

  static getPort(): number {
    return ControllerInfo.port;
  }

  static getSecret(): string {
    return ControllerInfo.secret;
  }

  /** 形如 http://127.0.0.1:9090（末尾不带 /） */
  static baseUrl(): string {
    return `http://${ControllerInfo.host}:${ControllerInfo.port}`;
  }

  /** REST 公共头（带 Bearer） */
  static headers(): Record<string, string> {
    const headers: Record<string, string> = {};
    headers['Content-Type'] = 'application/json';
    if (ControllerInfo.secret.length > 0) {
      headers['Authorization'] = `Bearer ${ControllerInfo.secret}`;
    }
    return headers;
  }

  /**
   * 解析并校验用户在「外部控制器」里填的 `host:port`。
   * 只允许回环地址（控制器只应给本机用；对外暴露需另行评审），端口 1–65535。
   * 返回端口号；非法返回 -1。
   */
  static parseLoopbackAddress(text: string): number {
    const raw = text.trim();
    const idx = raw.lastIndexOf(':');
    if (idx <= 0 || idx === raw.length - 1) {
      return -1;
    }
    const host = raw.substring(0, idx).trim().toLowerCase();
    if (host !== '127.0.0.1' && host !== 'localhost' && host !== '[::1]' && host !== '::1') {
      return -1;
    }
    const portText = raw.substring(idx + 1);
    const port = Number(portText);
    if (!Number.isInteger(port) || port <= 0 || port > 65535) {
      return -1;
    }
    return port;
  }
}