/**
 * WebView cookie 桥：上游 CookieManager.applyToWebView / CookieStore.removeCookie 里直接调
 * android.webkit.CookieManager。
 *
 * 鸿蒙端的对应物是 @ohos.web.webview 的 WebCookieManager（ArkWeb）。它属于平台 WebView 域，
 * 不在 help/http 的依赖范围里，所以这里只留接口 + 注册点：
 *  - ArkWeb 侧实现 WebViewCookieBridge（setCookie/removeCookie/removeSessionCookies）；
 *  - 宿主启动时 installWebViewCookieBridge(...)；
 *  - help/http 内部只通过本接口调用，未注册时是明确的 no-op（不会假装成功）。
 */
export interface WebViewCookieBridge {
  /** 对应 CookieManager.getInstance().setCookie(baseUrl, cookie) */
  setCookie(baseUrl: string, cookie: string): void;

  /** 对应 CookieManager.getInstance().removeCookie(url) */
  removeCookie(url: string): void;

  /** 对应 CookieManager.getInstance().removeSessionCookies(null) */
  removeSessionCookies(): void;
}

let currentBridge: WebViewCookieBridge | null = null;

export function installWebViewCookieBridge(bridge: WebViewCookieBridge | null): void {
  currentBridge = bridge;
}

export function webViewCookieBridge(): WebViewCookieBridge | null {
  return currentBridge;
}
