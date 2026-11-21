/**
 * 上游 help/http/Cronet.kt 的转写。
 *
 * 上游：Cronet 是 Android 上的 libcronet.so（带 QUIC/HTTP3 的 Chromium 网络栈），
 * 通过 lib/cronet/CronetInterceptor 作为一个 okhttp 拦截器插入。Cronet.loader 为 null 或
 * install() 返回 false 时不启用 —— 也就是说上游本身就把 Cronet 当作可选加速层。
 *
 * 鸿蒙端：没有 Cronet 发行物，@ohos.net.http 已经就是系统网络栈（带 HTTP/2 与连接复用），
 * 因此 loader 恒为 null、interceptor 恒为 null。这不是「假装实现」，而是**能力不具备**：
 * HttpHelper 里 `cacheSettingsGateway.currentSettings.cronetEnabled` 打开时，
 * loader?.install() == null != true 的分支本端会走「不装 cronet 拦截器」，与上游在未下载
 * Cronet 的首次启动行为完全一致。
 */
import { Interceptor } from './Interceptor';

export interface LoaderInterface {
  install(): boolean;

  preDownload(): void;
}

export class Cronet {
  /** 上游 by lazy { CronetLoader }：本端没有对应实现 */
  static loader(): LoaderInterface | null {
    return null;
  }

  static preDownload(): void {
    const loader: LoaderInterface | null = Cronet.loader();
    if (loader === null) {
      return;
    }
    loader.preDownload();
  }

  /** 上游 by lazy { CronetInterceptor(cookieJar) } */
  static interceptor(): Interceptor | null {
    return null;
  }
}
