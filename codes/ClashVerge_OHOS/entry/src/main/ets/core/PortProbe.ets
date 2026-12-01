import { socket } from '@kit.NetworkKit';

import { Log } from '../common/Logger';

/**
 * 端口占用探测（对应上游 `core::listener::probe_listener`）。
 *
 * 为什么需要：`save_proxy_ports` 如果不探测，用户把 mixed-port 改成已被占用的端口时，
 * 界面弹「已保存」、内核却 bind 失败 → 代理全断（2026-11-26 审计）。上游是先在候选端口上
 * 试绑定一次再决定保存与否，这里用同一个思路（bind 失败 = 被占用，成功立刻 close）。
 */
export class PortProbe {
  /** 地址拆分：支持 `127.0.0.1:7890`、`0.0.0.0:7899`、`[::]:7899` */
  static splitAddress(address: string): string[] | null {
    const text = address.trim();
    const idx = text.lastIndexOf(':');
    if (idx <= 0 || idx === text.length - 1) {
      return null;
    }
    let host = text.substring(0, idx);
    const portText = text.substring(idx + 1);
    const port = Number(portText);
    if (!Number.isInteger(port) || port <= 0 || port > 65535) {
      return null;
    }
    if (host.startsWith('[') && host.endsWith(']')) {
      host = host.substring(1, host.length - 1);
    }
    const out: string[] = [host, `${port}`];
    return out;
  }

  private static netAddress(host: string, port: number): socket.NetAddress {
    const addr: socket.NetAddress = {
      address: host,
      port: port,
      family: host.indexOf(':') >= 0 ? 2 : 1,
    };
    return addr;
  }

  /**
   * true = 该端口上**已经有服务在监听**（connect 得通）。
   *
   * 为什么不能只靠 bind 探测：部分平台/套接下 bind 会成功（SO_REUSEADDR 语义），
   * 于是「端口已被内核 mixed-port 占用」被误判为空闲，保存后要等控制器自检 20s 才失败。
   * connect 是端到端判据：有人监听就一定连得上。
   */
  static async isListening(host: string, port: number, timeoutMs: number): Promise<boolean> {
    const tcp = socket.constructTCPSocketInstance();
    try {
      const options: socket.TCPConnectOptions = {
        address: PortProbe.netAddress(host, port),
        timeout: timeoutMs,
      };
      await tcp.connect(options);
      return true;
    } catch (e) {
      return false;
    } finally {
      try {
        await tcp.close();
      } catch (e) {
        // ignore
      }
    }
  }

  /** true = 本进程能在这个 地址:端口 上监听（即端口空闲） */
  static async isAvailable(transport: string, host: string, port: number): Promise<boolean> {
    if (transport === 'udp') {
      const udp = socket.constructUDPSocketInstance();
      try {
        await udp.bind(PortProbe.netAddress(host, port));
        return true;
      } catch (e) {
        Log.i('Probe', `udp ${host}:${port} occupied: ${Log.err(e as Object)}`);
        return false;
      } finally {
        try {
          await udp.close();
        } catch (e) {
          // ignore
        }
      }
    }
    const tcp = socket.constructTCPSocketInstance();
    try {
      await tcp.bind(PortProbe.netAddress(host, port));
      return true;
    } catch (e) {
      Log.i('Probe', `tcp ${host}:${port} occupied: ${Log.err(e as Object)}`);
      return false;
    } finally {
      try {
        await tcp.close();
      } catch (e) {
        // ignore
      }
    }
  }
}