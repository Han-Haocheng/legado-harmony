/**
 * 网络变化监听（逻辑层 B 档）。上游：
 * app/src/main/java/io/legado/app/receiver/NetworkChangedListener.kt（81 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：onNetworkChanged/(registered)；receiver（SDK < N 时惰性建 NetworkChangedReceiver）；
 * networkCallback（SDK >= N 时惰性建 ConnectivityManager.NetworkCallback，仅重写 onAvailable）；
 * register()/unRegister() 幂等门；inner class NetworkChangedReceiver（filter=CONNECTIVITY_ACTION，onReceive 触发回调）。
 *
 * 平台替身（B 档，登记 docs/known-deviations.md「其余逻辑根批 M-3（issue #734）」）：
 *  - android.content.Context + splitties.connectivityManager + android.os.Build.VERSION.SDK_INT
 *    → 构造注入 NetworkChangedHostPort（sdkInt/registerDefaultNetworkCallback/unregisterNetworkCallback/
 *      registerReceiver/unregisterReceiver）。上游构造形参 context 并入该端口。
 *  - 回调与广播两类分支的结构/惰性求值语义逐条保留（首次求值即定型，之后 SDK 值变化不再改分支，
 *    对应上游两个 by lazy）。
 *  - 动作名沿用上游 ConnectivityManager.CONNECTIVITY_ACTION（'android.net.conn.CONNECTIVITY_CHANGE'）。
 *    可证范围：注入假端口驱动 register/unRegister/onAvailable/onReceive 的调用序列与回调次数；
 *    失效范围：本批未绑定鸿蒙真实网络回调/公共事件（无常驻订阅实现，产品暂无调用点），
 *    不得据本文件宣称设备上能收到网络变化通知。
 */

/** 上游 ConnectivityManager.CONNECTIVITY_ACTION */
export const CONNECTIVITY_ACTION: string = 'android.net.conn.CONNECTIVITY_CHANGE';

/** 上游 Build.VERSION_CODES.N */
export const SDK_VERSION_N: number = 24;

/** 上游 android.net.Network 的最小承载（监听回调参数，本类不读其成员）。 */
export class NetworkHandle {
  readonly netId: number;

  constructor(netId: number) {
    this.netId = netId;
  }
}

/** 上游 android.content.Intent 的最小承载（onReceive 参数）。 */
export class NetworkChangedIntent {
  readonly action: string;

  constructor(action: string = '') {
    this.action = action;
  }
}

/** 上游 android.content.Context 的最小承载（onReceive 参数）。 */
export class NetworkChangedContext {
  readonly packageName: string;

  constructor(packageName: string = '') {
    this.packageName = packageName;
  }
}

/** 上游 IntentFilter 的最小承载（addAction 存动作序列）。 */
export class NetworkChangedIntentFilter {
  readonly actions: string[] = [];

  addAction(action: string): NetworkChangedIntentFilter {
    this.actions.push(action);
    return this;
  }
}

/** 上游 ConnectivityManager.NetworkCallback 的最小承载（上游只重写 onAvailable，onLost 继承基类空实现）。 */
export interface NetworkChangedCallback {
  onAvailable(network: NetworkHandle): void;
  onLost(network: NetworkHandle): void;
}

/** 上游匿名 NetworkCallback 的显式类实现：仅 onAvailable 触发回调，onLost 为空实现。 */
class NetworkChangedCallbackImpl implements NetworkChangedCallback {
  private readonly owner: NetworkChangedListener;

  constructor(owner: NetworkChangedListener) {
    this.owner = owner;
  }

  onAvailable(network: NetworkHandle): void {
    const changed: (() => void) | null = this.owner.onNetworkChanged;
    if (changed !== null) {
      changed();
    }
  }

  /** 上游未重写 onLost（基类空实现）：不触发回调。 */
  onLost(network: NetworkHandle): void {
  }
}

/** 平台端口：上游 Context.registerReceiver/unregisterReceiver + ConnectivityManager 默认网络回调 + Build.VERSION.SDK_INT。 */
export interface NetworkChangedHostPort {
  sdkInt(): number;
  registerDefaultNetworkCallback(callback: NetworkChangedCallback): void;
  unregisterNetworkCallback(callback: NetworkChangedCallback): void;
  registerReceiver(receiver: NetworkChangedReceiver, filter: NetworkChangedIntentFilter): void;
  unregisterReceiver(receiver: NetworkChangedReceiver): void;
}

/** 上游 inner class NetworkChangedReceiver : BroadcastReceiver()（持有外部监听者引用）。 */
export class NetworkChangedReceiver {
  readonly filter: NetworkChangedIntentFilter = new NetworkChangedIntentFilter().addAction(CONNECTIVITY_ACTION);
  private readonly owner: NetworkChangedListener;

  constructor(owner: NetworkChangedListener) {
    this.owner = owner;
  }

  onReceive(context: NetworkChangedContext, intent: NetworkChangedIntent): void {
    const callback: (() => void) | null = this.owner.onNetworkChanged;
    if (callback !== null) {
      callback();
    }
  }
}

export class NetworkChangedListener {
  onNetworkChanged: (() => void) | null = null;
  private registered: boolean = false;
  private readonly context: NetworkChangedHostPort;
  /** 对应上游 receiver: NetworkChangedReceiver? by lazy */
  private receiverLazy: NetworkChangedReceiver | null = null;
  private receiverLazyReady: boolean = false;
  /** 对应上游 networkCallback: ConnectivityManager.NetworkCallback? by lazy */
  private callbackLazy: NetworkChangedCallback | null = null;
  private callbackLazyReady: boolean = false;

  constructor(context: NetworkChangedHostPort) {
    this.context = context;
  }

  private networkCallback(): NetworkChangedCallback | null {
    if (!this.callbackLazyReady) {
      this.callbackLazyReady = true;
      if (this.context.sdkInt() >= SDK_VERSION_N) {
        this.callbackLazy = new NetworkChangedCallbackImpl(this);
      }
    }
    return this.callbackLazy;
  }

  private receiver(): NetworkChangedReceiver | null {
    if (!this.receiverLazyReady) {
      this.receiverLazyReady = true;
      if (this.context.sdkInt() < SDK_VERSION_N) {
        this.receiverLazy = new NetworkChangedReceiver(this);
      }
    }
    return this.receiverLazy;
  }

  register(): void {
    if (this.registered) {
      return;
    }
    if (this.context.sdkInt() >= SDK_VERSION_N) {
      const callback: NetworkChangedCallback | null = this.networkCallback();
      if (callback !== null) {
        this.context.registerDefaultNetworkCallback(callback);
        this.registered = true;
      }
    } else {
      const receiver: NetworkChangedReceiver | null = this.receiver();
      if (receiver !== null) {
        this.context.registerReceiver(receiver, receiver.filter);
        this.registered = true;
      }
    }
  }

  unRegister(): void {
    if (!this.registered) {
      return;
    }
    if (this.context.sdkInt() >= SDK_VERSION_N) {
      const callback: NetworkChangedCallback | null = this.networkCallback();
      if (callback !== null) {
        this.context.unregisterNetworkCallback(callback);
        this.registered = false;
      }
    } else {
      const receiver: NetworkChangedReceiver | null = this.receiver();
      if (receiver !== null) {
        this.context.unregisterReceiver(receiver);
        this.registered = false;
      }
    }
  }
}
