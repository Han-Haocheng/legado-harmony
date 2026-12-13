/**
 * BaseSource — 上游 data/entities/BaseSource.kt 的接口骨架（352 行，其中 6 个字段 + 25 个成员）。
 *
 * 上游形态：`interface BaseSource : JsExtensions`，被 BookSource / RssSource 等实现；字段是书源/订阅源的
 * 登录与请求配置，方法是 WebView 注入给书源 JS 用的运行时 API（`@JavascriptInterface`）。
 *
 * 依赖缺口（一次性列清；每个方法旁的 TODO 指明它缺哪一项）：
 *  1. `JsExtensions`：上游父接口，本端无 JS 扩展层 → 接口不声明 extends。
 *  2. `RhinoScriptEngine` / `ScriptBindings` / `buildScriptBindings` / `getShareScope`：JS 引擎与作用域
 *     未落地（本端 JS 走后续 JsBridge 设计）→ login / evalJS / getHeaderMap / getLoginInfoMap 无实现。
 *  3. `GSON` / `GSONStrict`：本端 JSON 用内置 JSON，没有 Gson 的宽松解析 + null 跳过语义。
 *  4. `CacheManager`：键值缓存（`loginHeader_*` / `userInfo_*` / `sourceVariable_*` / `v_*`）未落地。
 *  5. `CookieStore` / `SymmetricCryptoAndroid` / `AppConst.androidId`：Cookie 存储、AES 用户信息加密、
 *     设备标识均未落地（用户信息按上游用 AES 加密后落缓存）。
 *  6. `AppLog` / `error()` / `isMainThread` / `runBlocking`：日志与线程语义未落地。
 *  7. `updateConcurrentRate` / `clearExploreKindsCache`：并发率写回与发现缓存刷新依赖未被移植的 help 层。
 *  8. `@JavascriptInterface`：Android WebView 注入注解，本端无该机制，注解一律不搬（不加注释性替身）。
 *
 * 已可直接用的纯计算：上游 getLoginJs() 的三种前缀解析在下方导出为 baseSourceLoginJs（无依赖）。
 */
export interface BaseSource {
  /** 并发率 */
  concurrentRate: string | null;
  /** 登录地址 */
  loginUrl: string | null;
  /** 登录 UI */
  loginUi: string | null;
  /** 请求头规则 */
  header: string | null;
  /** 启用 cookieJar */
  enabledCookieJar: boolean | null;
  /** js 库 */
  jsLib: string | null;

  getTag(): string;

  getKey(): string;

  /** 上游默认实现 `return this`：实现类直接返回自身即可，无需 TODO。 */
  getSource(): BaseSource | null;

  /** TODO(依赖 RhinoScriptEngine): 上游 login() 把 loginJs 包成 `login.apply(this)` 的脚本后 evalJS。 */
  login(): void;

  /** TODO(依赖 RhinoScriptEngine + GSONStrict + GSON + AppLog + AppConst.UA_NAME):
   *  上游 getHeaderMap(userAgent, hasLoginHeader) 先按 @js:/<js> 求值 header 规则，再宽松/严格两遍 JSON 解析，
   *  最后补 UA 与登录头。 */
  getHeaderMap(userAgent: string, hasLoginHeader?: boolean): Map<string, string>;

  /** TODO(依赖 CacheManager): 上游从缓存读 `loginHeader_${getKey()}`。 */
  getLoginHeader(): string | null;

  /** TODO(依赖 CacheManager + GSON): 上游 getLoginHeader 解析成 Map。 */
  getLoginHeaderMap(): Map<string, string> | null;

  /** TODO(依赖 GSON + CookieStore + CacheManager): 上游写登录头，并把 Cookie 交给 CookieStore.replaceCookie。 */
  putLoginHeader(header: string): void;

  /** TODO(依赖 CacheManager + CookieStore): 上游删缓存键与 Cookie。 */
  removeLoginHeader(): void;

  /** TODO(依赖 CacheManager + SymmetricCryptoAndroid + AppConst.androidId + AppLog):
   *  上游用 androidId 前 16 字节作 AES 密钥解密 `userInfo_*`。 */
  getLoginInfo(): string | null;

  /** TODO(依赖 evalJS + GSON + RowUi): 上游 getLoginInfoMap 在无缓存时按 loginUi 规则求值、过滤 button、写回缓存。 */
  getLoginInfoMap(): Map<string, string>;

  /** TODO(依赖 CacheManager + SymmetricCryptoAndroid + AppConst.androidId + AppLog): 上游 AES 加密后落缓存。 */
  putLoginInfo(info: string): boolean;

  /** TODO(依赖 CacheManager): 上游删 `userInfo_*`。 */
  removeLoginInfo(): void;

  /** TODO(依赖 CacheManager): 上游 setVariable 写/删 `sourceVariable_*`。 */
  setVariable(variable: string | null): void;

  /** TODO(依赖 CacheManager): 上游 putVariable 与 setVariable 同实现（历史重载），需保持两者一致。 */
  putVariable(variable: string | null): void;

  /** TODO(依赖 CacheManager): 上游先取临时变量，再回落缓存 `sourceVariable_*`，都没有返回空串。 */
  getVariable(): string;

  /** 上游默认实现为空方法（无依赖），实现类可空实现。 */
  setTemporaryVariable(variable: string | null): void;

  /** 上游默认实现返回 null（无依赖）。 */
  getTemporaryVariable(): string | null;

  /** TODO(依赖 CacheManager): 上游 put(key,value) 写 `v_${getKey()}_${key}` 并回传 value。 */
  put(key: string, value: string): string;

  /** TODO(依赖 CacheManager): 上游 get(key) 读 `v_${getKey()}_${key}`，缺失返回空串。 */
  get(key: string): string;

  /** TODO(依赖 clearExploreKindsCache + isMainThread + runBlocking): 上游要求后台线程，主线程直接 error。 */
  refreshExplore(): void;

  /** TODO(依赖 remove(jsLib) + isMainThread + runBlocking): 上游刷新 JS 库，同样要求后台线程。 */
  refreshJSLib(): void;

  /** TODO(依赖 updateConcurrentRate): 上游把并发率写回书源（help 层未移植）。 */
  putConcurrent(value: string): void;

  /** 上游 evalJS 的本端实现路径（A2-A3，Goal #183）：bindings 组装 = SourceScopeBindings、求值 =
   *  SourceScopeEvaluator（service/jsengine，常驻 runtime 全局承载共享 scope）；实现方
   *  （BookSource / RssSource）委托该入口，不再显式抛错。 */
  evalJS(jsStr: string, bindingsConfig?: () => void): Object | null;
}

/**
 * 上游 BaseSource.getLoginJs() 的等价实现（纯字符串解析，无依赖）：
 *  - null → null
 *  - "@js:" 前缀 → 去掉前 4 字符
 *  - "<js>" 前缀 → 取 4 到最后一个 "<" 之间
 *  - 否则原样返回
 */
export function baseSourceLoginJs(loginUrl: string | null): string | null {
  if (loginUrl === null) {
    return null;
  }
  if (loginUrl.startsWith('@js:')) {
    return loginUrl.substring(4);
  }
  if (loginUrl.startsWith('<js>')) {
    return loginUrl.substring(4, loginUrl.lastIndexOf('<'));
  }
  return loginUrl;
}
