/**
 * 上游 utils/UrlUtil.kt（175 行）1:1 落地（B 档平台替身：java.net.URL/HttpURLConnection/URLDecoder/
 * AnalyzeUrl/OtherSettingsGateway/BuildConfig → 本地纯 URL 解析 + HEAD provider 注入 + Charsets）。
 *
 * 逐项对应：
 *  - replaceReservedChar(text)：19 个字符按上游顺序替换（canonical 落点；WebDavUtils 旧副本同 PR 删除）。
 *  - getFileName(analyzeUrl: AnalyzeUrl) → getFileNameFromAnalyzeUrl(analyzeUrl: UrlWithHeaders)（ArkTS 无重载 → 拆名；
 *    本地 AnalyzeUrl 已拆成 UrlSpec/UrlRequest，无 url/headerMap 直读字段，按 UrlWithHeaders 结构入参）。
 *  - getFileName(fileUrl, headerMap = null) / private getFileNameFromResponseHeader / getFileNameFromPath。
 *  - getSuffix(str, default = null)（依赖 model/analyzeRule/CustomUrl 的 getUrl()）。
 *
 * 平台边界（known-deviations 四档「平台替身」）：
 *  - java.net.URL → parseUrlPath 的 RFC 3986 子集（scheme://authority/path?query#frag 与 scheme:path）；
 *    只覆盖矩阵内的 http/https/ftp/file/mock 风格 URL，不做点段归一化/IDN/非法字符校验。
 *  - HttpURLConnection HEAD + headerFields → 注入式 UrlHeadProvider（registerUrlHeadProvider）；
 *    未注入时等价于连接失败（getFileName 的 runCatching 吞成 null）；请求头透传给 provider。
 *  - OtherSettingsGateway.currentSettings.recordLog（Koin 全局）→ registerUrlRecordLogProvider（默认 false）；
 *    BuildConfig.DEBUG 本地无对应常量 → BUILD_DEBUG=false。
 *  - java.net.URLDecoder.decode(s, charset) → Charsets.forName(charset).decode（'+'→空格、%XX 字节解码，
 *    非法 % 转义/未知 charset 抛错由 getFileName 的 runCatching 吞成 null）。
 *  - AppLog.put → Logger.info（时间戳日志面，不进 golden 行）。
 *  - Content-Disposition 解析照抄上游：split(";") → filter contains("filename") →
 *    substringAfter("=").trim() + 去首尾引号；filename* 取 split("''")[1] 按 data[0] 解码；否则原名；
 *    names 取第一个（Kotlin HashSet 保插入序）。filename* 缺 "''" 时照抄 IndexOutOfBounds → getFileName 返回 null。
 */
import { CustomUrl } from '../model/analyzeRule/CustomUrl';
import { Logger } from './AppLog';
import { forName } from './Charsets';

/** 本地 AnalyzeUrl 的 url/headerMap 结构投影（上游 AnalyzeUrl 两字段直读的替身入口）。 */
export interface UrlWithHeaders {
  url: string;
  headerMap: Map<string, string> | null;
}

/** HEAD 响应头提供者（替代 java.net.HttpURLConnection）：返回 header 名→值（未命中/null 视为连接失败）。 */
export interface UrlHeadProvider {
  head(url: string, requestHeaders: Map<string, string> | null): Map<string, string> | null;
}

let headProvider: UrlHeadProvider | null = null;

export function registerUrlHeadProvider(provider: UrlHeadProvider | null): void {
  headProvider = provider;
}

let recordLogProvider: (() => boolean) | null = null;

export function registerUrlRecordLogProvider(provider: (() => boolean) | null): void {
  recordLogProvider = provider;
}

/** 上游 BuildConfig.DEBUG：本地无 BuildConfig，按 release 口径取 false。 */
export const BUILD_DEBUG: boolean = false;

const UN_EXPECT_FILE_SUFFIXS: string[] = ['php', 'html'];
const FILE_SUFFIX_REGEX: RegExp = new RegExp('^[a-z0-9]+$', 'i');

function isKotlinWhitespace(code: number): boolean {
  if (code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d) {
    return true;
  }
  if (code >= 0x1c && code <= 0x20) {
    return true;
  }
  if (code === 0xa0 || code === 0x1680) {
    return true;
  }
  if (code >= 0x2000 && code <= 0x200a) {
    return true;
  }
  if (code === 0x2028 || code === 0x2029 || code === 0x202f || code === 0x205f || code === 0x3000) {
    return true;
  }
  return false;
}

/** Kotlin String.trim()（Char.isWhitespace）。 */
function trimKotlin(text: string): string {
  let start: number = 0;
  let end: number = text.length;
  while (start < end && isKotlinWhitespace(text.charCodeAt(start))) {
    start++;
  }
  while (end > start && isKotlinWhitespace(text.charCodeAt(end - 1))) {
    end--;
  }
  return text.substring(start, end);
}

function substringBefore(text: string, delimiter: string): string {
  const idx: number = text.indexOf(delimiter);
  return idx < 0 ? text : text.substring(0, idx);
}

function substringAfter(text: string, delimiter: string): string {
  const idx: number = text.indexOf(delimiter);
  return idx < 0 ? text : text.substring(idx + delimiter.length);
}

function substringAfterLast(text: string, delimiter: string): string {
  const idx: number = text.lastIndexOf(delimiter);
  return idx < 0 ? text : text.substring(idx + delimiter.length);
}

/** java.net.URL.getPath() 的 RFC 3986 子集；无协议（MalformedURLException）返回 null。 */
function parseUrlPath(rawUrl: string): string | null {
  const match: RegExpExecArray | null = /^[a-zA-Z][a-zA-Z0-9+.\-]*:(.*)$/.exec(rawUrl);
  if (match === null) {
    return null;
  }
  const rest: string = match[1];
  if (rest.startsWith('//')) {
    const afterSlashes: string = rest.substring(2);
    let authorityEnd: number = afterSlashes.length;
    const slashIdx: number = afterSlashes.indexOf('/');
    const queryIdx: number = afterSlashes.indexOf('?');
    const hashIdx: number = afterSlashes.indexOf('#');
    if (slashIdx >= 0 && slashIdx < authorityEnd) {
      authorityEnd = slashIdx;
    }
    if (queryIdx >= 0 && queryIdx < authorityEnd) {
      authorityEnd = queryIdx;
    }
    if (hashIdx >= 0 && hashIdx < authorityEnd) {
      authorityEnd = hashIdx;
    }
    const remainder: string = afterSlashes.substring(authorityEnd);
    if (!remainder.startsWith('/')) {
      return '';
    }
    let pathEnd: number = remainder.length;
    const q2: number = remainder.indexOf('?');
    const h2: number = remainder.indexOf('#');
    if (q2 >= 0 && q2 < pathEnd) {
      pathEnd = q2;
    }
    if (h2 >= 0 && h2 < pathEnd) {
      pathEnd = h2;
    }
    return remainder.substring(0, pathEnd);
  }
  let pathish: string = rest;
  const q3: number = pathish.indexOf('?');
  const h3: number = pathish.indexOf('#');
  let cut: number = pathish.length;
  if (q3 >= 0 && q3 < cut) {
    cut = q3;
  }
  if (h3 >= 0 && h3 < cut) {
    cut = h3;
  }
  pathish = pathish.substring(0, cut);
  return pathish;
}

/** java.net.URLDecoder.decode(s, charset) 的最小等价：'+' → 空格、%XX 字节按 charset 解码。 */
function urlDecode(value: string, charsetName: string): string {
  const codec = forName(charsetName);
  let out: string = '';
  let bytes: number[] = [];
  const flush = (): void => {
    if (bytes.length > 0) {
      out += codec.decode(new Uint8Array(bytes));
      bytes = [];
    }
  };
  let i: number = 0;
  while (i < value.length) {
    const c: string = value.charAt(i);
    if (c === '%') {
      if (i + 2 >= value.length) {
        throw new Error('IllegalArgumentException: URLDecoder: Incomplete trailing escape (%) pattern');
      }
      const hex: string = value.substring(i + 1, i + 3);
      if (!/^[0-9a-fA-F]{2}$/.test(hex)) {
        throw new Error('IllegalArgumentException: URLDecoder: Illegal hex characters in escape (%) pattern');
      }
      bytes.push(parseInt(hex, 16));
      i += 3;
    } else if (c === '+') {
      flush();
      out += ' ';
      i++;
    } else {
      flush();
      out += c;
      i++;
    }
  }
  flush();
  return out;
}

/** 上游文件头：Content-Disposition 里出现这些后缀时不当作文件名（走响应头）。 */
export class UrlUtil {
  /** 上游 UrlUtil.replaceReservedChar（19 个字符按顺序替换，'%' 必须最先）。 */
  static replaceReservedChar(text: string): string {
    let out: string = text;
    out = out.replace(/%/g, '%25');
    out = out.replace(/ /g, '%20');
    out = out.replace(/"/g, '%22');
    out = out.replace(/#/g, '%23');
    out = out.replace(/&/g, '%26');
    out = out.replace(/\(/g, '%28');
    out = out.replace(/\)/g, '%29');
    out = out.replace(/\+/g, '%2B');
    out = out.replace(/,/g, '%2C');
    out = out.replace(/\//g, '%2F');
    out = out.replace(/:/g, '%3A');
    out = out.replace(/;/g, '%3B');
    out = out.replace(/</g, '%3C');
    out = out.replace(/=/g, '%3D');
    out = out.replace(/>/g, '%3E');
    out = out.replace(/\?/g, '%3F');
    out = out.replace(/@/g, '%40');
    out = out.replace(/\\/g, '%5C');
    out = out.replace(/\|/g, '%7C');
    return out;
  }

  /** 上游 fun getFileName(analyzeUrl: AnalyzeUrl)（ArkTS 无重载 → 拆名）。 */
  static getFileNameFromAnalyzeUrl(analyzeUrl: UrlWithHeaders): string | null {
    return UrlUtil.getFileName(analyzeUrl.url, analyzeUrl.headerMap);
  }

  /** 上游 fun getFileName(fileUrl: String, headerMap: Map<String, String>? = null): String? */
  static getFileName(fileUrl: string, headerMap: Map<string, string> | null = null): string | null {
    try {
      const path: string | null = parseUrlPath(fileUrl);
      if (path === null) {
        return null;
      }
      let fileName: string | null = UrlUtil.getFileNameFromPath(path);
      if (fileName === null) {
        fileName = UrlUtil.getFileNameFromResponseHeader(fileUrl, headerMap);
      }
      return fileName;
    } catch (e) {
      return null;
    }
  }

  private static headerField(headers: Map<string, string>, name: string): string | null {
    let found: string | null = null;
    const lower: string = name.toLowerCase();
    headers.forEach((value: string, key: string) => {
      if (key.toLowerCase() === lower) {
        found = value;
      }
    });
    return found;
  }

  private static shouldRecordLog(): boolean {
    const provider: (() => boolean) | null = recordLogProvider;
    if (provider === null) {
      return BUILD_DEBUG;
    }
    return provider() || BUILD_DEBUG;
  }

  /** 上游 private fun getFileNameFromResponseHeader(url: URL, headerMap: Map?): String? */
  private static getFileNameFromResponseHeader(fileUrl: string, headerMap: Map<string, string> | null): string | null {
    const provider: UrlHeadProvider | null = headProvider;
    if (provider === null) {
      return null;
    }
    const headers: Map<string, string> | null = provider.head(fileUrl, headerMap);
    if (headers === null) {
      return null;
    }
    if (UrlUtil.shouldRecordLog()) {
      let headersString: string = '';
      headers.forEach((value: string, key: string) => {
        headersString += key + ': ' + value + '\n';
      });
      Logger.info(fileUrl + ' response header:\n' + headersString);
    }
    const raw: string | null = UrlUtil.headerField(headers, 'Content-Disposition');
    const redirectUrl: string | null = UrlUtil.headerField(headers, 'Location');
    if (raw !== null) {
      const parts: string[] = raw.split(';');
      const fileNames: string[] = [];
      for (let i = 0; i < parts.length; i++) {
        if (parts[i].indexOf('filename') >= 0) {
          fileNames.push(parts[i]);
        }
      }
      const names: string[] = [];
      for (let i = 0; i < fileNames.length; i++) {
        const part: string = fileNames[i];
        let fileName: string = trimKotlin(substringAfter(part, '='));
        fileName = fileName.replace(/^"/, '').replace(/"$/, '');
        if (part.indexOf('filename*') >= 0) {
          const data: string[] = fileName.split("''");
          if (data.length < 2) {
            throw new Error('IndexOutOfBoundsException: filename* without charset delimiter');
          }
          names.push(urlDecode(data[1], data[0]));
        } else {
          names.push(fileName);
        }
      }
      return names.length > 0 ? names[0] : null;
    } else if (redirectUrl !== null) {
      const decoded: string = urlDecode(redirectUrl, 'UTF-8');
      const path: string | null = parseUrlPath(decoded);
      if (path === null) {
        throw new Error('MalformedURLException: ' + decoded);
      }
      return UrlUtil.getFileNameFromPath(path);
    } else {
      Logger.info('Cannot obtain URL file name, enable recordLog for response header');
      return null;
    }
  }

  private static getFileNameFromPath(path: string): string | null {
    if (path === null || path === undefined) {
      return null;
    }
    const suffix: string = UrlUtil.getSuffix(path, '');
    if (suffix !== '' && UN_EXPECT_FILE_SUFFIXS.indexOf(suffix) < 0) {
      return substringAfterLast(path, '/');
    }
    Logger.info('getFileNameFromPath: Unexpected file suffix: ' + suffix);
    return null;
  }

  /** 上游 fun getSuffix(str: String, default: String? = null): String */
  static getSuffix(str: string, defaultValue: string | null = null): string {
    const customUrl: string = new CustomUrl(str).getUrl();
    const afterSlash: string = substringAfterLast(customUrl, '/');
    const beforeQuery: string = substringBefore(afterSlash, '?');
    const beforeHash: string = substringBefore(beforeQuery, '#');
    const dotIdx: number = beforeHash.lastIndexOf('.');
    const suffix: string = dotIdx < 0 ? '' : beforeHash.substring(dotIdx + 1);
    const invalid: boolean = suffix.length > 5 || !FILE_SUFFIX_REGEX.test(suffix);
    if (invalid) {
      if (defaultValue === null) {
        Logger.info('Cannot find legal suffix:\n target: ' + str + '\n suffix: ' + suffix);
      }
      return defaultValue === null ? 'ext' : defaultValue;
    }
    return suffix;
  }
}
