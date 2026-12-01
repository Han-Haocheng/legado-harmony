/**
 * 上游 lib/webdav/WebDav.kt（512 行）中「阅读进度同步」用到的子集落地。
 *
 * 复用的是本仓既有的 help/http（okhttp 移植层），不是新造 HTTP 客户端：
 *  - OkHttpClient / 拦截器 / Cookie    -> help/http/HttpHelper.okHttpClient()
 *  - newCallResponse(call.await)       -> help/http/OkHttpUtils.newCallResponse
 *  - RequestBody / MediaType           -> help/http/RequestBody / help/http/MediaType
 *  - Response.isSuccessful / body      -> help/http/Response / help/http/ResponseBody
 *
 * 平台能力缺口（决定本文件的实现面）：@ohos.net.http 的 RequestMethod 枚举只有
 * OPTIONS/GET/HEAD/POST/PUT/DELETE/TRACE/CONNECT/PATCH
 * （/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/@ohos.net.http.d.ts:1927-2036），
 * 没有 WebDAV 的 PROPFIND / MKCOL；OhosHttpEngine 对未知方法回落到 GET
 * （help/http/OhosHttpEngine.ets:79-96 toOhosMethod，default 分支回落 GET）。因此：
 *  - check()：上游用 PROPFIND Depth:0 判 code != 401，本端改用 GET 走同一判定规则
 *    （401 = 账号密码错；其他状态码都算「服务可达」）；
 *  - exists()：上游用 PROPFIND Depth:0 的 isSuccessful，本端用 GET 的 isSuccessful
 *    （对目录不可靠，仅供 makeAsDir 语义对照，实际已被 makeAsDir 的显式缺口取代）；
 *  - makeAsDir()：MKCOL 无平台 API，显式抛 WebDavException，**不返回 true 冒充「目录已建」**；
 *  - 进度读写本身（GET 下载 / PUT 上传）不需要 PROPFIND，完整可用。
 *
 * 与上游的其它差异（不影响字节内容）：
 *  - 上游用 okhttp Interceptor 给同 host 请求加 Authorization 头（WebDav.kt:126-146），
 *    本端每个请求直接 addHeader（单请求语义等价）；
 *  - 上游 callTimeout(0)（不超时），本端沿用 HttpHelper.okHttpClient 的超时配置；
 *  - 上游 URL 先 URLEncoder.encode 再做 toHttpUrl（WebDav.kt:106-116），本端交给
 *    help/http/HttpUrl.toHttpUrl 做同样的 path 段编码（已含非 ASCII 的 UTF-8 %XX）；
 *  - 上游 checkResult 用 Jsoup 解 s:exception/s:message，本端不做 XML 解析，
 *    404 直接抛 ObjectNotFoundException，其余非 2xx 抛 WebDavException（带响应体前 200 字）。
 */
import { HttpHelper } from '../http/HttpHelper';
import { newCallResponse, text } from '../http/OkHttpUtils';
import { MediaType } from '../http/MediaType';
import { RequestBuilder } from '../http/Request';
import { RequestBody } from '../http/RequestBody';
import { Response } from '../http/Response';
import { Authorization } from './Authorization';
import { ObjectNotFoundException, WebDavException } from './WebDavException';

const DEFAULT_CONTENT_TYPE: string = 'application/octet-stream';

export class WebDav {
  readonly path: string;
  readonly authorization: Authorization;

  constructor(path: string, authorization: Authorization) {
    this.path = path;
    this.authorization = authorization;
  }

  /**
   * 上游 WebDav.kt:96-116：url.toString() 把 davs:// / dav:// 归一成 https:// / http://，
   * 再做 URL 编码。本端只做协议归一，path 编码交给 HttpUrl.toHttpUrl。
   */
  httpUrl(): string | null {
    const raw: string = this.path.replace('davs://', 'https://').replace('dav://', 'http://');
    if (raw.length === 0) {
      return null;
    }
    return raw;
  }

  /**
   * 上游 WebDav.kt:300-315 check()：Depth:0 的 PROPFIND，code != 401 视为可用；
   * 请求本身抛异常时 getOrDefault(true)（不把网络错误当成账号错误）。
   * 本端用 GET 代替 PROPFIND（原因见文件头），判定规则保持一致。
   */
  async check(): Promise<boolean> {
    const url: string | null = this.httpUrl();
    if (url === null) {
      return true;
    }
    const target: string = url;
    try {
      const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
        (b: RequestBuilder): void => {
          b.url(target);
          b.addHeader('Depth', '0');
          b.addHeader(this.authorization.name, this.authorization.data);
          b.method('GET', null);
        });
      return response.code !== 401;
    } catch (err) {
      return true;
    }
  }

  /** 上游 WebDav.kt:404-408 download(): ByteArray（downloadInputStream + readBytes） */
  async download(): Promise<Uint8Array> {
    const url: string | null = this.httpUrl();
    if (url === null) {
      throw new WebDavException('WebDav下载出错 url为空');
    }
    const target: string = url;
    const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
      (b: RequestBuilder): void => {
        b.url(target);
        b.addHeader(this.authorization.name, this.authorization.data);
      });
    this.checkResult(response);
    return response.body.bytes();
  }

  /** 上游 WebDav.kt:424-466 upload(byteArray, contentType) */
  async upload(content: Uint8Array, contentType: string = DEFAULT_CONTENT_TYPE): Promise<void> {
    try {
      const url: string | null = this.httpUrl();
      if (url === null) {
        throw new WebDavException('url不能为空');
      }
      const target: string = url;
      const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
        (b: RequestBuilder): void => {
          b.url(target);
          b.addHeader(this.authorization.name, this.authorization.data);
          b.method('PUT', RequestBody.fromBytes(MediaType.toMediaType(contentType), content));
        });
      this.checkResult(response);
    } catch (err) {
      throw new WebDavException('WebDav上传失败 ' + messageOf(err));
    }
  }

  /**
   * 上游 WebDav.kt:277-293 exists()：PROPFIND Depth:0 的 isSuccessful。
   * 本端改用 GET（平台无 PROPFIND，见文件头）；对目录不可靠，不要依赖它判目录存在。
   */
  async exists(): Promise<boolean> {
    const url: string | null = this.httpUrl();
    if (url === null) {
      return false;
    }
    const target: string = url;
    try {
      const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
        (b: RequestBuilder): void => {
          b.url(target);
          b.addHeader('Depth', '0');
          b.addHeader(this.authorization.name, this.authorization.data);
          b.method('GET', null);
        });
      return response.isSuccessful();
    } catch (err) {
      return false;
    }
  }

  /**
   * 上游 WebDav.kt:335-352 makeAsDir()：不存在则 MKCOL。
   * MKCOL 不在 @ohos.net.http 的 RequestMethod 里（见文件头），平台也没有其它可用入口
   * （SDK 26.0.0 的 kits 目录无 RemoteCommunicationKit / RCP，见 /opt/deveco-sdk 目录清单）。
   * 这里显式抛错：不做「假建目录」，也不返回 true 让上层以为目录已就绪。
   */
  async makeAsDir(): Promise<boolean> {
    throw new WebDavException('WebDav.makeAsDir: @ohos.net.http 无 MKCOL 方法，'
      + '无法创建远端目录（' + this.path + '）；需先在支持 WebDAV 的客户端或 legado Android 端建好目录');
  }

  /**
   * 上游 WebDav.kt:468-505 checkResult：非 2xx 即失败。
   * 本端不做 XML 错误体解析（见文件头），404 直接映射 ObjectNotFoundException
   * （服务端 404 的 s:exception 通常就是 ObjectNotFound）。
   */
  private checkResult(response: Response): void {
    if (response.isSuccessful()) {
      return;
    }
    const bodyText: string = text(response.body, 'utf-8');
    const preview: string = bodyText.length > 200 ? bodyText.substring(0, 200) : bodyText;
    if (response.code === 404) {
      throw new ObjectNotFoundException(this.path + ' 不存在 code:404');
    }
    const detail: string = response.message.length > 0 ? response.message : preview;
    throw new WebDavException(this.path + ' ' + String(response.code) + ':' + detail);
  }
}

function messageOf(err: Object): string {
  if (err instanceof Error) {
    return err.message;
  }
  return '未知错误';
}
