// Kotlin 源: HtmlFormatter.kt 的两个 boundary 依赖（本批不做完整迁移）：
//   AnalyzeUrl.paramPattern  app/src/main/java/io/legado/app/model/analyzeRule/AnalyzeUrl.kt:799
//   NetworkUtils.getAbsoluteURL(URL?, String)
//     app/src/main/java/io/legado/app/utils/NetworkUtils.kt:180
//
// 评估阶段已确认可用 --manual-extractions stub 编译同一份 Kotlin 最小集；这里保持与 stub
// 等价的最小切片，并把「完整 NetworkUtils」留给平台侧注入。golden 只覆盖 baseURL == null
// （EPUB 正文路径 redirectUrl 恒为 null）与非空 base 的简单相对路径。

/** AnalyzeUrl.paramPattern = Regex("\\s*,\\s*(?=\\{)")；\\s 按 JVM 语义展开为 ASCII。 */
const PARAM_PATTERN_SOURCE: string = "[ \\t\\n\\u000B\\f\\r]*,[ \\t\\n\\u000B\\f\\r]*(?=\\{)";

export const PARAM_PATTERN: RegExp = new RegExp(PARAM_PATTERN_SOURCE);

/** Kotlin String.trim() 的等价裁剪（Kotlin Char.isWhitespace = Java isWhitespace || isSpaceChar）。 */
function kotlinTrim(value: string): string {
  let start: number = 0;
  let end: number = value.length;
  while (start < end && isKotlinWhitespace(value.charCodeAt(start))) start++;
  while (end > start && isKotlinWhitespace(value.charCodeAt(end - 1))) end--;
  return value.substring(start, end);
}

function isKotlinWhitespace(code: number): boolean {
  return (code >= 0x0009 && code <= 0x000d) || (code >= 0x001c && code <= 0x0020) ||
    code === 0x1680 || (code >= 0x2000 && code <= 0x2006) || (code >= 0x2008 && code <= 0x200a) ||
    code === 0x2028 || code === 0x2029 || code === 0x205f || code === 0x3000 ||
    code === 0x00a0 || code === 0x2007 || code === 0x202f;
}

function startsWithIgnoreCase(value: string, prefix: string): boolean {
  if (value.length < prefix.length) return false;
  for (let i = 0; i < prefix.length; i++) {
    const a: number = value.charCodeAt(i);
    const b: number = prefix.charCodeAt(i);
    if (a === b) continue;
    const ua: string = String.fromCharCode(a).toUpperCase();
    const ub: string = String.fromCharCode(b).toUpperCase();
    if (ua !== ub && ua.toLowerCase() !== ub.toLowerCase()) return false;
  }
  return true;
}

/** AppPattern.dataUriRegex = Regex("^data:.*?;base64,(.*)") + Regex.matches（整串）。 */
function isDataUrl(value: string): boolean {
  return /^data:.*?;base64,(.*)$/.test(value);
}

interface UrlParts {
  readonly scheme: string;
  readonly hasAuthority: boolean;
  readonly authority: string;
  readonly path: string;
  readonly query: string;
  readonly fragment: string;
}

function parseUrl(value: string): UrlParts | null {
  const colon: number = value.indexOf(":");
  if (colon <= 0) return null;
  const scheme: string = value.substring(0, colon);
  for (let i = 0; i < scheme.length; i++) {
    const code: number = scheme.charCodeAt(i);
    const alpha: boolean = (code >= 0x41 && code <= 0x5a) || (code >= 0x61 && code <= 0x7a);
    const digit: boolean = code >= 0x30 && code <= 0x39;
    const mark: boolean = code === 0x2b || code === 0x2d || code === 0x2e;
    if (i === 0 && !alpha) return null;
    if (!alpha && !digit && !mark) return null;
  }
  let rest: string = value.substring(colon + 1);
  let hasAuthority: boolean = false;
  let authority: string = "";
  if (rest.startsWith("//")) {
    hasAuthority = true;
    rest = rest.substring(2);
    let end: number = rest.length;
    const slash: number = rest.indexOf("/");
    const question: number = rest.indexOf("?");
    const hash: number = rest.indexOf("#");
    if (slash >= 0 && slash < end) end = slash;
    if (question >= 0 && question < end) end = question;
    if (hash >= 0 && hash < end) end = hash;
    authority = rest.substring(0, end);
    rest = rest.substring(end);
  }
  let fragment: string = "";
  const hashIndex: number = rest.indexOf("#");
  if (hashIndex >= 0) {
    fragment = rest.substring(hashIndex + 1);
    rest = rest.substring(0, hashIndex);
  }
  let query: string = "";
  const queryIndex: number = rest.indexOf("?");
  if (queryIndex >= 0) {
    query = rest.substring(queryIndex + 1);
    rest = rest.substring(0, queryIndex);
  }
  return { scheme: scheme, hasAuthority: hasAuthority, authority: authority, path: rest, query: query, fragment: fragment };
}

/**
 * java.net.URL 的路径归一化观测量（不是 RFC 3986 的 remove_dot_segments）：
 * 先吃掉能弹栈的 ".."，弹不掉的".."按字面保留（而不是丢弃），这与 java.net.URL 实测一致。
 */
function removeDotSegments(path: string): string {
  const segments: string[] = path.split("/");
  const output: string[] = [];
  for (const segment of segments) {
    if (segment === ".") continue;
    if (segment === "..") {
      const last: string = output.length > 0 ? output[output.length - 1] : "";
      if (last !== "" && last !== "..") output.pop();
      else output.push("..");
      continue;
    }
    output.push(segment);
  }
  let result: string = output.join("/");
  if (path.endsWith("/") && !result.endsWith("/")) result += "/";
  if (path.endsWith("/.") && !result.endsWith("/")) result += "/";
  if (path.startsWith("/") && !result.startsWith("/")) result = "/" + result;
  return result;
}

/**
 * java.net.URL(base, relative).toString() 的常用子集（RFC 3986 引用解析）。
 * 本批 golden 覆盖 baseURL == null 以及若干 base/relative 组合；完整 java.net.URL
 * 的边角编码差异属于平台侧 NetworkUtils 的职责。
 */
function resolveRelativeUrl(baseURL: string, relativePath: string): string {
  const base: UrlParts | null = parseUrl(baseURL);
  if (base === null) return relativePath;
  if (relativePath.startsWith("//")) {
    return base.scheme + ":" + relativePath;
  }
  let relative: string = relativePath;
  let fragment: string = "";
  const hashIndex: number = relative.indexOf("#");
  if (hashIndex >= 0) {
    fragment = relative.substring(hashIndex + 1);
    relative = relative.substring(0, hashIndex);
  }
  let query: string = "";
  let hasQuery: boolean = false;
  const queryIndex: number = relative.indexOf("?");
  if (queryIndex >= 0) {
    hasQuery = true;
    query = relative.substring(queryIndex + 1);
    relative = relative.substring(0, queryIndex);
  }
  let path: string;
  if (relative.length === 0) {
    const lastSlash: number = base.path.lastIndexOf("/");
    const directory: string = lastSlash >= 0 ? base.path.substring(0, lastSlash + 1) : "/";
    if (hasQuery) {
      // java.net.URL：只有 query 没有 path 时，path 取 base 的目录部分。
      path = directory.length > 0 ? directory : "/";
    } else {
      path = base.path;
      hasQuery = base.query.length > 0;
      query = base.query;
    }
  } else if (base.path.length === 0) {
    // java.net.URL 在 base 没有 path 时不做 . / .. 归一化，只补一个前导 /。
    path = relative.startsWith("/") ? relative : "/" + relative;
  } else if (relative.startsWith("/")) {
    path = removeDotSegments(relative);
  } else {
    const lastSlash: number = base.path.lastIndexOf("/");
    const directory: string = lastSlash >= 0 ? base.path.substring(0, lastSlash + 1) : "/";
    path = removeDotSegments(directory + relative);
  }
  let result: string = base.scheme + ":";
  if (base.hasAuthority) result += "//" + base.authority;
  result += path;
  if (hasQuery) result += "?" + query;
  if (fragment.length > 0) result += "#" + fragment;
  return result;
}

/**
 * NetworkUtils.getAbsoluteURL(URL?, String) 的最小忠实切片。
 * baseURL == null 与上游/stub 逐字节一致；非 null 分支按上游的 abs/data/javascript 早退
 * 后用本地 RFC 3986 解析（不依赖 ArkTS 没有的全局 URL）。
 */
export function getAbsoluteURL(baseURL: string | null, relativePath: string): string {
  const relativePathTrim: string = kotlinTrim(relativePath);
  if (baseURL === null || baseURL.length === 0) return relativePathTrim;
  if (startsWithIgnoreCase(relativePathTrim, "http://") || startsWithIgnoreCase(relativePathTrim, "https://")) {
    return relativePathTrim;
  }
  if (isDataUrl(relativePathTrim)) return relativePathTrim;
  if (relativePathTrim.startsWith("javascript")) return "";
  return resolveRelativeUrl(baseURL, relativePathTrim);
}
