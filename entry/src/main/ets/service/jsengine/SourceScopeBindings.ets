/**
 * SourceScopeBindings — A2-A3（Goal #183）source-scope evalJS 的绑定/键组装（纯函数，零依赖可重放）。
 *
 * 上游对照（@ 2e2c63c）：
 *  - BaseSource.evalJS L333-343：bindings = {java, source, baseUrl, cookie, cache} + bindingsConfig；
 *    本端 java/cookie/cache 由 prelude 全局承载（JsPurePrelude），bindings 只注标量（baseUrl/infoMap/extra）。
 *  - BookSourceExtensions.kt L52-54：exploreKindsKey = md5Encode(bookSourceUrl + exploreUrl)；
 *    本端等价内容寻址 = FNV-1a（键不外泄给规则、仅内部缓存索引；磁盘键值与上游 md5 不通用——README §3）。
 *  - BookSourceExtensions.kt L74-79：jsStr 提取（@ 前缀 substring(4)；<js> substring(4, lastIndexOf("<"))）。
 *  - SharedJsScope.kt L39-41：scope 键 = md5Encode(jsLib)；L46-47 isJsonObject 形态。
 */

/** FNV-1a 32 位内容寻址（上游 md5Encode 键形的等价索引，README §3 偏差登记）。 */
export function fnv1aHex(text: string): string {
  let h: number = 0x811c9dc5;
  for (let i: number = 0; i < text.length; i++) {
    h = h ^ (text.charCodeAt(i) & 0xff);
    h = (h * 0x01000193) >>> 0;
  }
  let hex: string = (h >>> 0).toString(16);
  while (hex.length < 8) {
    hex = '0' + hex;
  }
  return hex;
}

/** 上游 BookSourceExtensions L52-54 键形（md5(bookSourceUrl+exploreUrl)）的等价索引。 */
export function exploreKindsKey(bookSourceUrl: string, exploreUrl: string): string {
  return fnv1aHex(bookSourceUrl + exploreUrl);
}

/** 上游 SharedJsScope L39-41 键形（md5Encode(jsLib)）的等价索引；jsLib 空 → null（上游 getScope 返回 null）。 */
export function sourceScopeKey(jsLib: string | null): string | null {
  if (jsLib === null) {
    return null;
  }
  return fnv1aHex(jsLib);
}

/** 上游 isJsonObject（utils 扩展）：parse 成对象且非数组。 */
export function isJsonObjectText(text: string): boolean {
  try {
    const parsed: Object = JSON.parse(text) as Object;
    return typeof parsed === 'object' && parsed !== null && !Array.isArray(parsed);
  } catch (e) {
    return false;
  }
}

/** 上游 BookSourceExtensions L74-79：@js: 前缀 / <js>…< 包裹的 jsStr 提取。 */
export function extractExploreJsStr(exploreUrl: string): string {
  if (exploreUrl.startsWith('@')) {
    return exploreUrl.substring(4);
  }
  return exploreUrl.substring(4, exploreUrl.lastIndexOf('<'));
}

/**
 * bindings JSON 组装：{baseUrl, infoMap, ...extra}。
 * 上游 BaseSource.evalJS bindings 的 java/source/cookie/cache 由 prelude 全局承载；
 * infoMap 上游是 InfoMap(sourceUrl): MutableMap（本端 JSON 对象形态——put/get 方法面缺口，README §3）。
 * extra 为 {result, page, key, sourceCtx, ...} 等调用点扩展绑定（上游 bindingsConfig 的等价位）。
 */
export function bindingsJson(baseUrl: string, infoMapJson: string | null, extraJson: string | null): string {
  const parts: string[] = [];
  parts.push('"baseUrl":' + JSON.stringify(baseUrl));
  if (infoMapJson !== null && isJsonObjectText(infoMapJson)) {
    parts.push('"infoMap":' + JSON.stringify(JSON.parse(infoMapJson)));
  } else {
    parts.push('"infoMap":null');
  }
  if (extraJson !== null && isJsonObjectText(extraJson)) {
    const extra: Record<string, Object> = JSON.parse(extraJson) as Record<string, Object>;
    const keys: string[] = Object.keys(extra);
    for (const k of keys) {
      const v: Object | null = extra[k];
      parts.push(JSON.stringify(k) + ':' + JSON.stringify(v));
    }
  }
  return '{' + parts.join(',') + '}';
}

/**
 * URL/规则级 evalJS 的扩展绑定 JSON（#276，bindingsJson 的 extra 段唯一出口）：
 * {sourceCtx:{name,sourceUrl,variable}, key, page, result}。
 * 上游 AnalyzeUrl.evalJS（L379-395）bindings = java(this)/baseUrl/cookie/cache/page/key/
 * speakText…/book/source/result —— 本端承载位：java/cookie/cache 走 prelude 宿主对象，baseUrl
 * 由 evalSourceJs 注入，source 以 {name, sourceUrl, variable} 标量投影进 sourceCtx（prelude
 * source 对象读），book/speakText 等实体位不绑（known-deviations 登记）。
 */
export function evalBindingsJson(sourceName: string, sourceUrl: string, variable: string,
  key: string | null, page: number | null, result: Object | null): string {
  const ctx: Record<string, Object> = {};
  ctx['name'] = sourceName;
  ctx['sourceUrl'] = sourceUrl;
  ctx['variable'] = variable;
  let json: string = '{"sourceCtx":' + JSON.stringify(ctx);
  if (key !== null && key !== undefined) {
    json += ',"key":' + JSON.stringify(key);
  }
  if (page !== null && page !== undefined) {
    json += ',"page":' + String(page);
  }
  if (typeof result === 'string') {
    json += ',"result":' + JSON.stringify(result as string);
  } else if (typeof result === 'number' || typeof result === 'boolean') {
    json += ',"result":' + String(result);
  } else if (result !== null && result !== undefined) {
    json += ',"result":' + JSON.stringify(result);
  }
  json += '}';
  return json;
}
