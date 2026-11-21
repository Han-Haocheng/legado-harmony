/**
 * 上游 help/http/SSLHelper.kt 的转写。
 *
 * 上游做两件事：
 *  1. unsafeTrustManager + unsafeSSLSocketFactory + unsafeHostnameVerifier：接受任意证书/主机名
 *     （HttpHelper 用它初始化 OkHttpClient，即全站不校验证书）；
 *  2. getSslSocketFactory(...) 三个重载：用自签证书 / BKS 双向认证构造 SSLContext。
 *
 * ArkTS 没有 SSLContext / X509TrustManager / KeyStore，平台 API 是静态配置：
 *  - 「接受任意证书 + 任意主机名」-> HttpRequestOptions.remoteValidation = 'skip'；
 *  - 「信任指定 CA 证书」       -> HttpRequestOptions.caPath（PEM/CRT 文件路径）；
 *  - 「BKS 双向认证」           -> 平台无对应能力（没有客户端证书库 API 的等价物）
 *                                => 显式建模为不支持，不静默成功。
 *
 * 为了让 HttpHelper 的 builder 调用点保持上游形状（.sslSocketFactory(factory, trustManager)），
 * 这里仍导出同名的标记对象；OkHttpClientBuilder 通过 SSLHelper.isUnsafe() 把它翻译成平台开关。
 */

/** 上游 X509TrustManager 的标记类型（只用于识别「不安全信任」） */
export class TrustManagerMarker {
  readonly unsafe: boolean;

  constructor(unsafe: boolean) {
    this.unsafe = unsafe;
  }
}

/** 上游 SSLSocketFactory 的标记类型 */
export class SslSocketFactoryMarker {
  readonly unsafe: boolean;

  constructor(unsafe: boolean) {
    this.unsafe = unsafe;
  }
}

/** 上游 SSLHelper.SSLParams：本端只保留 caPath 语义 */
export class SslParams {
  caPath: string = '';

  constructor(caPath: string) {
    this.caPath = caPath;
  }
}

/** 上游 unsafeTrustManager */
export const unsafeTrustManager: TrustManagerMarker = new TrustManagerMarker(true);

/** 上游 unsafeSSLSocketFactory */
export const unsafeSslSocketFactory: SslSocketFactoryMarker = new SslSocketFactoryMarker(true);

/** 上游 unsafeHostnameVerifier = HostnameVerifier { _, _ -> true } */
export const unsafeHostnameVerifier: boolean = true;

export class SSLHelper {
  /** 上游 X509TrustManager.checkServerTrusted 全部空实现 => 等价于平台 remoteValidation 'skip' */
  static readonly unsafeTrustManager: TrustManagerMarker = unsafeTrustManager;

  static readonly unsafeSSLSocketFactory: SslSocketFactoryMarker = unsafeSslSocketFactory;

  static readonly unsafeHostnameVerifier: boolean = unsafeHostnameVerifier;

  /** 识别上游的「不安全」标记：两个标记任一为 unsafe 即视为不校验证书 */
  static isUnsafe(factory: Object, trustManager: Object): boolean {
    if (factory instanceof SslSocketFactoryMarker) {
      const marker: SslSocketFactoryMarker = factory as SslSocketFactoryMarker;
      if (marker.unsafe) {
        return true;
      }
    }
    if (trustManager instanceof TrustManagerMarker) {
      const marker: TrustManagerMarker = trustManager as TrustManagerMarker;
      if (marker.unsafe) {
        return true;
      }
    }
    return false;
  }

  /**
   * 上游 getSslSocketFactory(vararg certificates: InputStream)：用指定证书做信任锚。
   * 本端把证书内容换成「已经落在沙箱里的 caPath」，平台按文件读 CA。
   */
  static getSslSocketFactory(caPath: string): SslParams | null {
    if (caPath.length === 0) {
      return null;
    }
    return new SslParams(caPath);
  }

  /**
   * 上游 getSslSocketFactory(bksFile, password, ...)：BKS 密钥库双向认证。
   * 平台没有 KeyStore/KeyManagerFactory 等价 API —— 显式抛错，不返回半成品。
   */
  static getMutualTlsSslSocketFactory(bksPath: string, password: string): SslParams | null {
    throw new Error('BKS 客户端密钥库双向认证在 @ohos.net.http 无对应能力: ' + bksPath);
  }

  /** 上游 getSslSocketFactory(trustManager: X509TrustManager)：等价于「用系统 CA」 */
  static getSslSocketFactoryWithTrustManager(trustManager: Object): SslParams | null {
    if (trustManager instanceof TrustManagerMarker) {
      const marker: TrustManagerMarker = trustManager as TrustManagerMarker;
      if (marker.unsafe) {
        return new SslParams('');
      }
    }
    return null;
  }
}
