/**
 * 上游 help/http/LocalNetworkBlockedNotifier.kt 的转写。
 *
 * 上游背景：Android 17+ 未授予「本地网络」权限时，系统在网络栈静默丢包，局域网请求表现为超时/
 * 连接被拒。这里识别这种情况并请宿主补授权（宿主通过 consumePermissionRequest 领取）。
 *
 * 鸿蒙端现状：HarmonyOS 没有「本地网络」这一运行时权限（访问 192.168.x.x 不需要授权），
 * 所以 isRequired() 恒为 false —— **这不是静默空实现，而是把能力差异显式建模**：
 *  - 结构、节流窗口、事件投递、shouldReport 判据全部保留；
 *  - 只要平台将来出现同类限制，把 localNetworkPermissionRequired 接到真实能力即可。
 */
import { IOException } from './IOException';

/** 平台能力注入点：对应上游 LocalNetworkAccess.isRequired() / isGranted(ctx) */
export interface LocalNetworkAccessProvider {
  isRequired(): boolean;

  isGranted(): boolean;
}

class NoopLocalNetworkAccess implements LocalNetworkAccessProvider {
  isRequired(): boolean {
    return false;
  }

  isGranted(): boolean {
    return true;
  }
}

export class LocalNetworkBlockedNotifier {
  /** 同一原因连续失败时不刷屏，只提示一次 */
  private static readonly REPEAT_INTERVAL_MS: number = 60000;

  private static access: LocalNetworkAccessProvider = new NoopLocalNetworkAccess();
  private static lastNotifyAt: number = 0;
  private static permissionRequested: boolean = false;
  private static toastSink: ((message: string) => void) | null = null;

  static install(access: LocalNetworkAccessProvider,
    toastSink: ((message: string) => void) | null): void {
    LocalNetworkBlockedNotifier.access = access;
    LocalNetworkBlockedNotifier.toastSink = toastSink;
  }

  /** 宿主领取「需要补授权」标记 */
  static consumePermissionRequest(): boolean {
    const requested: boolean = LocalNetworkBlockedNotifier.permissionRequested;
    LocalNetworkBlockedNotifier.permissionRequested = false;
    return requested;
  }

  /** 已知局域网请求前置检查；返回 true 表示已请求权限 */
  static requestPermissionIfNeeded(host: string): boolean {
    const access = LocalNetworkBlockedNotifier.access;
    if (!access.isRequired() || !LocalNetworkBlockedNotifier.shouldRequestPermission(host,
      access.isGranted())) {
      return false;
    }
    LocalNetworkBlockedNotifier.notifyPermissionRequired();
    return true;
  }

  /** 请求因缺少本地网络权限失败时的兜底，由网络层在抛出 IOException 前调用 */
  static onRequestFailed(host: string, error: IOException): void {
    const access = LocalNetworkBlockedNotifier.access;
    if (!LocalNetworkBlockedNotifier.shouldReport(host, error, access.isGranted())) {
      return;
    }
    LocalNetworkBlockedNotifier.notifyPermissionRequired();
  }

  private static notifyPermissionRequired(): void {
    LocalNetworkBlockedNotifier.permissionRequested = true;
    // 上游在这里 post FlowEventBus 事件；鸿蒙端没有 EventBus，宿主用 consumePermissionRequest 轮询/回调
    const now: number = Date.now();
    const last: number = LocalNetworkBlockedNotifier.lastNotifyAt;
    if (now - last < LocalNetworkBlockedNotifier.REPEAT_INTERVAL_MS) {
      return;
    }
    LocalNetworkBlockedNotifier.lastNotifyAt = now;
    const sink: ((message: string) => void) | null = LocalNetworkBlockedNotifier.toastSink;
    if (sink === null) {
      return;
    }
    sink('需要授予本地网络访问权限');
  }

  /** 是否像是被本地网络保护拦下的请求（上游 internal fun shouldReport） */
  static shouldReport(host: string, error: IOException, permissionGranted: boolean): boolean {
    if (!LocalNetworkBlockedNotifier.shouldRequestPermission(host, permissionGranted)) {
      return false;
    }
    return LocalNetworkBlockedNotifier.isConnectFailure(error);
  }

  static shouldRequestPermission(host: string, permissionGranted: boolean): boolean {
    if (permissionGranted) {
      return false;
    }
    return LocalNetworkBlockedNotifier.isLocalNetworkHost(host);
  }

  /** 上游 isLocalNetworkHost()：私网 IPv4 段 + .local + 无点主机名 */
  static isLocalNetworkHost(host: string): boolean {
    const value: string = host.trim().toLowerCase();
    if (value.length === 0) {
      return false;
    }
    if (value === 'localhost' || value.endsWith('.local')) {
      return true;
    }
    if (value.indexOf('.') < 0) {
      return true;
    }
    const parts: string[] = value.split('.');
    if (parts.length !== 4) {
      return false;
    }
    const first: number = Number(parts[0]);
    const second: number = Number(parts[1]);
    if (first === 10) {
      return true;
    }
    if (first === 192 && second === 168) {
      return true;
    }
    if (first === 172 && second >= 16 && second <= 31) {
      return true;
    }
    if (first === 127) {
      return true;
    }
    if (first === 169 && second === 254) {
      return true;
    }
    return false;
  }

  /** 上游 error is SocketTimeoutException || error is ConnectException */
  private static isConnectFailure(error: IOException): boolean {
    if (error.name === 'SocketTimeoutException') {
      return true;
    }
    const message: string = error.message.toLowerCase();
    return message.indexOf('timeout') >= 0 || message.indexOf('connect') >= 0
      || message.indexOf('refused') >= 0;
  }
}
