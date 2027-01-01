/**
 * L3 宿主分发器：JS 的 java.* 调用在 Worker 线程上同步落到这里。
 *
 * 链路（真机已验证同线程可行）：
 *   JS(java.getString) -> QuickJS C 函数 __hostCall(method, argsJson)
 *   -> napi_call_function -> 本类 invoke() -> JSON 信封 -> 回到 JS
 *
 * 线程约束（真机实测：跨线程调用捕获的 env 会直接 abort 进程）：
 *   本类必须与 JS 引擎在同一个 Worker 线程上实例化，且它引用的引擎对象
 *   （JsHostEngineCallbacks）也必须是该线程上的对象。**不要**把主线程的
 *   AnalyzeRule 传进来——那是跨线程，进程会死。
 *
 * 分层：
 *   P 纯计算 -> 有 ArkTS 唯一真源的在这里实现（toNumChapter/randomUUID/htmlFormat/t2s/s2t）；
 *               纯字节类留在 JS prelude（见 JsPurePrelude.ets）。
 *   C 加密    -> ArkTS 的 cryptoFramework 是 async-only，无法在同步回调里 await，
 *               所以这一层不能用 ArkTS 实现（见 docs/L3-HOST-BRIDGE.md §4）。
 *   E 引擎回调 -> 由 {@link JsHostEngineCallbacks} 注入，接线在上层（AnalyzeRule 侧）。
 */
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { StringUtils } from '../../utils/StringUtils';
import { CacheManager, WebCacheManager } from '../../help/CacheManager';
import { CookieStore } from '../../help/http/CookieStore';
import { formatKeepImg } from '../../utils/HtmlFormatter';
import { ChineseUtils } from '../../utils/ChineseUtils';
import { Debug } from '../../model/Debug';
import { ajaxBodyOf, connectResponseOf, currentSyncHttpClient } from './JsSyncHttpClient';
import { Logger } from '../../utils/AppLog';
import { JsHostCallbacks } from '@legado/jsengine';

const DOMAIN: number = 0x4a34;
const TAG: string = 'JsHostBridge';

/** 上游 AppPattern.titleNumPattern。 */
const TITLE_NUM_PATTERN: RegExp = new RegExp('(第)(.+?)(章)');

/** 上游 JsExtensions.toNumChapter 的下游：StringUtils.stringToInt（utils/StringUtils.ets 的 canonical）。 */
export function numChapterOf(s: string | null): string | null {
  if (s === null || s === undefined) {
    return null;
  }
  const match: RegExpExecArray | null = TITLE_NUM_PATTERN.exec(s);
  if (match !== null) {
    const intStr: number = StringUtils.stringToInt(match[2]);
    return match[1] + intStr + match[3];
  }
  return s;
}

/** 宿主信封里的错误体：n=name, m=message, s=stack。 */
export class JsHostError {
  n: string = 'Error';
  m: string = '';
  s: string = '';
}

/** 宿主信封：ok=true 带 v；ok=false 带 e。 */
export class JsHostEnvelope {
  ok: boolean = false;
  v: Object | null = null;
  e: JsHostError | null = null;
}

/** JS 错误体 -> 异常（保留 name/message/stack）。 */
export function hostErrorOf(e: Object | null, fallback: string): JsHostError {
  const out = new JsHostError();
  out.m = fallback;
  if (e === null || e === undefined) {
    return out;
  }
  try {
    const anyErr = e as Error;
    if (typeof anyErr.message === 'string' && anyErr.message.length > 0) {
      out.m = anyErr.message;
    }
    if (typeof anyErr.name === 'string' && anyErr.name.length > 0) {
      out.n = anyErr.name;
    }
    if (typeof anyErr.stack === 'string') {
      out.s = anyErr.stack;
    }
  } catch (inner) {
    // 保留 fallback
  }
  return out;
}

/**
 * E 类（引擎回调）接入点。实现方必须是**同一个 Worker 线程**上的对象；
 * 返回值必须可 JSON 化（元素类统一用 outerHtml 字符串，见 L2 的约定）。
 */
export interface JsHostEngineCallbacks {
  getString(rule: string): Object | null;
  getStringList(rule: string): Object | null;
  getElement(rule: string): Object | null;
  getElements(rule: string): Object | null;
  setContent(content: string | null): void;
  put(key: string | null, value: Object | null): void;
  get(key: string | null): Object | null;
  evalJS(jsStr: string | null, result: string | null): Object | null;
  getSource(): Object | null;
  getTag(): Object | null;
}

/** C 类（加密）接入点：等原生实现落地后由 native 层替换，见类注释。 */
export interface JsCryptoCallbacks {
  digest(algo: string, data: number[]): number[];
  hmac(algo: string, key: number[], data: number[]): number[];
}

/** 引擎 Worker 内的当前书源上下文（#276：prelude source 宿主面的承载位；Worker 串行求值，无线程竞争）。 */
export class JsSourceCtx {
  name: string = '';
  sourceUrl: string = '';
  variable: string = '';
}

export class JsHostBridge implements JsHostCallbacks {
  private static engine: JsHostEngineCallbacks | null = null;
  private static crypto: JsCryptoCallbacks | null = null;
  /** 当前求值的书源上下文（Worker 主线程在每次 EVAL 前装载；无 sourceCtx 键时置 null，不残留）。 */
  private static sourceCtx: JsSourceCtx | null = null;
  private static calls: number = 0;
  private static failures: number = 0;

  /** 上层接线：把 AnalyzeRule（或它的 Worker 侧代理）装进来。 */
  static setEngineCallbacks(engine: JsHostEngineCallbacks | null): void {
    JsHostBridge.engine = engine;
  }

  static setCryptoCallbacks(crypto: JsCryptoCallbacks | null): void {
    JsHostBridge.crypto = crypto;
  }

  /** Worker 主线程在每次 EVAL 前装载（bindings 的 sourceCtx 键；无则 null —— 避免 stale）。 */
  static setSourceContext(ctx: JsSourceCtx | null): void {
    JsHostBridge.sourceCtx = ctx;
  }

  /** 从 bindingsJson 抽取 sourceCtx（#276）：缺/坏 → null，保证每次求值不残留上一条的上下文。 */
  static parseSourceCtx(bindingsJson: string): JsSourceCtx | null {
    if (bindingsJson === null || bindingsJson === undefined || bindingsJson.length === 0) {
      return null;
    }
    try {
      const parsed: Object = JSON.parse(bindingsJson) as Object;
      if (parsed === null || typeof parsed !== 'object') {
        return null;
      }
      const record: Record<string, Object> = parsed as Record<string, Object>;
      const raw: Object | null = record['sourceCtx'] === undefined ? null : record['sourceCtx'];
      if (raw === null || typeof raw !== 'object') {
        return null;
      }
      const fields: Record<string, Object> = raw as Record<string, Object>;
      const out: JsSourceCtx = new JsSourceCtx();
      out.name = typeof fields['name'] === 'string' ? fields['name'] as string : '';
      out.sourceUrl = typeof fields['sourceUrl'] === 'string' ? fields['sourceUrl'] as string : '';
      out.variable = typeof fields['variable'] === 'string' ? fields['variable'] as string : '';
      return out;
    } catch (e) {
      return null;
    }
  }

  static statsJson(): string {
    return '{"calls":' + JsHostBridge.calls + ',"failures":' + JsHostBridge.failures + '}';
  }

  static resetStats(): void {
    JsHostBridge.calls = 0;
    JsHostBridge.failures = 0;
  }

  /**
   * NAPI 回调入口：method + 参数 JSON 数组 -> 结果信封 JSON。
   * 绝不抛异常给原生层（异常会变成 NAPI pending exception，语义更差）。
   */
  invoke(method: string, argsJson: string): string {
    JsHostBridge.calls++;
    const env = new JsHostEnvelope();
    try {
      const args: Object[] = JsHostBridge.parseArgs(argsJson);
      env.v = this.dispatch(method, args);
      env.ok = true;
      return JSON.stringify(env);
    } catch (e) {
      JsHostBridge.failures++;
      env.ok = false;
      env.e = hostErrorOf(e as Object, 'java.' + method + ' failed');
      return JSON.stringify(env);
    }
  }

  private static parseArgs(argsJson: string): Object[] {
    if (argsJson === null || argsJson === undefined || argsJson.length === 0) {
      return [];
    }
    const parsed: Object = JSON.parse(argsJson) as Object;
    if (!Array.isArray(parsed)) {
      return [parsed];
    }
    return parsed as Object[];
  }

  private static argStr(args: Object[], i: number): string | null {
    if (i >= args.length) {
      return null;
    }
    const v: Object = args[i];
    if (v === null || v === undefined) {
      return null;
    }
    if (typeof v === 'string') {
      return v as string;
    }
    return String(v);
  }

  private static argBytes(args: Object[], i: number): number[] {
    if (i >= args.length) {
      return [];
    }
    const v: Object = args[i];
    if (v === null || v === undefined) {
      return [];
    }
    if (!Array.isArray(v)) {
      return [];
    }
    const items: Object[] = v as Object[];
    const out: number[] = [];
    for (const item of items) {
      out.push(typeof item === 'number' ? item as number : 0);
    }
    return out;
  }

  /** 未接入时的统一失败形状：名字带 L3，上层可统计。 */
  private static notWired(what: string): Error {
    const err = new Error('L3 未实现: ' + what);
    err.name = 'JsL3UnsupportedError';
    return err;
  }

  private requireEngine(): JsHostEngineCallbacks {
    const engine = JsHostBridge.engine;
    if (engine === null) {
      throw JsHostBridge.notWired('引擎回调未接入（JsHostBridge.setEngineCallbacks）');
    }
    return engine;
  }

  private requireCrypto(): JsCryptoCallbacks {
    const crypto = JsHostBridge.crypto;
    if (crypto === null) {
      throw JsHostBridge.notWired('加密未接入（native OH_Crypto* 落地后由 JsHostBridge.setCryptoCallbacks 注入）');
    }
    return crypto;
  }

  private dispatch(method: string, args: Object[]): Object | null {
    // ---- P 纯计算：有 ArkTS 唯一真源的几条 ----
    if (method === 'toNumChapter') {
      return numChapterOf(JsHostBridge.argStr(args, 0));
    }
    if (method === 'randomUUID') {
      return util.generateRandomUUID(true);
    }
    if (method === 'htmlFormat') {
      return formatKeepImg(JsHostBridge.argStr(args, 0));
    }
    if (method === 't2s') {
      return ChineseUtils.t2s(JsHostBridge.argStr(args, 0) as string);
    }
    if (method === 's2t') {
      return ChineseUtils.s2t(JsHostBridge.argStr(args, 0) as string);
    }
    // ---- P 纯计算：摘要 / HMAC（算法表跟 MessageDigest/Mac 一致）----
    if (method === 'digestHex') {
      const bytes = this.requireCrypto().digest(JsHostBridge.argStr(args, 1) as string,
        JsHostBridge.utf8(JsHostBridge.argStr(args, 0)));
      return JsHostBridge.hex(bytes);
    }
    if (method === 'digestBase64Str') {
      const bytes = this.requireCrypto().digest(JsHostBridge.argStr(args, 1) as string,
        JsHostBridge.utf8(JsHostBridge.argStr(args, 0)));
      return JsHostBridge.base64(bytes);
    }
    if (method === 'HMacHex') {
      const bytes = this.requireCrypto().hmac(JsHostBridge.argStr(args, 1) as string,
        JsHostBridge.utf8(JsHostBridge.argStr(args, 2)), JsHostBridge.utf8(JsHostBridge.argStr(args, 0)));
      return JsHostBridge.hex(bytes);
    }
    if (method === 'HMacBase64') {
      const bytes = this.requireCrypto().hmac(JsHostBridge.argStr(args, 1) as string,
        JsHostBridge.utf8(JsHostBridge.argStr(args, 2)), JsHostBridge.utf8(JsHostBridge.argStr(args, 0)));
      return JsHostBridge.base64(bytes);
    }
    // ---- E 引擎回调 ----
    if (method === 'getString') {
      return this.requireEngine().getString(JsHostBridge.argStr(args, 0) as string);
    }
    if (method === 'getStringList') {
      return this.requireEngine().getStringList(JsHostBridge.argStr(args, 0) as string);
    }
    if (method === 'getElement') {
      return this.requireEngine().getElement(JsHostBridge.argStr(args, 0) as string);
    }
    if (method === 'getElements') {
      return this.requireEngine().getElements(JsHostBridge.argStr(args, 0) as string);
    }
    if (method === 'setContent') {
      this.requireEngine().setContent(JsHostBridge.argStr(args, 0));
      return null;
    }
    if (method === 'put') {
      this.requireEngine().put(JsHostBridge.argStr(args, 0), args.length > 1 ? args[1] : null);
      return null;
    }
    if (method === 'get') {
      return this.requireEngine().get(JsHostBridge.argStr(args, 0));
    }
    if (method === 'evalJS') {
      return this.requireEngine().evalJS(JsHostBridge.argStr(args, 0), JsHostBridge.argStr(args, 1));
    }
    if (method === 'getSource') {
      return this.requireEngine().getSource();
    }
    if (method === 'getTag') {
      return this.requireEngine().getTag();
    }

    // ---- Cache 宿主面（上游 cache.* = WebCacheManager 同款 @JavascriptInterface 门面）----
    if (method === 'cache.put') {
      const v1: string | null = JsHostBridge.argStr(args, 1);
      WebCacheManager.put(JsHostBridge.argStr(args, 0) as string, v1 === null ? '' : v1,
        args.length > 2 && typeof args[2] === 'number' ? args[2] as number : 0);
      return null;
    }
    if (method === 'cache.putMemory') {
      const v1: string | null = JsHostBridge.argStr(args, 1);
      WebCacheManager.putMemory(JsHostBridge.argStr(args, 0) as string, v1 === null ? '' : v1);
      return null;
    }
    if (method === 'cache.getFromMemory') {
      return WebCacheManager.getFromMemory(JsHostBridge.argStr(args, 0) as string);
    }
    if (method === 'cache.deleteMemory') {
      WebCacheManager.deleteMemory(JsHostBridge.argStr(args, 0) as string);
      return null;
    }
    if (method === 'cache.get') {
      const onlyDisk: boolean = args.length > 1 && typeof args[1] === 'boolean' ? args[1] as boolean : false;
      return WebCacheManager.get(JsHostBridge.argStr(args, 0) as string, onlyDisk);
    }
    if (method === 'cache.getInt') {
      const raw: string | null = CacheManager.get(JsHostBridge.argStr(args, 0) as string, true);
      if (raw === null) {
        return null;
      }
      const n: number = parseInt(raw, 10);
      return isNaN(n) ? null : n;
    }
    if (method === 'cache.getLong') {
      const raw: string | null = CacheManager.get(JsHostBridge.argStr(args, 0) as string, true);
      if (raw === null) {
        return null;
      }
      const n: number = parseInt(raw, 10);
      return isNaN(n) ? null : n;
    }
    if (method === 'cache.getDouble') {
      const raw: string | null = CacheManager.get(JsHostBridge.argStr(args, 0) as string, true);
      if (raw === null) {
        return null;
      }
      const n: number = parseFloat(raw);
      return isNaN(n) ? null : n;
    }
    if (method === 'cache.getFloat') {
      const raw: string | null = CacheManager.get(JsHostBridge.argStr(args, 0) as string, true);
      if (raw === null) {
        return null;
      }
      const n: number = parseFloat(raw);
      return isNaN(n) ? null : n;
    }
    if (method === 'cache.getByteArray') {
      return CacheManager.getByteArray(JsHostBridge.argStr(args, 0) as string);
    }
    if (method === 'cache.putFile') {
      const v1: string | null = JsHostBridge.argStr(args, 1);
      WebCacheManager.putFile(JsHostBridge.argStr(args, 0) as string, v1 === null ? '' : v1,
        args.length > 2 && typeof args[2] === 'number' ? args[2] as number : 0);
      return null;
    }
    if (method === 'cache.getFile') {
      return WebCacheManager.getFile(JsHostBridge.argStr(args, 0) as string);
    }
    if (method === 'cache.delete') {
      CacheManager.delete(JsHostBridge.argStr(args, 0) as string);
      return null;
    }
    // ---- Cookie 宿主面（A2-F2：上游 java.getCookie(tag[,key]) → CookieStore 同步面）----
    if (method === 'getCookie') {
      const store: CookieStore = CookieStore.instance();
      const tag: string = JsHostBridge.argStr(args, 0) as string;
      const key: string | null = args.length > 1 ? JsHostBridge.argStr(args, 1) : null;
      return key === null ? store.getCookieSync(tag) : store.getKeySync(tag, key);
    }
    // ---- Source 宿主面（#276：上游 bindings["source"] = BaseSource；上下文由 Worker 主线程装载）----
    if (method === 'source.getTag') {
      const ctx: JsSourceCtx | null = JsHostBridge.sourceCtx;
      return ctx === null ? '' : ctx.name;
    }
    if (method === 'source.getVariable') {
      const ctx: JsSourceCtx | null = JsHostBridge.sourceCtx;
      return ctx === null ? '' : ctx.variable;
    }
    if (method === 'source.setVariable') {
      throw JsHostBridge.notWired('source.setVariable：Worker 侧无法同步写主线程 BookSource 内存变量（跨线程），本批显式不支持');
    }
    if (method === 'source.getLoginInfoMap' || method === 'source.getLoginHeaderMap' ||
      method === 'source.getHeaderMap' || method === 'source.exploreKind' ||
      method === 'source.exploreKindScreen') {
      throw JsHostBridge.notWired(method + '：需要 BaseSource 实体方法面（Worker 不可穿透），本批显式不支持');
    }
    // ---- Cookie 对象宿主面（#276：上游 bindings["cookie"] = CookieStore 的 JS 面）----
    if (method === 'cookie.getCookieMap') {
      return JsHostBridge.cookieMapOf(CookieStore.instance().getCookieSync(JsHostBridge.argStr(args, 0) as string));
    }
    if (method === 'cookie.setCookie' || method === 'cookie.removeCookie') {
      throw JsHostBridge.notWired(method + '：CookieStore 写面是异步 DB（Worker 同步回调不可达），本批显式不支持');
    }
    // ---- Log 宿主面（A2-F3：上游 log/logType，JsExtensions.kt L1128-1146）----
    // log(msg)：Debug.log（无源路径；E 类 getSource 接线后改走 getKey 前缀）+ AppLog.putDebug 等价物（环形缓冲）+ 返回原值。
    // 上游 AppLog.putDebug("${getTag() ?: "源"}调试输出: $msg") 的缺省前缀形态照抄。
    if (method === 'log') {
      const raw: Object | null = args.length > 0 ? args[0] : null;
      const text: string = JsHostBridge.argStr(args, 0) ?? '';
      Debug.logMessage(text);
      Logger.info('源调试输出: ' + text);
      return raw;
    }
    // ---- 网络宿主面（A2-F4：上游 ajax/connect/get/post/head，JsExtensions.kt L107-135/L180-218/L504-586）----
    // 同步后端未注入 → 显式 notWired（上游失败语义是返回错误文本，但那是 transport 层；
    // 结构性缺失必须区分出来，不做假成功）。ajax 失败返回错误文本（上游 stackTraceStr 位）；
    // connect/get/post/head 返回 {url, body, status}（上游 StrResponse / Connection.Response 的字段访问形态）。
    if (method === 'ajax' || method === 'connect' || method === 'get' || method === 'post' || method === 'head') {
      const client = currentSyncHttpClient();
      if (client === null) {
        throw JsHostBridge.notWired('同步网络后端未接线（installSyncHttpClient；设备侧 F4b）');
      }
      const urlStr: string = JsHostBridge.argStr(args, 0) ?? '';
      const isPost: boolean = method === 'post';
      // 上游签名：post(urlStr, body, headers[, timeout])——body 在 headers 前；get/head 无 body。
      const bodyStr: string | null = isPost && args.length > 1 && typeof args[1] === 'string' ? args[1] as string : null;
      const headerArg: Object | null = isPost ? (args.length > 2 ? args[2] : null) : (args.length > 1 ? args[1] : null);
      const timeoutArg: Object | null = isPost ? (args.length > 3 ? args[3] : null) : (args.length > 2 ? args[2] : null);
      const headerJson: string | null = headerArg === null || headerArg === undefined ? null
        : (typeof headerArg === 'string' ? headerArg as string : JSON.stringify(headerArg));
      const callTimeoutMs: number | null = typeof timeoutArg === 'number' ? timeoutArg as number : null;
      const httpMethod: string = method === 'ajax' || method === 'connect' ? 'GET' : method.toUpperCase();
      const resp = client.request(httpMethod, urlStr, headerJson, bodyStr, callTimeoutMs);
      if (method === 'ajax') {
        return ajaxBodyOf(resp);
      }
      const packed = connectResponseOf(resp);
      // 显式类型实例返回（ArkTS 禁对象字面量）：packed 即 JsSyncHttpResponse，字段访问语义 resp.url/body/status 照旧。
      return packed;
    }
    // ---- W：提示（Worker 无 UI，落日志）----
    if (method === 'toast' || method === 'longToast') {
      hilog.info(DOMAIN, TAG, 'java.%{public}s: %{public}s', method, JsHostBridge.argStr(args, 0));
      return null;
    }
    // ---- C 加密：ArkTS 侧只有 async 的 cryptoFramework，同步路径走 native ----
    if (method === 'sym.create' || method === 'sym.setIv' || method === 'sym.encrypt' ||
      method === 'sym.decrypt' || method === 'sym.encryptBase64' || method === 'sym.encryptHex' ||
      method === 'sym.encryptStr' || method === 'sym.decryptStr' || method === 'sym.decryptHex' ||
      method === 'sym.decryptBase64' || method === 'asym.create' || method === 'sign.create') {
      throw JsHostBridge.notWired('对称/非对称加密（' + method + '）：ArkTS cryptoFramework 是 async-only');
    }
    throw JsHostBridge.notWired('java.' + method);
  }

  /** 上游 CookieStore.cookieToMap 的等价拆分（分号分段 + 首个 = 切键值；不做 URLDecoder —— 偏差登记）。 */
  private static cookieMapOf(raw: string): Record<string, string> {
    const record: Record<string, string> = {};
    const parts: string[] = raw.split(';');
    for (const part of parts) {
      const eq: number = part.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      const key: string = part.substring(0, eq).trim();
      const value: string = part.substring(eq + 1).trim();
      if (key.length > 0) {
        record[key] = value;
      }
    }
    return record;
  }

  // ---- 编解码小工具（宿主侧只用于 digest/hmac 的输入输出）----
  private static utf8(s: string | null): number[] {
    if (s === null || s === undefined) {
      return [];
    }
    const out: number[] = [];
    for (let i = 0; i < s.length; i++) {
      const c: number = s.charCodeAt(i);
      if (c < 0x80) {
        out.push(c);
      } else if (c < 0x800) {
        out.push(0xC0 | (c >> 6), 0x80 | (c & 0x3F));
      } else if (c >= 0xD800 && c <= 0xDBFF && i + 1 < s.length) {
        const c2: number = s.charCodeAt(i + 1);
        const cp: number = 0x10000 + ((c - 0xD800) << 10) + (c2 - 0xDC00);
        out.push(0xF0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3F), 0x80 | ((cp >> 6) & 0x3F), 0x80 | (cp & 0x3F));
        i++;
      } else {
        out.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F));
      }
    }
    return out;
  }

  private static hex(bytes: number[]): string {
    const HEX: string = '0123456789abcdef';
    let out: string = '';
    for (const b of bytes) {
      const v: number = b & 0xFF;
      out += HEX.charAt(v >>> 4) + HEX.charAt(v & 0x0F);
    }
    return out;
  }

  private static base64(bytes: number[]): string {
    const STD: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    let out: string = '';
    let i: number = 0;
    for (; i + 2 < bytes.length; i += 3) {
      const b0: number = bytes[i] & 0xFF;
      const b1: number = bytes[i + 1] & 0xFF;
      const b2: number = bytes[i + 2] & 0xFF;
      out += STD.charAt(b0 >> 2) + STD.charAt(((b0 & 0x03) << 4) | (b1 >> 4)) +
        STD.charAt(((b1 & 0x0F) << 2) | (b2 >> 6)) + STD.charAt(b2 & 0x3F);
    }
    const rest: number = bytes.length - i;
    if (rest === 1) {
      const x0: number = bytes[i] & 0xFF;
      out += STD.charAt(x0 >> 2) + STD.charAt((x0 & 0x03) << 4) + '==';
    } else if (rest === 2) {
      const y0: number = bytes[i] & 0xFF;
      const y1: number = bytes[i + 1] & 0xFF;
      out += STD.charAt(y0 >> 2) + STD.charAt(((y0 & 0x03) << 4) | (y1 >> 4)) +
        STD.charAt((y1 & 0x0F) << 2) + '=';
    }
    return out;
  }
}
