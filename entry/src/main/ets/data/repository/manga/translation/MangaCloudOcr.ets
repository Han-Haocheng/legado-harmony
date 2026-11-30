/**
 * MangaCloudOcr —— 上游 data/repository/manga/translation/MangaCloudOcr.kt（187 行）逐项复刻：repository 层编排。
 * 请求构造面（公开标识 / 错误码 / 语言表 / TC3 / 四家响应解析）已在同目录 MangaCloudOcrProtocol.ets；
 * 本文件只做「取配置 → 凭证校验 → 图片编码 → 选 provider 分支 → 发请求 → 归一化区域」，不复写任何一处。
 *
 * 判类（docs/arkts-three-layer-spec.md §2：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                             | 判类                                       | 本文件状态                                    |
 *  | constructor(client/timeouts/redirect) | 网络编排（超时/重试/重定向策略）           | 真实现（help/http 的 OkHttpClient）            |
 *  | identity(provider)                   | 纯数据（拼串）                             | 真实现（复用 Protocol 的 mangaCloudOcrPublicIdentity） |
 *  | detect(bitmap, language, provider)   | 编排（凭证校验 + 分支 + 归一化调用）       | 真实现；图片编码走注入端口                     |
 *  | baiduToken(config)                   | 网络 + token 缓存（身份哈希/寿命是纯算）   | 真实现                                         |
 *  | paddleOptions()                      | 纯算（JSON 树）                            | 真实现 + 对拍                                  |
 *  | paddleJob(bytes, config)             | 网络 + 轮询状态机（间隔放大是纯算）        | 真实现                                         |
 *  | json(request)                        | 编解码（复用 MangaJsonElement 树）         | 真实现                                         |
 *  | execute(request, transport)           | 传输（成功判定 / 8MB 上限 / 权限闸）       | 真实现（help/http 的 Call）                     |
 *  | 图片缩放 + JPEG 压缩（Base64 已落地）  | 像素（编码通道）                            | 真实现（MangaCloudOcrPixelEncoder -> MangaImageCodec） |
 *  | baiduOcrRequest / tencentOcrRequest   | 请求构造面                                 | 不在此文件：调用 Protocol 的 MangaCloudOcrRequestBuilders（那边 TODO） |
 *
 * TODO 共 1 类 / 2 处调用点（请求构建器）；编码端口 2026-11-30 已接 MangaImageCodec：
 *  ① TODO(依赖 MangaCloudOcrProtocol) detect 的 BAIDU / TENCENT 两个分支 —— 同一依赖的两处调用点，
 *     直接调那边的请求构建器，不自建第二份。
 * 已接（MangaCloudOcrPixelEncoder.encode）：ratio -> 缩放 -> 质量梯度 [92,80,65] -> 3MB 上限 -> NO_WRAP Base64。
 *  算术全部留在本文件（mangaCloudOcrScaleRatio / mangaCloudOcrScaledDimension / MANGA_CLOUD_OCR_JPEG_QUALITIES /
 *  mangaCloudOcrBase64），能力层（MangaImageCodec）只提供「缩放 / 编码 / Base64」的实现体，不搬算术。
 *  与上游 Skia 的字节级等价**未验证**：PixelMap.scale 的滤波档位、packToData 的 quality/format 实值（见 MangaImageCodec §4）。
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. 缩放比是 Float 运算：minOf(1f, 4096f / maxOf(w, h), sqrt(4_194_304f / (w.toLong() * h)))；
 *     分母 w.toLong() * h 是 Long 乘法，大图写成本端 Int 乘会溢出成负、sqrt 出 NaN。本实现用 double 承接。
 *  2. (w * ratio).roundToInt() 是 floor(x + 0.5)，不是 floor，也不是银行家舍入；最后 coerceAtLeast(1)。
 *  3. JPEG 质量序列 [92, 80, 65] 是「先试最优、只有超 3MB 才降档」，不是直接取最省；三级都超才报错。
 *  4. 3MB / 8MB 上限判据是 <=（恰好等于上限仍放行），写成 < 会把边界图判死。
 *  5. 百度 token 的身份是 MessageDigest.digest(...).toList().toString()：有符号字节数组的字符串，
 *     形如 [-12, 0, 127, -56, ...]（Java Byte 是 signed，200 写作 -56），分隔符是逗号加空格。
 *     写成无符号会让缓存永不复用。
 *  6. token 寿命 = now + ((expires_in ?: 300).coerceIn(120, 2_592_000) - 60) * 1000：
 *     下限 120 再减 60 得 60 秒；默认 300 得 240 秒；上限 30 天再减 60 秒。
 *  7. 轮询间隔 interval * 3 / 2 是 Long 整数除法（先乘 3 再整除 2：1→1、3→4），再 coerceAtMost(10_000)；
 *     且顺序是「先 delay 再放大」，第一次等待等于 pollMillis。
 *  8. jobId 正则 [A-Za-z0-9_-]{1,200} 是全匹配；access_token 正则 [A-Za-z0-9._-]+ 也是全匹配（点允许、斜杠不允许）。
 *  9. 结果 URL 只允许 https 或 host 属于 localhost / 127.0.0.1；这是「预签名地址不带凭据」的配套闸，别放宽成 http。
 * 10. 结果体必须是恰好一行非空白（空行 / 多行都失败），该行还得是 JSON 对象；空数组与「缺数组」在
 *     mangaCloudOcrRegions 里语义不同（无文字 vs 响应失败），本文件不吞。
 * 11. 凭证闸：apiKey/secretKey 不得含 ISO 控制字符（0x00–0x1F、0x7F–0x9F）；PADDLE_SERVER 允许空 apiKey；
 *     BAIDU/TENCENT 额外要求 secretKey 非空白。三条是依次的 require，不要合成一条。
 * 12. isNotBlank() 走 Kotlin 口径（U+00A0 不算空白）——复用 MangaCloudOcrConfigRepository 的 mangaCloudOcrKotlinTrim。
 * 13. 响应体 8MB 上限上游是逐块累计 check，本端一次性判总长；字节内容等价，只是超大响应会先驻留内存。
 * 14. PADDLE_SERVER 的 endpoint 要求无 userinfo / 无 query / 无 fragment；authScheme 只允许 Bearer 或 token，
 *     且只在 apiKey 非空时才校验（空 key 不看 scheme）。
 *
 * 形态差异：
 *  - Context 参数去掉（上游只用于 getString(R.string.*)）：文案改成导出常量 + 本端 Error。
 *    C 类平台替身，可证范围=消息文本与抛出时机；失效范围=多语言资源与宿主侧本地化。
 *  - suspend -> async/Promise；withTimeout -> Promise.race + 定时器；TimeoutCancellationException ->
 *    内部 MangaCloudOcrTimeoutSignal，再统一转「超时」消息（上游 catch 后还会 ensureActive 区分真取消；
 *    Promise 没有取消面，本端把超时与取消都视为超时）。
 *  - Mutex.withLock（token 缓存）-> 同一 isolate 内按调用顺序串行（同 MangaCloudOcrConfigRepository 口径）。
 *  - 上游超时靠协程取消把轮询打断（catch 里再 ensureActive）；本端 Promise 无法中断，所以用 MangaCloudOcrJobCancel
 *    标志让内层在下一轮开头退出（对应 ensureActive），并在 withTimeout 里对悬挂任务挂一个吞异常的 catch——
 *    否则超时后轮询副本会一直调度定时器，事件循环永不空闲（实测：对拍脚本因此挂住）。
 *  - delay(ms) -> setTimeout 的 Promise。
 *  - withContext(Dispatchers.IO) -> 不显式派发（@ohos.net.http 本身异步，本端无阻塞调用）。
 *  - android.graphics.Bitmap -> image.PixelMap；缩放/压缩/Base64 走 MangaCloudOcrImageEncoder 端口
 *    （默认实现 MangaCloudOcrPixelEncoder 已接 domain/reader/MangaImageCodec，Base64 仍在本文件 detect 侧）。
 *  - Bitmap.recycle -> 无对应动作：工作副本的生命周期归编码端口，本文件不持有图。
 *  - gson JsonObject -> MangaJsonElement 树；Nothing -> 抛 Error。
 *  - 上游默认 OkHttpClient() 是裸客户端；本端 OkHttpClient 必须由宿主注入 engine，
 *    默认取 HttpHelper.okHttpClient()（带 UA/Cookie/解压拦截器）。可证范围=超时/重定向/重试标志与上游一致；
 *    失效范围=多出的应用拦截器会补 UA 与解压。
 *  - permissionRequired 默认值用已移植的 LocalNetworkBlockedNotifier.requestPermissionIfNeeded。
 */
import { util } from '@kit.ArkTS';
import { image } from '@kit.ImageKit';
import { forName } from '../../../../utils/Charsets';
import { HttpHelper } from '../../../../help/http/HttpHelper';
import { IOException } from '../../../../help/http/IOException';
import { LocalNetworkBlockedNotifier } from '../../../../help/http/LocalNetworkBlockedNotifier';
import { MediaType } from '../../../../help/http/MediaType';
import { OkHttpClient } from '../../../../help/http/OkHttpClient';
import { FormBody, MultipartBody, RequestBody } from '../../../../help/http/RequestBody';
import { Request } from '../../../../help/http/Request';
import { Response } from '../../../../help/http/Response';
import { HttpUrl } from '../../../../help/http/HttpUrl';
import { MangaCloudOcrGateway } from '../../../../domain/gateway/MangaCloudOcrGateway';
import {
  MangaCloudOcrConfig,
  MangaCloudOcrPermissionRequiredException,
  MangaCloudOcrProvider
} from '../../../../domain/model/manga/MangaCloudOcr';
import { MangaTranslatedRegion } from '../../../../domain/model/manga/MangaTranslation';
import {
  MangaJsonElement,
  MangaJsonKind,
  MangaJsonObject,
  MangaJsonPrimitive,
  mangaJsonElementToText,
  mangaParseJsonElement
} from '../../../../domain/model/manga/MangaJsonElement';
import { mangaCloudOcrKotlinTrim } from './MangaCloudOcrConfigRepository';
import {
  CLOUD_OCR_JSON,
  MangaCloudOcrRequestBuilders,
  PADDLE_JOBS_URL,
  mangaCloudOcrError,
  mangaCloudOcrPublicIdentity,
  mangaCloudOcrRegions,
  mangaOcrSha256Bytes,
  mangaOcrUtf8
} from './MangaCloudOcrProtocol';
import { MangaPixelBuffer, mangaPixelBufferFromPixelMap } from '../../../../domain/reader/MangaPixelBuffer';
import {
  MangaEncodedImage,
  mangaImageEncodeWithinBudget,
  mangaImageScaleToSize
} from '../../../../domain/reader/MangaImageCodec';

/** 上游 R.string.manga_cloud_ocr_invalid_credentials */
export const MANGA_CLOUD_OCR_INVALID_CREDENTIALS: string = 'Invalid OCR credentials';
/** 上游 R.string.manga_cloud_ocr_credentials_required */
export const MANGA_CLOUD_OCR_CREDENTIALS_REQUIRED: string = 'OCR credentials required';
/** 上游 R.string.manga_cloud_ocr_image_too_large */
export const MANGA_CLOUD_OCR_IMAGE_TOO_LARGE: string = 'OCR image too large';
/** 上游 R.string.manga_cloud_ocr_endpoint_required */
export const MANGA_CLOUD_OCR_ENDPOINT_REQUIRED: string = 'OCR endpoint required';
/** 上游 R.string.manga_cloud_ocr_auth_failed */
export const MANGA_CLOUD_OCR_AUTH_FAILED: string = 'OCR authentication failed';
/** 上游 R.string.manga_cloud_ocr_job_failed */
export const MANGA_CLOUD_OCR_JOB_FAILED: string = 'OCR job failed';
/** 上游 R.string.manga_cloud_ocr_timeout */
export const MANGA_CLOUD_OCR_TIMEOUT: string = 'OCR request timed out';
/** 上游 R.string.local_network_permission_required */
export const MANGA_CLOUD_OCR_PERMISSION_REQUIRED: string = 'Local network permission required';
/** 上游 R.string.manga_cloud_ocr_invalid_response */
export const MANGA_CLOUD_OCR_INVALID_RESPONSE: string = 'OCR response invalid';
/** 上游 R.string.manga_cloud_ocr_network_failed */
export const MANGA_CLOUD_OCR_NETWORK_FAILED: string = 'OCR network request failed';

/** 上游 JPEG 质量序列 [92, 80, 65]。 */
export const MANGA_CLOUD_OCR_JPEG_QUALITIES: number[] = [92, 80, 65];
/** 上游 3 * 1024 * 1024。 */
export const MANGA_CLOUD_OCR_MAX_IMAGE_BYTES: number = 3 * 1024 * 1024;
/** 上游 8 * 1024 * 1024。 */
export const MANGA_CLOUD_OCR_MAX_RESPONSE_BYTES: number = 8 * 1024 * 1024;
/** 上游百度取 token 的地址（上游内联在 baiduToken 里，此处提成常量便于核对）。 */
export const MANGA_CLOUD_OCR_BAIDU_TOKEN_URL: string = 'https://aip.baidubce.com/oauth/2.0/token';
/** 上游轮询上限 10_000ms。 */
export const MANGA_CLOUD_OCR_MAX_POLL_MILLIS: number = 10000;

const MANGA_CLOUD_OCR_UTF8: string = 'UTF-8';

/** 上游调用点上的 require(...)（本端 throw）。 */
function mangaCloudOcrRequire(condition: boolean, message: string): void {
  if (!condition) {
    throw new Error(message);
  }
}

/** Kotlin Char.isISOControl：0x00–0x1F 与 0x7F–0x9F。 */
export function mangaCloudOcrIsIsoControl(code: number): boolean {
  return (code >= 0x00 && code <= 0x1f) || (code >= 0x7f && code <= 0x9f);
}

function mangaCloudOcrHasIsoControl(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    if (mangaCloudOcrIsIsoControl(text.charCodeAt(i))) {
      return true;
    }
  }
  return false;
}

/** Kotlin Char.isWhitespace 口径的 isNotBlank（复用 ConfigRepository 的 trim）。 */
export function mangaCloudOcrIsNotBlank(text: string): boolean {
  return mangaCloudOcrKotlinTrim(text).length > 0;
}

/**
 * 上游 detect 开头的三条 require，顺序与条件逐字对齐（见静默差异 11）。
 */
export function mangaCloudOcrValidateCredentials(provider: MangaCloudOcrProvider,
  config: MangaCloudOcrConfig): void {
  mangaCloudOcrRequire(!mangaCloudOcrHasIsoControl(config.apiKey) && !mangaCloudOcrHasIsoControl(config.secretKey),
    MANGA_CLOUD_OCR_INVALID_CREDENTIALS);
  mangaCloudOcrRequire(provider === MangaCloudOcrProvider.PADDLE_SERVER || mangaCloudOcrIsNotBlank(config.apiKey),
    MANGA_CLOUD_OCR_CREDENTIALS_REQUIRED);
  mangaCloudOcrRequire((provider !== MangaCloudOcrProvider.BAIDU && provider !== MangaCloudOcrProvider.TENCENT) ||
    mangaCloudOcrIsNotBlank(config.secretKey), MANGA_CLOUD_OCR_CREDENTIALS_REQUIRED);
}

/** 上游 detect 里的缩放比：min(1, 4096/长边, sqrt(4M/像素数))，全部按浮点算（见静默差异 1）。 */
export function mangaCloudOcrScaleRatio(width: number, height: number): number {
  const longSide: number = Math.max(width, height);
  return Math.min(1, Math.min(4096 / longSide, Math.sqrt(4194304 / (width * height))));
}

/** 上游 (size * ratio).roundToInt().coerceAtLeast(1)（见静默差异 2）。 */
export function mangaCloudOcrScaledDimension(size: number, ratio: number): number {
  const rounded: number = Math.floor(size * ratio + 0.5);
  return rounded < 1 ? 1 : rounded;
}

/** 上游 (interval * 3 / 2).coerceAtMost(10_000)：Long 整数除法（见静默差异 7）。 */
export function mangaCloudOcrNextPollInterval(interval: number): number {
  const grown: number = Math.trunc(interval * 3 / 2);
  return grown > MANGA_CLOUD_OCR_MAX_POLL_MILLIS ? MANGA_CLOUD_OCR_MAX_POLL_MILLIS : grown;
}

/**
 * 上游 token 寿命：((expires_in ?: 300).coerceIn(120, 2_592_000) - 60) * 1000（毫秒，见静默差异 6）。
 * expiresIn 为 null 时用缺省 300。
 */
export function mangaCloudOcrTokenTtlMillis(expiresIn: number | null): number {
  const raw: number = expiresIn === null ? 300 : expiresIn;
  const clamped: number = Math.min(Math.max(raw, 120), 2592000);
  return (clamped - 60) * 1000;
}

/**
 * 上游 token 身份：SHA-256('apiKey' + NUL + 'secretKey') 的有符号字节列表的 toString（见静默差异 5）。
 * 复用 Protocol 的 SHA-256 / UTF-8 实现，不复制第二份。
 */
export function mangaCloudOcrTokenIdentity(apiKey: string, secretKey: string): string {
  const digest: number[] = mangaOcrSha256Bytes(mangaOcrUtf8(apiKey + '\u0000' + secretKey));
  const parts: string[] = [];
  for (let i = 0; i < digest.length; i++) {
    const signed: number = digest[i] > 127 ? digest[i] - 256 : digest[i];
    parts.push(String(signed));
  }
  return '[' + parts.join(', ') + ']';
}

/** 上游 paddleOptions()：4 个布尔属性，键序即 JSON 文本顺序（PADDLE_SERVER 体与 PADDLE 的 optionalPayload 共用）。 */
export function mangaCloudOcrPaddleOptions(): MangaJsonObject {
  const options = new MangaJsonObject();
  options.put('useDocOrientationClassify', MangaJsonPrimitive.ofBoolean(false));
  options.put('useDocUnwarping', MangaJsonPrimitive.ofBoolean(false));
  options.put('useTextlineOrientation', MangaJsonPrimitive.ofBoolean(true));
  options.put('visualize', MangaJsonPrimitive.ofBoolean(false));
  return options;
}

/** 上游 paddleOptions().toString()（gson 紧凑文本）。 */
export function mangaCloudOcrPaddleOptionsText(): string {
  return mangaJsonElementToText(mangaCloudOcrPaddleOptions());
}

/** 上游 PADDLE_SERVER 分支的请求体：paddleOptions() + file(base64) + fileType(1)。 */
export function mangaCloudOcrPaddleServerBody(base64: string): string {
  const body: MangaJsonObject = mangaCloudOcrPaddleOptions();
  body.put('file', MangaJsonPrimitive.ofString(base64));
  body.put('fileType', MangaJsonPrimitive.ofNumber('1'));
  return mangaJsonElementToText(body);
}

/** 上游 require(config.model in setOf("PP-OCRv6", "PP-OCRv5", "PP-OCRv5-latin"))。 */
export function mangaCloudOcrModelSupported(model: string): boolean {
  return model === 'PP-OCRv6' || model === 'PP-OCRv5' || model === 'PP-OCRv5-latin';
}

/** gson JsonPrimitive.asString 的口径：字符串/数字/布尔取字面量，对象与数组没有字面量。 */
export function mangaCloudOcrJsonLiteral(element: MangaJsonElement | null): string | null {
  if (element === null) {
    return null;
  }
  if (element.kind === MangaJsonKind.STRING || element.kind === MangaJsonKind.NUMBER ||
    element.kind === MangaJsonKind.BOOLEAN) {
    return (element as MangaJsonPrimitive).content;
  }
  return null;
}

/** gson JsonPrimitive.asInt 的口径（只认 JSON 数字原文）。 */
export function mangaCloudOcrJsonInt(element: MangaJsonElement | null): number | null {
  if (element === null || element.kind !== MangaJsonKind.NUMBER) {
    return null;
  }
  const value: number = Number((element as MangaJsonPrimitive).content);
  return Number.isFinite(value) ? Math.trunc(value) : null;
}

/** 上游 lineSequence().filter(String::isNotBlank)：按 CRLF / CR / LF 切行，再去掉 Kotlin 口径的空白行。 */
export function mangaCloudOcrNonBlankLines(text: string): string[] {
  const out: string[] = [];
  const lines: string[] = text.split(/\r\n|\r|\n/);
  for (const line of lines) {
    if (mangaCloudOcrKotlinTrim(line).length > 0) {
      out.push(line);
    }
  }
  return out;
}

/** 上游 toString(Charsets.UTF_8)。 */
function mangaCloudOcrUtf8Text(bytes: Uint8Array): string {
  return forName(MANGA_CLOUD_OCR_UTF8).decode(bytes);
}

/** 上游 delay(milliseconds)。 */
function mangaCloudOcrDelay(milliseconds: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(() => {
      resolve();
    }, milliseconds);
  });
}

/** withTimeout 的超时哨兵（上游是 TimeoutCancellationException，本端只需区分「是超时」）。 */
class MangaCloudOcrTimeoutSignal extends Error {
  constructor() {
    super('OCR job timeout');
    this.name = 'MangaCloudOcrTimeoutSignal';
  }
}

/** 作业取消标志：对应上游协程取消（见文件头形态差异）。 */
class MangaCloudOcrJobCancel {
  canceled: boolean = false;
}

/** 上游 withTimeout(jobTimeoutMillis)：先到者决定结果，超时后清理定时器。 */
async function mangaCloudOcrWithTimeout<T>(task: Promise<T>, millis: number): Promise<T> {
  // 超时赢下竞速后，被放弃的任务仍可能以取消哨兵收尾；先挂 catch 免得变成未处理拒绝。
  task.catch((_error: Object) => {
  });
  let timer: number = -1;
  const timeout: Promise<T> = new Promise<T>((_resolve: (value: T) => void,
    reject: (reason: Object) => void) => {
    timer = setTimeout(() => {
      reject(new MangaCloudOcrTimeoutSignal());
    }, millis);
  });
  try {
    return await Promise.race([task, timeout]);
  } finally {
    if (timer !== -1) {
      clearTimeout(timer);
    }
  }
}

/** 编码端口返回的成品：像素尺寸（归一化用）与 JPEG 字节。 */
export class MangaCloudOcrEncodedImage {
  readonly width: number;
  readonly height: number;
  readonly bytes: Uint8Array;

  constructor(width: number, height: number, bytes: Uint8Array) {
    this.width = width;
    this.height = height;
    this.bytes = bytes;
  }
}

/**
 * 图片编码端口：上游在 detect 里内联做的「按三重上限缩放 → 三档 JPEG 质量取第一个 <=3MB → Base64」。
 * 默认实现（MangaCloudOcrPixelEncoder）已接 domain/reader/MangaImageCodec；端口保留注入点，
 * 所以 detect 的编排（凭证校验 / 分支选择 / 尺寸归一化 / 错误传播 / 3MB 上限）仍可单独对拍。
 * 未与上游 Skia 对拍的部分：真实缩放滤波、JPEG 编码字节、平台压缩质量（见 MangaImageCodec §4）。
 */
export interface MangaCloudOcrImageEncoder {
  encode(bitmap: image.PixelMap, qualities: number[]): Promise<MangaCloudOcrEncodedImage>;
}

/**
 * 默认端口：接 domain/reader/MangaImageCodec（缩放 + JPEG 质量梯度 + 3MB 上限 + Base64）。
 * 上游像素段（MangaCloudOcr.kt:63-72）的顺序在这里不改写：
 *  ① ratio = min(1, 4096/长边, sqrt(4M/像素数)) —— 复用本文件 mangaCloudOcrScaleRatio（Long 乘法口径见静默差异 1）；
 *  ② 只在 ratio < 1 时缩放（上游 `if (ratio < 1f)`），边长 (size * ratio).roundToInt().coerceAtLeast(1)
 *     —— 复用 mangaCloudOcrScaledDimension；滤波走 MangaImageCodec.mangaImageScaleToSize(..., true)，
 *     即 PixelMap.scale + AntiAliasingLevel.LOW（「双线性≈LOW」是推断，**未验证**，见 MangaImageCodec §4）；
 *  ③ 质量梯度 [92, 80, 65]：按入参顺序取第一个 <= 3MB 的档 —— 复用 mangaImageEncodeWithinBudget；
 *     全超预算时转成上游 R.string.manga_cloud_ocr_image_too_large（对应上游 MangaCloudOcr.kt:71 的 require）。
 *  ④ Base64 不在此处重复：detect 已用 mangaCloudOcrBase64（NO_WRAP），保持单一实现。
 * 所有权：bitmap 归调用方，本类只读它的像素；工作副本是内存里的 MangaPixelBuffer（没有 PixelMap 句柄），
 * 因此无需 release —— 上游 finally 回收的是缩放出来的工作位图，本端这份就是纯数组。
 */
export class MangaCloudOcrPixelEncoder implements MangaCloudOcrImageEncoder {
  async encode(bitmap: image.PixelMap, qualities: number[]): Promise<MangaCloudOcrEncodedImage> {
    const info: image.ImageInfo = bitmap.getImageInfoSync();
    const sourceWidth: number = info.size.width;
    const sourceHeight: number = info.size.height;
    const ratio: number = mangaCloudOcrScaleRatio(sourceWidth, sourceHeight);
    let working: MangaPixelBuffer = await mangaPixelBufferFromPixelMap(bitmap);
    if (ratio < 1) {
      working = await mangaImageScaleToSize(working,
        mangaCloudOcrScaledDimension(sourceWidth, ratio), mangaCloudOcrScaledDimension(sourceHeight, ratio), true);
    }
    let encoded: MangaEncodedImage;
    try {
      encoded = await mangaImageEncodeWithinBudget(working, qualities, MANGA_CLOUD_OCR_MAX_IMAGE_BYTES);
    } catch (error) {
      const message: string = error instanceof Error ? error.message : String(error);
      if (message.indexOf('编码超过预算') >= 0) {
        throw new Error(MANGA_CLOUD_OCR_IMAGE_TOO_LARGE);
      }
      // ArkTS 只允许抛 Error 及其子类（arkts-limited-throw）：catch 形参静态类型是 unknown/any 时要显式收窄。
      throw error as Error;
    }
    return new MangaCloudOcrEncodedImage(working.width, working.height, new Uint8Array(encoded.bytes));
  }
}

/** OCR only. Requests are not automatically retried, and never fall back to another paid provider. */
export class MangaCloudOcr {
  private readonly configs: MangaCloudOcrGateway;
  private readonly jobsUrl: string;
  private readonly pollMillis: number;
  private readonly jobTimeoutMillis: number;
  private readonly permissionRequired: (host: string) => boolean;
  private readonly encoder: MangaCloudOcrImageEncoder;
  private readonly client: OkHttpClient;
  private readonly publicClient: OkHttpClient;
  /** 上游 Mutex（本端按调用顺序串行，见文件头形态差异） */
  private tokenQueue: Promise<void> = new Promise<void>((resolve: () => void) => {
    resolve();
  });
  private tokenIdentity: string = '';
  private token: string = '';
  private tokenExpires: number = 0;

  constructor(configs: MangaCloudOcrGateway, suppliedClient: OkHttpClient | null = null,
    jobsUrl: string = PADDLE_JOBS_URL, pollMillis: number = 1000, jobTimeoutMillis: number = 180000,
    permissionRequired: (host: string) => boolean =
      (host: string): boolean => LocalNetworkBlockedNotifier.requestPermissionIfNeeded(host),
    encoder: MangaCloudOcrImageEncoder | null = null) {
    this.configs = configs;
    this.jobsUrl = jobsUrl;
    this.pollMillis = pollMillis;
    this.jobTimeoutMillis = jobTimeoutMillis;
    this.permissionRequired = permissionRequired;
    this.encoder = encoder === null ? new MangaCloudOcrPixelEncoder() : encoder;
    const supplied: OkHttpClient = suppliedClient === null ? HttpHelper.okHttpClient() : suppliedClient;
    this.client = supplied.newBuilder()
      .connectTimeout(20000)
      .readTimeout(90000)
      .writeTimeout(60000)
      .callTimeout(120000)
      .retryOnConnectionFailure(false)
      .followRedirects(false)
      .followSslRedirects(false)
      .build();
    this.publicClient = this.client.newBuilder()
      .followRedirects(true)
      .followSslRedirects(true)
      .build();
  }

  /** 上游 suspend fun identity(provider) = cloudOcrPublicIdentity(provider, configs.get(provider)) */
  async identity(provider: MangaCloudOcrProvider): Promise<string> {
    const config: MangaCloudOcrConfig = await this.configs.get(provider);
    return mangaCloudOcrPublicIdentity(provider, config);
  }

  /**
   * 上游 suspend fun detect(bitmap, language, provider)：
   * 取配置 → 三条凭证 require → 图片编码（像素端口）→ 3MB 上限 → 按 provider 取 JSON 根 → 归一化区域。
   */
  async detect(bitmap: image.PixelMap, language: string,
    provider: MangaCloudOcrProvider): Promise<MangaTranslatedRegion[]> {
    const config: MangaCloudOcrConfig = await this.configs.get(provider);
    mangaCloudOcrValidateCredentials(provider, config);
    const encoded: MangaCloudOcrEncodedImage = await this.encoder.encode(bitmap, MANGA_CLOUD_OCR_JPEG_QUALITIES);
    mangaCloudOcrRequire(encoded.bytes.length <= MANGA_CLOUD_OCR_MAX_IMAGE_BYTES, MANGA_CLOUD_OCR_IMAGE_TOO_LARGE);
    const base64: string = mangaCloudOcrBase64(encoded.bytes);
    let root: MangaJsonObject;
    if (provider === MangaCloudOcrProvider.BAIDU) {
      // TODO(依赖 MangaCloudOcrProtocol): 百度分支只能调那边的请求构建器（尚未落地，见其类注释），
      // 不在本文件自建第二份；语言表与 token 获取两侧都已就位。
      const request: Request = MangaCloudOcrRequestBuilders.baiduOcrRequest(base64, language,
        await this.baiduToken(config), config.accurate);
      root = await this.json(request);
    } else if (provider === MangaCloudOcrProvider.TENCENT) {
      // TODO(依赖 MangaCloudOcrProtocol): 同上，腾讯请求构建器在 Protocol 侧。
      const request: Request = MangaCloudOcrRequestBuilders.tencentOcrRequest(base64, language, config,
        Math.floor(Date.now() / 1000));
      root = await this.json(request);
    } else if (provider === MangaCloudOcrProvider.PADDLE) {
      root = await this.paddleJob(encoded.bytes, config);
    } else {
      root = await this.paddleServer(encoded, config);
    }
    return mangaCloudOcrRegions(provider, root, encoded.width, encoded.height);
  }

  /** 上游 PADDLE_SERVER 分支：目标地址 + 可选鉴权头 + file/fileType 体。 */
  private async paddleServer(encoded: MangaCloudOcrEncodedImage,
    config: MangaCloudOcrConfig): Promise<MangaJsonObject> {
    const url: HttpUrl | null = HttpUrl.toHttpUrlOrNull(config.endpoint.trim());
    mangaCloudOcrRequire(url !== null && url.userInfo.length === 0 && url.encodedQuery === null &&
      url.encodedFragment === null, MANGA_CLOUD_OCR_ENDPOINT_REQUIRED);
    const target: HttpUrl = url as HttpUrl;
    const body: string = mangaCloudOcrPaddleServerBody(mangaCloudOcrBase64(encoded.bytes));
    const builder = Request.builder()
      .urlOf(target)
      .post(RequestBody.create(MediaType.toMediaType(CLOUD_OCR_JSON), body));
    if (mangaCloudOcrIsNotBlank(config.apiKey)) {
      mangaCloudOcrRequire(config.authScheme === 'Bearer' || config.authScheme === 'token',
        MANGA_CLOUD_OCR_ENDPOINT_REQUIRED);
      builder.header('Authorization', config.authScheme + ' ' + config.apiKey);
    }
    return this.json(builder.build());
  }

  /** 上游 private suspend fun baiduToken(config)：身份未变且未过期就复用，否则换新 token。 */
  private async baiduToken(config: MangaCloudOcrConfig): Promise<string> {
    return this.withTokenLock(async (): Promise<string> => {
      const identity: string = mangaCloudOcrTokenIdentity(config.apiKey, config.secretKey);
      if (identity === this.tokenIdentity && this.tokenExpires > Date.now()) {
        return this.token;
      }
      const form: FormBody = FormBody.builder()
        .add('grant_type', 'client_credentials')
        .add('client_id', config.apiKey)
        .add('client_secret', config.secretKey)
        .build();
      const request: Request = Request.builder().url(MANGA_CLOUD_OCR_BAIDU_TOKEN_URL).post(form).build();
      const root: MangaJsonObject = await this.json(request);
      const literal: string | null = mangaCloudOcrJsonLiteral(root.get('access_token'));
      if (literal === null || !/^[A-Za-z0-9._-]+$/.test(literal)) {
        throw new Error(MANGA_CLOUD_OCR_AUTH_FAILED);
      }
      this.token = literal;
      this.tokenIdentity = identity;
      this.tokenExpires = Date.now() + mangaCloudOcrTokenTtlMillis(mangaCloudOcrJsonInt(root.get('expires_in')));
      return literal;
    });
  }

  /** 上游 Mutex.withLock 的串行化（同一 isolate 内按调用顺序）。 */
  private async withTokenLock<T>(block: () => Promise<T>): Promise<T> {
    const previous: Promise<void> = this.tokenQueue;
    let release: () => void = () => {
    };
    this.tokenQueue = new Promise<void>((resolve: () => void) => {
      release = resolve;
    });
    await previous;
    try {
      return await block();
    } finally {
      release();
    }
  }

  /**
   * 上游 private suspend fun paddleJob(bytes, config)：提交 multipart 作业 → 轮询状态 → 拉取结果 JSON。
   * 外层 withTimeout 由 jobTimeoutMillis 控制；超时转「超时」文案。
   */
  private async paddleJob(bytes: Uint8Array, config: MangaCloudOcrConfig): Promise<MangaJsonObject> {
    const cancel = new MangaCloudOcrJobCancel();
    try {
      return await mangaCloudOcrWithTimeout(this.paddleJobInner(bytes, config, cancel), this.jobTimeoutMillis);
    } catch (error) {
      // 上游在 catch 里先 ensureActive() 再换文案：本端把取消标志打上，让内层下一轮直接退出。
      cancel.canceled = true;
      if (error instanceof MangaCloudOcrTimeoutSignal) {
        throw new Error(MANGA_CLOUD_OCR_TIMEOUT);
      }
      throw error as Error;
    }
  }

  /** 上游 paddleJob 的 withTimeout 内层：提交 + 轮询 + 结果下载。 */
  private async paddleJobInner(bytes: Uint8Array, config: MangaCloudOcrConfig,
    cancel: MangaCloudOcrJobCancel): Promise<MangaJsonObject> {
    mangaCloudOcrRequire(mangaCloudOcrModelSupported(config.model), 'OCR model unsupported: ' + config.model);
    const body: MultipartBody = MultipartBody.builder()
      .setType(MediaType.toMediaType('multipart/form-data'))
      .addFormDataValue('model', config.model)
      .addFormDataValue('optionalPayload', mangaCloudOcrPaddleOptionsText())
      .addFormDataPart('file', 'manga.jpg', RequestBody.fromBytes(MediaType.toMediaType('image/jpeg'), bytes))
      .build();
    const submission: Request = Request.builder()
      .url(this.jobsUrl)
      .post(body)
      .header('Authorization', 'Bearer ' + config.apiKey)
      .build();
    const submitted: MangaJsonObject = this.unwrap(await this.json(submission));
    const jobIdText: string | null = mangaCloudOcrJsonLiteral(submitted.get('jobId'));
    if (jobIdText === null || !/^[A-Za-z0-9_-]{1,200}$/.test(jobIdText)) {
      throw new Error('OCR response missing jobId');
    }
    let interval: number = this.pollMillis;
    for (let round = 0; round < 100000; round++) {
      if (cancel.canceled) {
        // 对应上游 currentCoroutineContext().ensureActive()：超时后不再发下一次轮询。
        throw new MangaCloudOcrTimeoutSignal();
      }
      const statusRequest: Request = Request.builder()
        .url(this.jobsUrl + '/' + jobIdText)
        .get()
        .header('Authorization', 'Bearer ' + config.apiKey)
        .build();
      const status: MangaJsonObject = this.unwrap(await this.json(statusRequest));
      const state: string | null = mangaCloudOcrJsonLiteral(status.get('state'));
      if (state === 'done') {
        return await this.paddleJobResult(status);
      }
      if (state === 'failed') {
        throw new Error(MANGA_CLOUD_OCR_JOB_FAILED);
      }
      if (state === 'pending' || state === 'running') {
        await mangaCloudOcrDelay(interval);
        interval = mangaCloudOcrNextPollInterval(interval);
        continue;
      }
      throw new Error('OCR response invalid job state');
    }
    throw new Error('OCR response invalid job state');
  }

  /** 上游 done 分支：结果地址只允许 https / 本机，结果体恰好一行 JSON 对象。 */
  private async paddleJobResult(status: MangaJsonObject): Promise<MangaJsonObject> {
    const resultObject: MangaJsonElement | null = status.get('resultUrl');
    const jsonUrlText: string | null = resultObject instanceof MangaJsonObject
      ? mangaCloudOcrJsonLiteral((resultObject as MangaJsonObject).get('jsonUrl')) : null;
    const url: HttpUrl | null = jsonUrlText === null ? null : HttpUrl.toHttpUrlOrNull(jsonUrlText);
    mangaCloudOcrRequire(url !== null && ((url as HttpUrl).scheme === 'https' ||
      (url as HttpUrl).host === 'localhost' || (url as HttpUrl).host === '127.0.0.1'),
    'OCR result URL invalid');
    // 预签名地址不带凭据：走 publicClient，且绝不下载预览图。
    const resultRequest: Request = Request.builder().urlOf(url as HttpUrl).get().build();
    const text: string = mangaCloudOcrUtf8Text(await this.execute(resultRequest, this.publicClient));
    const lines: string[] = mangaCloudOcrNonBlankLines(text);
    mangaCloudOcrRequire(lines.length === 1, 'OCR image response must contain one result');
    const parsed: MangaJsonElement | null = mangaParseJsonElement(lines[0]);
    mangaCloudOcrRequire(parsed instanceof MangaJsonObject, 'OCR image response must contain one object');
    return parsed as MangaJsonObject;
  }

  /** 上游 unwrap：code 非 0 走 cloudOcrError，缺 data 报错。 */
  private unwrap(root: MangaJsonObject): MangaJsonObject {
    const code: MangaJsonElement | null = root.get('code');
    if (code !== null) {
      const value: number | null = mangaCloudOcrJsonInt(code);
      mangaCloudOcrRequire(value !== null, MANGA_CLOUD_OCR_INVALID_RESPONSE);
      if ((value as number) !== 0) {
        const literal: string | null = mangaCloudOcrJsonLiteral(code);
        mangaCloudOcrError(literal === null ? '' : literal);
      }
    }
    const data: MangaJsonElement | null = root.get('data');
    mangaCloudOcrRequire(data instanceof MangaJsonObject, 'OCR response missing data');
    return data as MangaJsonObject;
  }

  /** 上游 private suspend fun json(request)：发请求 + 解析为 JSON 对象。 */
  private async json(request: Request): Promise<MangaJsonObject> {
    const text: string = mangaCloudOcrUtf8Text(await this.execute(request, null));
    const parsed: MangaJsonElement | null = mangaParseJsonElement(text);
    mangaCloudOcrRequire(parsed instanceof MangaJsonObject, MANGA_CLOUD_OCR_INVALID_RESPONSE);
    return parsed as MangaJsonObject;
  }

  /**
   * 上游 private suspend fun execute(request, transport)：权限闸 → 成功判定 → 8MB 上限。
   * 上游 onFailure 把任何 IO 失败都换成本地文案的 IOException；本端同口径。
   */
  async execute(request: Request, transport: OkHttpClient | null = null): Promise<Uint8Array> {
    if (this.permissionRequired(request.url.host)) {
      throw new MangaCloudOcrPermissionRequiredException(MANGA_CLOUD_OCR_PERMISSION_REQUIRED);
    }
    const client: OkHttpClient = transport === null ? this.client : transport;
    let response: Response;
    try {
      response = await client.newCall(request).execute();
    } catch (error) {
      throw new IOException(MANGA_CLOUD_OCR_NETWORK_FAILED);
    }
    if (!response.isSuccessful()) {
      throw new Error('OCR service HTTP ' + response.code);
    }
    const bytes: Uint8Array = response.body.bytes();
    mangaCloudOcrRequire(bytes.length <= MANGA_CLOUD_OCR_MAX_RESPONSE_BYTES, 'OCR response too large');
    return bytes;
  }
}

/** 上游 Base64.encodeToString(bytes, Base64.NO_WRAP)：本端按平台 Base64 实现（不换行、无尾随换行）。 */
function mangaCloudOcrBase64(bytes: Uint8Array): string {
  return new util.Base64Helper().encodeToStringSync(bytes);
}
