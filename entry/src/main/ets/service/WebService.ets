import { common } from '@kit.AbilityKit';
import { connection } from '@kit.NetworkKit';
import { KtorServer } from '../web/KtorServer';
import { Logger } from '../utils/AppLog';

/** Web 服务开关状态，直接喂给 Index 的面板显示 */
export class WebServiceStatus {
  running: boolean = false;
  port: number = 0;
  /** 形如 http://10.42.0.48:1122；拿不到局域网 IP 时回落到 127.0.0.1 */
  address: string = '';
  /** 失败原因或提示，空串表示没有要说的 */
  message: string = '';
}

/**
 * 内置 Web 服务的生命周期门面：启动/停止 TCP+HTTP 服务，并给出可访问地址。
 *
 * 与上游 Android 的 WebService（前台 Service + Ktor）对应，但鸿蒙端不驻留后台：
 * 服务随应用进程存活，UI 关掉开关即停止。没有 token 校验（上游有），仅限可信局域网。
 */
export class WebService {
  static readonly DEFAULT_PORT: number = 1122;
  private static server: KtorServer | null = null;
  private static port: number = 0;

  /** 上游 WebService.serve()：重置后台服务空闲计时；本端无前台 Service、不驻留后台，保留 no-op 供 KtorServer 路由调用 */
  static serve(): void {}

  static isRunning(): boolean {
    return WebService.server !== null;
  }

  /** 启动服务；已在运行则直接返回当前状态 */
  static async start(context: common.UIAbilityContext): Promise<WebServiceStatus> {
    if (WebService.server !== null) {
      return await WebService.status();
    }
    const server: KtorServer = new KtorServer(WebService.DEFAULT_PORT, context);
    try {
      const port: number = await server.start();
      await server.startWebSocket(port + 1);
      WebService.server = server;
      WebService.port = port;
      const status: WebServiceStatus = await WebService.status();
      Logger.info('WebService started at ' + status.address);
      return status;
    } catch (err) {
      WebService.server = null;
      WebService.port = 0;
      const status: WebServiceStatus = new WebServiceStatus();
      status.running = false;
      status.message = '启动失败：' + (err as Error).message;
      Logger.error('WebService start failed: ' + JSON.stringify(err));
      return status;
    }
  }

  static async stop(): Promise<WebServiceStatus> {
    const server: KtorServer | null = WebService.server;
    WebService.server = null;
    WebService.port = 0;
    if (server !== null) {
      await server.stop();
    }
    const status: WebServiceStatus = new WebServiceStatus();
    status.running = false;
    status.message = '已停止';
    return status;
  }

  static async status(): Promise<WebServiceStatus> {
    const status: WebServiceStatus = new WebServiceStatus();
    status.running = WebService.server !== null;
    status.port = WebService.port;
    if (!status.running) {
      return status;
    }
    const ip: string = await WebService.localIpv4();
    status.address = 'http://' + (ip.length > 0 ? ip : '127.0.0.1') + ':' + WebService.port.toString();
    if (ip.length === 0) {
      status.message = '未取到局域网 IP，确认设备已连 Wi-Fi';
    }
    return status;
  }

  /** 取默认网络的 IPv4 地址（Wi-Fi/以太网都走这里） */
  private static async localIpv4(): Promise<string> {
    try {
      const handle: connection.NetHandle = await connection.getDefaultNet();
      if (handle.netId === 0) {
        return '';
      }
      const properties: connection.ConnectionProperties = await connection.getConnectionProperties(handle);
      for (const link of properties.linkAddresses) {
        const address: connection.NetAddress = link.address;
        if (address.family === 1 && address.address.length > 0 && address.address !== '127.0.0.1') {
          return address.address;
        }
      }
    } catch (err) {
      Logger.warn('WebService localIpv4 failed: ' + JSON.stringify(err));
    }
    return '';
  }
}
