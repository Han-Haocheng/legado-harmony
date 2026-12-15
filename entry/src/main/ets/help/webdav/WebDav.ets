/**
 * 上游 lib/webdav/WebDav.kt（512 行）中「阅读进度同步 + 备份/恢复」用到的子集落地。
 *
 * 复用的是本仓既有的 help/http（okhttp 移植层），不是新造 HTTP 客户端：
 *  - OkHttpClient / 拦截器 / Cookie    -> help/http/HttpHelper.okHttpClient()
 *  - newCallResponse(call.await)       -> help/http/OkHttpUtils.newCallResponse
 *  - RequestBody / MediaType           -> help/http/RequestBody / help/http/MediaType
 *  - Response.isSuccessful / body      -> help/http/Response / help/http/ResponseBody
 *
 * 扩展方法（PROPFIND / MKCOL）的平台入口（2026-12-15 更正，旧「@ohos.net.http 无入口」结论作废）：
 *  - @ohos.net.http 的 RequestMethod 枚举（@ohos.net.http.d.ts:1927-2012）确实只有 9 个标准方法，
 *    没有 PROPFIND / MKCOL；但同文件 :401-416 有 customMethod?: string（@since 23），注释原文
 *    「Custom request method. For example, when the WebDAV extension protocol is implemented,
 *      customMethod has a higher priority than method.」；
 *  - 官方文档《通过HTTP发起WebDAV请求》（API 23 起）的 PUT/GET/MKCOL/DELETE/COPY/MOVE/PROPPATCH
 *    七个示例只给 customMethod、不给 method；
 *  - 因此未知方法走 customMethod，判定与映射见 help/http/OhosHttpMethod.ets +
 *    help/http/OhosHttpEngine.ets（旧 toOhosMethod 的 default->GET 静默降级已删）。
 *
 * 与上游的其它差异（不影响字节内容）：
 *  - 上游用 okhttp Interceptor 给同 host 请求加 Authorization 头（WebDav.kt:126-146），
 *    本端每个请求直接 addHeader（单请求语义等价）；
 *  - 上游 callTimeout(0)（不超时），本端沿用 HttpHelper.okHttpClient 的超时配置；
 *  - 上游 URL 先 URLEncoder.encode 再做 toHttpUrl（WebDav.kt:106-116），本端交给
 *    help/http/HttpUrl.toHttpUrl 做同样的 path 段编码（已含非 ASCII 的 UTF-8 %XX）；
 *  - 上游 parseBody 用 Jsoup（DOM + findNS/findNSPrefix），本端用零依赖纯函数
 *    help/webdav/WebDavXml.ets（等价规则与两处已知偏差写在该文件头）；
 *  - 上游 checkResult 用 Jsoup 解 s:exception/s:message，本端不做 XML 错误体解析，
 *    404 直接抛 ObjectNotFoundException，其余非 2xx 抛 WebDavException（带响应体前 200 字）；
 *  - 上游 downloadTo 用 FileOutputStream 流式拷贝，本端 FileUtils.writeBytes 一次落盘
 *    （字节内容一致；上游分块写，本端整块写）。
 *
 * 循环 import（形态说明）：WebDavFile 在 help/webdav/WebDavFile.ets，本文件 import 它来构造
 * listFiles/getWebDavFile 的返回值，而 WebDavFile 又需要 WebDav 本体。上游 Kotlin 用
 * `class WebDavFile : WebDav` 解决；ArkTS 编译成 ES module 后，`extends` 会在模块求值期读取
 * 尚未初始化的绑定（TDZ）。因此本端 WebDavFile 改成**组合**持有 WebDav（字段名 path /
 * authorization 保持不变），两边就都只在运行期引用对方，循环 import 无害。
 */
import { HttpHelper } from '../http/HttpHelper';
import { newCallResponse, text } from '../http/OkHttpUtils';
import { MediaType } from '../http/MediaType';
import { RequestBuilder } from '../http/Request';
import { RequestBody } from '../http/RequestBody';
import { Response } from '../http/Response';
import { Authorization } from './Authorization';
import { ObjectNotFoundException, WebDavException } from './WebDavException';
import { WebDavFile } from './WebDavFile';
import { WebDavXmlEntry, isDirResource, parseMultistatusEntries } from './WebDavXml';
import { getBaseUrl } from '../../service/source/BookSourceUtils';
import { getAbsoluteURL } from '../../service/source/engine/Utils';
import { FileUtils } from '../../utils/FileUtils';
import { Logger } from '../../utils/AppLog';

const DEFAULT_CONTENT_TYPE: string = 'application/octet-stream';

/** 上游 WebDav.kt:62-73 的 DIR 模板（%s 处插入调用方指定的属性） */
const DIR_TEMPLATE_HEAD: string = '<?xml version="1.0"?>\n'
  + '<a:propfind xmlns:a="DAV:">\n'
  + '  <a:prop>\n'
  + '    <a:displayname/>\n'
  + '    <a:resourcetype/>\n'
  + '    <a:getcontentlength/>\n'
  + '    <a:creationdate/>\n'
  + '    <a:getlastmodified/>\n';
const DIR_TEMPLATE_TAIL: string = '  </a:prop>\n</a:propfind>';

/** 上游 WebDav.kt:75-81 的 EXISTS 模板（默认命名空间写法） */
const EXISTS_BODY: string = '<?xml version="1.0"?>\n'
  + '<propfind xmlns="DAV:">\n'
  + '   <prop>\n'
  + '      <resourcetype />\n'
  + '   </prop>\n'
  + '</propfind>';

export class WebDav {
  readonly path: string;
  readonly authorization: Authorization;

  constructor(path: string, authorization: Authorization) {
    this.path = path;
    this.authorization = authorization;
  }

  /**
   * 上游 WebDav.kt:96-116：url.toString() 把 davs:// / dav:// 归一成 https:// / http://，
   * 再做 URL 编码（编码由 help/http/HttpUrl.toHttpUrl 承担）。解析失败时上游给 null。
   */
  httpUrl(): string | null {
    const raw: string = this.path.replace('davs://', 'https://').replace('dav://', 'http://');
    if (raw.length === 0) {
      return null;
    }
    return raw;
  }

  /**
   * 上游 WebDav.kt:157-163 getWebDavFile()：Depth:0 的 PROPFIND，取第一条。
   */
  async getWebDavFile(): Promise<WebDavFile | null> {
    const body: string | null = await this.propFindResponse([], 0);
    if (body === null) {
      return null;
    }
    const files: WebDavFile[] = this.parseBody(body);
    return files.length === 0 ? null : files[0];
  }

  /**
   * 上游 WebDav.kt:168-176 listFiles()：PROPFIND Depth:1 后过滤掉当前路径自身。
   * 注意上游比的是 `it.path != path`（WebDavFile 继承 WebDav，故 path 是文件自己的 URL）。
   */
  async listFiles(): Promise<WebDavFile[]> {
    const body: string | null = await this.propFindResponse([], 1);
    if (body === null) {
      return [];
    }
    const all: WebDavFile[] = this.parseBody(body);
    const out: WebDavFile[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].path !== this.path) {
        out.push(all[i]);
      }
    }
    return out;
  }

  /**
   * 上游 WebDav.kt:181-198 propFindResponse(propsList, depth)：拼 DIR 模板 -> PROPFIND -> checkResult。
   * 上游 DIR.replace("%s", "") 的空属性分支在这里用「两段常量拼接」表达，产物字节一致。
   */
  private async propFindResponse(propsList: string[], depth: number): Promise<string | null> {
    let props: string = '';
    for (let i = 0; i < propsList.length; i++) {
      props += '<a:' + propsList[i] + '/>\n';
    }
    const requestBody: string = props.length === 0
      ? DIR_TEMPLATE_HEAD + DIR_TEMPLATE_TAIL
      : DIR_TEMPLATE_HEAD + props + '\n' + DIR_TEMPLATE_TAIL;
    const url: string | null = this.httpUrl();
    if (url === null) {
      return null;
    }
    const target: string = url;
    const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
      (b: RequestBuilder): void => {
        b.url(target);
        b.addHeader('Depth', depth.toString());
        // 带上 RequestBody 只请求列出的属性；为 null 时服务端返回全部属性
        // （上游注释：尽量手动指定属性，返回全部时 Prop 里没有的属性名会让上游崩溃）
        b.method('PROPFIND', RequestBody.create(MediaType.toMediaType('text/plain'), requestBody));
      });
    this.checkResult(response);
    return text(response.body, 'utf-8');
  }

  /**
   * 上游 WebDav.kt:203-245 parseBody(s)：207 XML -> WebDavFile 列表。
   * 解析本身在 WebDavXml.parseMultistatusEntries（纯函数），这里只做上游那层 URL 拼接：
   *  - baseUrl = NetworkUtils.getBaseUrl(httpUrl)；
   *  - fullURL = NetworkUtils.getAbsoluteURL(baseUrl, hrefDecode)，目录补尾斜杠；
   *  - urlName = hrefDecode.ifEmpty { url.file.replace("/", "") }。
   */
  parseBody(xml: string): WebDavFile[] {
    const list: WebDavFile[] = [];
    const urlStr: string | null = this.httpUrl();
    if (urlStr === null) {
      return list;
    }
    const baseUrl: string | null = getBaseUrl(urlStr);
    const entries: WebDavXmlEntry[] = parseMultistatusEntries(xml);
    for (let i = 0; i < entries.length; i++) {
      const entry: WebDavXmlEntry = entries[i];
      // 上游用 MalformedURLException 兜住单个条目，坏条目跳过、不影响其它条目
      try {
        const urlName: string = entry.hrefDecoded.length > 0
          ? entry.hrefDecoded : urlFilePart(urlStr);
        let fullURL: string = getAbsoluteURL(baseUrl, entry.hrefDecoded);
        if (isDirResource(entry.contentType, entry.resourceType) && !fullURL.endsWith('/')) {
          fullURL += '/';
        }
        list.push(new WebDavFile(fullURL, this.authorization, entry.displayName, urlName,
          entry.size, entry.contentType, entry.resourceType, entry.lastModify));
      } catch (err) {
        Logger.info('webdav parse body skip entry: ' + messageOf(err));
      }
    }
    return list;
  }

  /**
   * 上游 WebDav.kt:250-260 exists()：PROPFIND Depth:0 的 isSuccessful（异常 -> false）。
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
          b.method('PROPFIND', RequestBody.create(MediaType.toMediaType('application/xml'), EXISTS_BODY));
        });
      return response.isSuccessful();
    } catch (err) {
      return false;
    }
  }

  /**
   * 上游 WebDav.kt:297-311 check()：Depth:0 的 PROPFIND，code != 401 视为可用；
   * 请求本身抛异常时 getOrDefault(true)（不把网络错误当成账号错误）。
   */
  async check(): Promise<boolean> {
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
          b.method('PROPFIND', RequestBody.create(MediaType.toMediaType('application/xml'), EXISTS_BODY));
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

  /**
   * 上游 WebDav.kt:325-337 downloadTo(savedPath, replaceExisting)：
   * 本地已存在且不覆盖时**直接返回、不发起请求**；否则下载后整体落盘。
   */
  async downloadTo(savedPath: string, replaceExisting: boolean): Promise<void> {
    if (!replaceExisting && FileUtils.exist(savedPath)) {
      return;
    }
    const bytes: Uint8Array = await this.download();
    if (!FileUtils.writeBytes(savedPath, bytes)) {
      throw new WebDavException('WebDav下载落盘失败: ' + savedPath);
    }
  }

  /** 上游 WebDav.kt:374-380 upload(localPath, contentType) + upload(file, contentType) */
  async uploadFile(localPath: string, contentType: string = DEFAULT_CONTENT_TYPE): Promise<void> {
    if (!FileUtils.exist(localPath)) {
      throw new WebDavException('文件不存在');
    }
    const bytes: Uint8Array | null = FileUtils.readBytes(localPath);
    if (bytes === null) {
      throw new WebDavException('WebDav上传失败 文件不可读: ' + localPath);
    }
    await this.upload(bytes, contentType);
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

  /** 上游 WebDav.kt:477-492 delete()：DELETE + checkResult，失败 -> false（不抛） */
  async delete(): Promise<boolean> {
    const url: string | null = this.httpUrl();
    if (url === null) {
      return false;
    }
    const target: string = url;
    try {
      const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
        (b: RequestBuilder): void => {
          b.url(target);
          b.method('DELETE', null);
        });
      this.checkResult(response);
      return true;
    } catch (err) {
      Logger.warn('WebDav删除失败 ' + messageOf(err));
      return false;
    }
  }

  /**
   * 上游 WebDav.kt:335-352 makeAsDir()：不存在则 MKCOL。
   * 上游整个方法包在 runCatching 里、失败只记 AppLog 并返回 isSuccess（不抛），
   * 所以这里是「返回 false 表明没建成」，不是「目录已就绪」——调用方必须看返回值。
   */
  async makeAsDir(): Promise<boolean> {
    const url: string | null = this.httpUrl();
    if (url === null) {
      return false;
    }
    const target: string = url;
    try {
      if (!await this.exists()) {
        const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
          (b: RequestBuilder): void => {
            b.url(target);
            b.method('MKCOL', null);
          });
        this.checkResult(response);
      }
      return true;
    } catch (err) {
      Logger.warn('WebDav创建目录失败 ' + messageOf(err));
      return false;
    }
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

/** 上游 `url.file.replace("/", "")`：java.net.URL.file 是路径部分，去掉所有 '/' */
function urlFilePart(raw: string): string {
  const match: RegExpExecArray | null =
    /^[a-zA-Z][a-zA-Z0-9+.\-]*:\/\/[^/?#]*([^?#]*)/.exec(raw);
  const pathPart: string = match === null ? raw : match[1];
  return pathPart.split('/').join('');
}

function messageOf(err: Object): string {
  if (err instanceof Error) {
    return err.message;
  }
  return '未知错误';
}
