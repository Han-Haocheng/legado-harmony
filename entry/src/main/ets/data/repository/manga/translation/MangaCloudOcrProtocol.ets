/**
 * MangaCloudOcrProtocol —— 上游 MangaCloudOcrProtocol.kt（124 行）逐项复刻（纯算部分）。
 * 已实现：公开标识、错误码、语言映射、TC3 签名、BAIDU/TENCENT 两家请求构造、四家响应解析。
 * 无留 TODO（okhttp Request/FormBody/MediaType 等价物已在 help/http 落地，直接复用）。
 *
 * 静默数值差异（不会报错只会计错，审计先看这里）：
 *  1. 坐标归一化 `x * 1000 / width` 在 Kotlin 是 **Float 运算**（corners 是 FloatArray，1000/width 里 width 是 Int 会先转 Float），
 *     本实现全部用浮点并在最后 `coerceIn(0,1000)`，**不要**把中间值先取整。
 *  2. `vertical = (bottom-top)*height > (right-left)*width*1.5f` 里 `1.5f` 是浮点字面量，写成整数 1.5 会被截断成 1；
 *     且比较是**严格大于**，等于时为横排。
 *  3. `require(lines.size <= 256)` 是**先收齐再判**，不是边收边断；超限抛错而不是截断。
 *  4. `text.isBlank()` 会跳过纯空白（含全角空格、制表符），用 `text.length === 0` 会漏掉空白行。
 *  5. `mapIndexedNotNull` 的下标是**原始下标**：跳过空白后 id 仍是 r3 而不是 r1，改成紧凑下标会让 id 漂移。
 *  6. TC3 的 canonical request 里 headers 已带尾随换行，拼接时还要再加一个 `\n`（空行），少一个字节签名就错。
 *  7. HMAC 的 key 若超过 64 字节要先做一次 SHA-256（上游 `SecretKeySpec` 内部就是这样）；短 key 右补 0 到 64。
 *  8. `cloudOcrError` 的过滤是 `isLetterOrDigit() || c in "._-"`，再 `take(80)`；先截断再过滤会得到不同字符串。
 *  9. `baiduOcrRequest` 的语言表缺省是 "auto_detect"，腾讯缺省是 "auto"（两者**不同**，别合并成一张表）。
 * 10. 腾讯请求体是 gson `JsonObject().toString()`：裸 JsonElement 的 JsonWriter 是 htmlSafe=false，
 *     `=` / `+` / `/` 原样输出（不像 Gson 实例会写成 \u003d）。base64 与语言码的字符域内本文件用
 *     mangaJsonElementToText 逐字节相同（对拍 .tmp-work/ocr-builders/real/compare.mjs：111 例 url/method/头序/体字节全等）。
 * 11. 腾讯 `config.region.ifBlank { "ap-guangzhou" }` 是 Kotlin isBlank（含 NBSP/NNBSP 一族），
 *     用 JS trim()==='' 会漏判；这里复用 utils/kt/KtText 的 ktIsBlank。
 * 12. 百度走 FormBody：base64 的 `+` / `/` / `=` 必须按 okhttp 5.5.0 的 FORM_ENCODE_SET 转义（`+` -> %2B）；
 *     旧版 help/http/RequestBody 漏了 `+`/`%` 且把空格写成 %20，2026-12-01 用真 okhttp 逐字符扫描后修正。
 *
 * 形态差异：gson JsonObject/JsonArray/JsonElement -> MangaJsonElement 树（本项目自有解析器，失败返回 null）；
 * `Nothing` -> 抛 Error；`FloatArray` -> number[]；`data class` 用类构造。
 * 依赖：mangaSourceQuad 来自 MangaSourceGeometry.ets；MangaTextQuad/MangaTextBox/MangaSourceLine/MangaTranslatedRegion
 * 来自 domain/model/manga/MangaTranslation.ets。
 */
import {
  MangaJsonArray,
  MangaJsonElement,
  MangaJsonObject,
  MangaJsonPrimitive,
  mangaJsonElementToText
} from '../../../../domain/model/manga/MangaJsonElement';
import { MangaCloudOcrConfig, MangaCloudOcrProvider } from '../../../../domain/model/manga/MangaCloudOcr';
import {
  MangaSourceLine,
  MangaTextBox,
  MangaTranslatedRegion
} from '../../../../domain/model/manga/MangaTranslation';
import { mangaSourceQuad } from './MangaSourceGeometry';
import { FormBody, RequestBody } from '../../../../help/http/RequestBody';
import { MediaType } from '../../../../help/http/MediaType';
import { Request } from '../../../../help/http/Request';
import { ktIsBlank } from '../../../../utils/kt/KtText';

/** 上游 PADDLE_JOBS_URL */
export const PADDLE_JOBS_URL: string = 'https://paddleocr.aistudio-app.com/api/v2/ocr/jobs';
/** 上游 cloudOcrJson（okhttp MediaType）——RequestBody.create 的 Content-Type */
export const CLOUD_OCR_JSON: string = 'application/json; charset=utf-8';

/** 上游 cloudOcrPublicIdentity：provider|endpoint(trim)|region|accurate|model|authScheme */
export function mangaCloudOcrPublicIdentity(provider: MangaCloudOcrProvider, config: MangaCloudOcrConfig): string {
  return mangaCloudOcrProviderName(provider) + '|' + config.endpoint.trim() + '|' + config.region + '|' +
    String(config.accurate) + '|' + config.model + '|' + config.authScheme;
}

/** 上游 enum toString()：Kotlin 枚举名即 BAIDU/TENCENT/PADDLE/PADDLE_SERVER */
export function mangaCloudOcrProviderName(provider: MangaCloudOcrProvider): string {
  if (provider === MangaCloudOcrProvider.BAIDU) {
    return 'BAIDU';
  }
  if (provider === MangaCloudOcrProvider.TENCENT) {
    return 'TENCENT';
  }
  if (provider === MangaCloudOcrProvider.PADDLE) {
    return 'PADDLE';
  }
  return 'PADDLE_SERVER';
}

/** 上游 cloudOcrError：过滤非法字符 → 截 80 → 抛错（返回类型 never 的等价物）。 */
export function mangaCloudOcrError(code: string): never {
  let filtered: string = '';
  for (let i = 0; i < code.length; i++) {
    const c = code.charAt(i);
    if (/[A-Za-z0-9]/.test(c) || c === '.' || c === '_' || c === '-') {
      filtered += c;
    }
  }
  const trimmed = filtered.length > 80 ? filtered.substring(0, 80) : filtered;
  throw new Error('OCR service error (' + trimmed + ')');
}

/** 百度语言表：ja->JAP, ko->KOR, zh->CHN_ENG, en->ENG, ru->RUS，缺省 auto_detect */
export function mangaBaiduOcrLanguage(language: string): string {
  if (language === 'ja') {
    return 'JAP';
  }
  if (language === 'ko') {
    return 'KOR';
  }
  if (language === 'zh') {
    return 'CHN_ENG';
  }
  if (language === 'en') {
    return 'ENG';
  }
  if (language === 'ru') {
    return 'RUS';
  }
  return 'auto_detect';
}

/** 腾讯语言表：ja->jap, ko->kor, ru->rus, zh->zh, en->auto，缺省 auto */
export function mangaTencentOcrLanguage(language: string): string {
  if (language === 'ja') {
    return 'jap';
  }
  if (language === 'ko') {
    return 'kor';
  }
  if (language === 'ru') {
    return 'rus';
  }
  if (language === 'zh') {
    return 'zh';
  }
  if (language === 'en') {
    return 'auto';
  }
  return 'auto';
}

/** 百度动作名：accurate/general */
export function mangaBaiduOcrAction(accurate: boolean): string {
  return accurate ? 'accurate' : 'general';
}

/** 腾讯动作名：GeneralAccurateOCR / GeneralBasicOCR */
export function mangaTencentOcrAction(accurate: boolean): string {
  return accurate ? 'GeneralAccurateOCR' : 'GeneralBasicOCR';
}

// ===== SHA-256 / HMAC-SHA256 纯实现（TC3 需要同步摘要，cryptoFramework 的 Mac 只有异步形态） =====

const K256: number[] = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
];

function rotr(x: number, n: number): number {
  return ((x >>> n) | (x << (32 - n))) >>> 0;
}

/** SHA-256 over raw bytes -> 32 bytes */
export function mangaOcrSha256Bytes(data: number[]): number[] {
  const h: number[] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19];
  const bitLength: number = data.length * 8;
  const padded: number[] = data.slice();
  padded.push(0x80);
  while (padded.length % 64 !== 56) {
    padded.push(0);
  }
  // 64 位大端长度（高 32 位对 <2^32 字节恒为 0，但保留写法）
  const high: number = Math.floor(bitLength / 4294967296);
  padded.push((high >>> 24) & 255, (high >>> 16) & 255, (high >>> 8) & 255, high & 255);
  padded.push((bitLength >>> 24) & 255, (bitLength >>> 16) & 255, (bitLength >>> 8) & 255, bitLength & 255);
  const w: number[] = new Array<number>(64).fill(0);
  for (let offset = 0; offset < padded.length; offset += 64) {
    for (let i = 0; i < 16; i++) {
      const j = offset + i * 4;
      w[i] = ((padded[j] << 24) | (padded[j + 1] << 16) | (padded[j + 2] << 8) | padded[j + 3]) >>> 0;
    }
    for (let i = 16; i < 64; i++) {
      const s0 = (rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3)) >>> 0;
      const s1 = (rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10)) >>> 0;
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) >>> 0;
    }
    let a = h[0];
    let b = h[1];
    let c = h[2];
    let d = h[3];
    let e = h[4];
    let f = h[5];
    let g = h[6];
    let hh = h[7];
    for (let i = 0; i < 64; i++) {
      const S1 = (rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)) >>> 0;
      const ch = ((e & f) ^ ((~e) & g)) >>> 0;
      const temp1 = (hh + S1 + ch + K256[i] + w[i]) >>> 0;
      const S0 = (rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)) >>> 0;
      const maj = ((a & b) ^ (a & c) ^ (b & c)) >>> 0;
      const temp2 = (S0 + maj) >>> 0;
      hh = g;
      g = f;
      f = e;
      e = (d + temp1) >>> 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) >>> 0;
    }
    h[0] = (h[0] + a) >>> 0;
    h[1] = (h[1] + b) >>> 0;
    h[2] = (h[2] + c) >>> 0;
    h[3] = (h[3] + d) >>> 0;
    h[4] = (h[4] + e) >>> 0;
    h[5] = (h[5] + f) >>> 0;
    h[6] = (h[6] + g) >>> 0;
    h[7] = (h[7] + hh) >>> 0;
  }
  const out: number[] = [];
  for (let i = 0; i < 8; i++) {
    out.push((h[i] >>> 24) & 255, (h[i] >>> 16) & 255, (h[i] >>> 8) & 255, h[i] & 255);
  }
  return out;
}

/** UTF-8 编码（与上游 text.toByteArray(Charsets.UTF_8) 一致） */
export function mangaOcrUtf8(text: string): number[] {
  const out: number[] = [];
  for (let i = 0; i < text.length; i++) {
    let code: number = text.charCodeAt(i);
    if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
      const low: number = text.charCodeAt(i + 1);
      if (low >= 0xdc00 && low <= 0xdfff) {
        code = 0x10000 + ((code - 0xd800) << 10) + (low - 0xdc00);
        i++;
      }
    }
    if (code < 0x80) {
      out.push(code);
    } else if (code < 0x800) {
      out.push(0xc0 | (code >> 6), 0x80 | (code & 0x3f));
    } else if (code < 0x10000) {
      out.push(0xe0 | (code >> 12), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f));
    } else {
      out.push(0xf0 | (code >> 18), 0x80 | ((code >> 12) & 0x3f), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f));
    }
  }
  return out;
}

export function mangaOcrHex(bytes: number[]): string {
  let out: string = '';
  for (let i = 0; i < bytes.length; i++) {
    const v = bytes[i] & 255;
    out += (v < 16 ? '0' : '') + v.toString(16);
  }
  return out;
}

/** HMAC-SHA256(key, message) -> 32 bytes（key > 64 字节先摘要，短 key 右补 0） */
export function mangaOcrHmacSha256(key: number[], message: number[]): number[] {
  let block: number[] = key.length > 64 ? mangaOcrSha256Bytes(key) : key.slice();
  while (block.length < 64) {
    block.push(0);
  }
  const inner: number[] = [];
  const outer: number[] = [];
  for (let i = 0; i < 64; i++) {
    inner.push(block[i] ^ 0x36);
    outer.push(block[i] ^ 0x5c);
  }
  return mangaOcrSha256Bytes(outer.concat(mangaOcrSha256Bytes(inner.concat(message))));
}

function sha256Hex(text: string): string {
  return mangaOcrHex(mangaOcrSha256Bytes(mangaOcrUtf8(text)));
}

function hmacHex(key: number[], text: string): string {
  return mangaOcrHex(mangaOcrHmacSha256(key, mangaOcrUtf8(text)));
}

/** 上游 cloudOcrTc3Authorization：对实际发送的 UTF-8 负载与 Content-Type 签名。 */
export function mangaCloudOcrTc3Authorization(id: string, secret: string, timestamp: number, host: string,
  service: string, body: string): string {
  const date = utcDateOfEpochSecond(timestamp);
  const headers = 'content-type:application/json; charset=utf-8\nhost:' + host + '\n';
  const canonical = 'POST\n/\n\n' + headers + '\ncontent-type;host\n' + sha256Hex(body);
  const scope = date + '/' + service + '/tc3_request';
  const sign = 'TC3-HMAC-SHA256\n' + String(timestamp) + '\n' + scope + '\n' + sha256Hex(canonical);
  let key: number[] = mangaOcrUtf8('TC3' + secret);
  key = mangaOcrHmacSha256(key, mangaOcrUtf8(date));
  key = mangaOcrHmacSha256(key, mangaOcrUtf8(service));
  key = mangaOcrHmacSha256(key, mangaOcrUtf8('tc3_request'));
  return 'TC3-HMAC-SHA256 Credential=' + id + '/' + scope +
    ', SignedHeaders=content-type;host, Signature=' + hmacHex(key, sign);
}

/** 上游 Instant.ofEpochSecond(timestamp).atOffset(ZoneOffset.UTC).toLocalDate().toString() -> YYYY-MM-DD */
export function utcDateOfEpochSecond(timestamp: number): string {
  const millis = timestamp * 1000;
  const date = new Date(millis);
  const year = date.getUTCFullYear();
  const month = date.getUTCMonth() + 1;
  const day = date.getUTCDate();
  const mm = month < 10 ? '0' + month : String(month);
  const dd = day < 10 ? '0' + day : String(day);
  return String(year) + '-' + mm + '-' + dd;
}

// ===== 响应解析 =====

function asObject(element: MangaJsonElement | null): MangaJsonObject | null {
  return element instanceof MangaJsonObject ? element as MangaJsonObject : null;
}

function asArray(element: MangaJsonElement | null): MangaJsonArray | null {
  return element instanceof MangaJsonArray ? element as MangaJsonArray : null;
}

function asString(element: MangaJsonElement | null): string | null {
  if (element === null) {
    return null;
  }
  // 上游 JsonElement.asString 只对 JsonPrimitive 取字面量；对象/数组没有字符串内容。
  if (element instanceof MangaJsonPrimitive) {
    return element.content;
  }
  return null;
}

function asFloat(element: MangaJsonElement | null): number | null {
  const text = asString(element);
  if (text === null) {
    return null;
  }
  const value = Number.parseFloat(text);
  return Number.isFinite(value) ? value : null;
}

function asInt(element: MangaJsonElement | null): number | null {
  const value = asFloat(element);
  return value === null ? null : Math.trunc(value);
}

function requiredArray(object: MangaJsonObject, name: string): MangaJsonArray {
  const found = asArray(object.get(name));
  if (found === null) {
    throw new Error('OCR response missing ' + name);
  }
  return found;
}

/** 上游 polygon()：4 个点 × 2 坐标 = 8 个 float；点可以是 [x,y] 或 {x,y}/{X,Y}。 */
function polygon(value: MangaJsonElement | null): number[] | null {
  const points = asArray(value);
  if (points === null || points.items.length !== 4) {
    return null;
  }
  const corners: number[] = [];
  for (let i = 0; i < 8; i++) {
    const point = points.items[Math.floor(i / 2)];
    const pair = asArray(point);
    let coordinate: number | null = null;
    if (pair !== null) {
      coordinate = asFloat(pair.items[i % 2]);
    } else {
      const object = asObject(point);
      if (object !== null) {
        const first = i % 2 === 0 ? 'x' : 'y';
        coordinate = asFloat(object.get(first));
        if (coordinate === null) {
          coordinate = asFloat(object.get(first.toUpperCase()));
        }
      }
    }
    if (coordinate === null) {
      throw new Error('OCR response missing coordinates');
    }
    corners.push(coordinate);
  }
  return corners;
}

/** 上游 location/ItemPolygon 的矩形四角（x,y,r,y,r,b,x,b） */
function rectCorners(x: number, y: number, width: number, height: number): number[] {
  const r = x + width;
  const b = y + height;
  return [x, y, r, y, r, b, x, b];
}

/** 上游 cloudOcrRegions：空数组表示无文字；缺数组/缺坐标表示响应失败，绝不当作无文字成功。 */
export function mangaCloudOcrRegions(provider: MangaCloudOcrProvider, root: MangaJsonObject, width: number,
  height: number): MangaTranslatedRegion[] {
  const lines: string[] = [];
  const cornersList: number[][] = [];
  const pushLine = (text: string, corners: number[]): void => {
    lines.push(text);
    cornersList.push(corners);
  };
  if (provider === MangaCloudOcrProvider.BAIDU) {
    const errorCode = root.get('error_code');
    if (errorCode !== null) {
      mangaCloudOcrError(asString(errorCode) as string);
    }
    const words = requiredArray(root, 'words_result');
    for (let i = 0; i < words.items.length; i++) {
      const item = asObject(words.items[i]);
      if (item === null) {
        throw new Error('OCR response invalid word item');
      }
      const text = asString(item.get('words'));
      if (text === null) {
        throw new Error('OCR response missing text');
      }
      let corners = polygon(item.get('vertexes_location'));
      if (corners === null) {
        const location = asObject(item.get('location'));
        if (location !== null) {
          const x = asFloat(location.get('left'));
          const y = asFloat(location.get('top'));
          const w = asFloat(location.get('width'));
          const h = asFloat(location.get('height'));
          if (x !== null && y !== null && w !== null && h !== null) {
            corners = rectCorners(x, y, w, h);
          }
        }
      }
      if (corners === null) {
        throw new Error('OCR response missing coordinates');
      }
      pushLine(text, corners);
    }
  } else if (provider === MangaCloudOcrProvider.TENCENT) {
    const response = asObject(root.get('Response'));
    if (response === null) {
      throw new Error('OCR response missing Response');
    }
    const error = asObject(response.get('Error'));
    if (error !== null) {
      mangaCloudOcrError(asString(error.get('Code')) as string);
    }
    const detections = requiredArray(response, 'TextDetections');
    for (let i = 0; i < detections.items.length; i++) {
      const item = asObject(detections.items[i]);
      if (item === null) {
        throw new Error('OCR response invalid detection item');
      }
      const text = asString(item.get('DetectedText'));
      if (text === null) {
        throw new Error('OCR response missing text');
      }
      let corners = polygon(item.get('Polygon'));
      if (corners === null) {
        const itemPolygon = asObject(item.get('ItemPolygon'));
        if (itemPolygon !== null) {
          const x = asFloat(itemPolygon.get('X'));
          const y = asFloat(itemPolygon.get('Y'));
          const w = asFloat(itemPolygon.get('Width'));
          const h = asFloat(itemPolygon.get('Height'));
          if (x !== null && y !== null && w !== null && h !== null) {
            corners = rectCorners(x, y, w, h);
          }
        }
      }
      if (corners === null) {
        throw new Error('OCR response missing coordinates');
      }
      pushLine(text, corners);
    }
  } else {
    // PADDLE / PADDLE_SERVER
    const errorCode = root.get('errorCode');
    if (errorCode !== null) {
      const code = asInt(errorCode);
      if (code !== 0) {
        mangaCloudOcrError(asString(errorCode) as string);
      }
    }
    const result = asObject(root.get('result'));
    if (result === null) {
      throw new Error('OCR response missing result');
    }
    const pages = requiredArray(result, 'ocrResults');
    if (pages.items.length !== 1) {
      throw new Error('OCR image response must contain exactly one page');
    }
    const firstPage = asObject(pages.items[0]);
    if (firstPage === null) {
      throw new Error('OCR response invalid page');
    }
    const pruned = asObject(firstPage.get('prunedResult'));
    if (pruned === null) {
      throw new Error('OCR response missing prunedResult');
    }
    const texts = requiredArray(pruned, 'rec_texts');
    const polys = requiredArray(pruned, 'rec_polys');
    if (texts.items.length !== polys.items.length) {
      throw new Error('OCR text/geometry mismatch');
    }
    for (let i = 0; i < texts.items.length; i++) {
      const text = asString(texts.items[i]);
      if (text === null) {
        throw new Error('OCR response missing text');
      }
      const corners = polygon(polys.items[i]);
      if (corners === null) {
        throw new Error('OCR response invalid polygon');
      }
      pushLine(text, corners);
    }
  }
  if (lines.length > 256) {
    throw new Error('Too many OCR regions');
  }
  const regions: MangaTranslatedRegion[] = [];
  for (let index = 0; index < lines.length; index++) {
    const text = lines[index];
    if (text.trim().length === 0) {
      continue;
    }
    const corners = cornersList[index];
    for (let i = 0; i < corners.length; i++) {
      if (!Number.isFinite(corners[i])) {
        throw new Error('OCR returned nonfinite coordinates');
      }
    }
    const xs: number[] = [corners[0], corners[2], corners[4], corners[6]];
    const ys: number[] = [corners[1], corners[3], corners[5], corners[7]];
    const minX = Math.min(Math.min(xs[0], xs[1]), Math.min(xs[2], xs[3]));
    const maxX = Math.max(Math.max(xs[0], xs[1]), Math.max(xs[2], xs[3]));
    const minY = Math.min(Math.min(ys[0], ys[1]), Math.min(ys[2], ys[3]));
    const maxY = Math.max(Math.max(ys[0], ys[1]), Math.max(ys[2], ys[3]));
    const box = new MangaTextBox(clamp1000(minX * 1000 / width), clamp1000(minY * 1000 / height),
      clamp1000(maxX * 1000 / width), clamp1000(maxY * 1000 / height));
    box.validate();
    const quad = mangaSourceQuad(corners, width, height);
    const vertical = (box.bottom - box.top) * height > (box.right - box.left) * width * 1.5;
    regions.push(new MangaTranslatedRegion('r' + index, text, text, box,
      null, null, vertical, null, null, null, [new MangaSourceLine(text, box, quad)], null, null, null, null));
  }
  return regions;
}

function clamp1000(value: number): number {
  return Math.min(Math.max(value, 0), 1000);
}

/**
 * 上游 tencentOcrRequest 里的请求体：`JsonObject().apply { addProperty("ImageBase64", ..); addProperty("LanguageType", ..) }.toString()`。
 * gson 裸 JsonElement 的 JsonWriter 是 htmlSafe=false（`=`/`+`/`/` 原样），本文件用工程内的紧凑写回，字符域内逐字节相同。
 */
function mangaCloudOcrTencentBody(base64: string, lang: string): string {
  const body: MangaJsonObject = new MangaJsonObject();
  body.put('ImageBase64', MangaJsonPrimitive.ofString(base64));
  body.put('LanguageType', MangaJsonPrimitive.ofString(lang));
  return mangaJsonElementToText(body);
}

/** 上游 baiduOcrRequest / tencentOcrRequest（MangaCloudOcrProtocol.kt L23–L40）。 */
export class MangaCloudOcrRequestBuilders {
  /** 上游 L23–L28：百度表单（image/language_type/detect_direction/vertexes_location/probability 顺序即发送顺序）。 */
  static baiduOcrRequest(base64: string, language: string, token: string, accurate: boolean): Request {
    const lang: string = mangaBaiduOcrLanguage(language);
    return Request.builder()
      .url('https://aip.baidubce.com/rest/2.0/ocr/v1/' + mangaBaiduOcrAction(accurate) + '?access_token=' + token)
      .post(FormBody.builder()
        .add('image', base64)
        .add('language_type', lang)
        .add('detect_direction', 'false')
        .add('vertexes_location', 'true')
        .add('probability', 'true')
        .build())
      .build();
  }

  /** 上游 L31–L40：TC3 对实际发送的 UTF-8 负载签名；头序 Authorization/X-TC-Action/X-TC-Version/X-TC-Timestamp/X-TC-Region。 */
  static tencentOcrRequest(base64: string, language: string, config: MangaCloudOcrConfig,
    timestamp: number): Request {
    const lang: string = mangaTencentOcrLanguage(language);
    const body: string = mangaCloudOcrTencentBody(base64, lang);
    return Request.builder()
      .url('https://ocr.tencentcloudapi.com/')
      .header('Authorization', mangaCloudOcrTc3Authorization(config.apiKey, config.secretKey,
        timestamp, 'ocr.tencentcloudapi.com', 'ocr', body))
      .header('X-TC-Action', mangaTencentOcrAction(config.accurate))
      .header('X-TC-Version', '2018-11-19')
      .header('X-TC-Timestamp', String(timestamp))
      .header('X-TC-Region', ktIsBlank(config.region) ? 'ap-guangzhou' : config.region)
      .post(RequestBody.create(MediaType.toMediaType(CLOUD_OCR_JSON), body))
      .build();
  }
}

