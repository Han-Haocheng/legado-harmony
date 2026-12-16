/**
 * 上游 help/http/DecompressInterceptor.kt 逐行对应。
 *
 * 上游逻辑：如果调用方没设 Accept-Encoding 且没有 Range 头，就自己加 gzip, deflate，
 * 然后按 Content-Encoding 手工解压（gzip / deflate(nowrap)），并删掉 Content-Encoding 与
 * Content-Length（解压后长度已知为 -1）。
 *
 * 为什么 ArkTS 端还要保留这一层：调用方没自己设 Accept-Encoding 时由本拦截器补上
 * gzip, deflate（见下方 intercept 开头），而书源里显式写 Accept-Encoding: gzip 的也很常见——
 * 这两种情况下响应体都可能是**压缩字节**，没有这层兜底就会把 gzip 字节当成文本解出乱码。
 *
 * 2026-12-16 实测修正（issue #497 / #453）：本端 OhosHttpEngine 走 expectDataType
 * ARRAY_BUFFER，平台**已经**把响应体解压了，却仍会回传 Content-Encoding: gzip
 * （源站 gzip 1948 B → 平台回传 1950 B → 这里再解一次，Zlib.ets 抛 `not in gzip format`，
 * 用户侧表现为「取书单失败」）。所以「平台不会解压」这个假设不成立：解压判据从
 * 「可信头」换成「可信字节」——gzip 看魔数 1f 8b，deflate 看 RFC1950 头 / 能否 raw inflate；
 * 判不出压缩特征就按平台已解压直通。
 *
 * promisesBody() 与 okhttp 内部函数同名同语义：HEAD 没有 body；1xx/204/304 没有 body；
 * 这两类之外若头里声称有 body 也照常处理。
 */
import { Interceptor, Chain } from './Interceptor';
import { Request } from './Request';
import { RequestBuilder } from './Request';
import { Response, ResponseBuilder } from './Response';
import { ResponseBody } from './ResponseBody';
import { MediaType } from './MediaType';
import { gunzip, inflateRaw, inflateZlib, isZlibStream } from './Zlib';
import { IOException } from './IOException';

export class DecompressInterceptor implements Interceptor {
  async intercept(chain: Chain): Promise<Response> {
    const request: Request = chain.request();
    const requestBuilder: RequestBuilder = request.newBuilder();

    // 上游同款：调用方没自己声明 Accept-Encoding、也不是 Range 请求时，替它声明并负责解压。
    // transparentDecompress 只表示「这个头是本层加的」，**不代表平台一定把 body 留在压缩态**：
    // ARRAY_BUFFER 路径实测平台会解压却仍残留 Content-Encoding（见文件头 2026-12-16 说明），
    // 所以解压与否一律以 body 字节判据为准（见下方 decode 段）。
    let transparentDecompress: boolean = false;
    if (request.header('Accept-Encoding') === null && request.header('Range') === null) {
      transparentDecompress = true;
      requestBuilder.header('Accept-Encoding', 'gzip, deflate');
    }

    const response: Response = await chain.proceed(requestBuilder.build());
    const body: ResponseBody = response.body;

    if (!transparentDecompress || !DecompressInterceptor.promisesBody(response)
      || body === null || body.contentLength() === 0) {
      return response;
    }

    const header: string | null = response.header('Content-Encoding');
    const encoding: string = header === null ? '' : header.toLowerCase();
    let decoded: Uint8Array;
    try {
      if (encoding === 'gzip') {
        const raw: Uint8Array = body.bytes();
        // 判据从「可信头」换成「可信字节」：ARRAY_BUFFER 路径下平台已解压却残留
        // Content-Encoding: gzip，照头解压必抛 not in gzip format（issue #497）。
        // 只有 body 真以 1f 8b 开头才走解压，其余按平台已解压直通。
        if (!DecompressInterceptor.isGzipStream(raw)) {
          return response;
        }
        decoded = gunzip(raw);
      } else if (encoding === 'deflate') {
        const raw: Uint8Array = body.bytes();
        // deflate 的两个合法形态：RFC1950 zlib 容器（78 9c…）与 RFC1951 原始 deflate。
        // 同样不信头：zlib 头成立才按容器解；否则按原始 deflate 试解，解不出来即平台已解压
        // （与 gzip 同一条平台路径的孪生风险，防同一 bug 在 deflate 复现）。
        if (isZlibStream(raw)) {
          // java.util.zip.Inflater(false) = 吃 zlib 头的容器
          decoded = inflateZlib(raw);
        } else {
          const rawInflated: Uint8Array | null = DecompressInterceptor.tryInflateRaw(raw);
          if (rawInflated === null) {
            return response;
          }
          decoded = rawInflated;
        }
      } else {
        return response;
      }
    } catch (err) {
      // 上游在读取 source 时才抛；本端一次性解压，所以在同一步抛出 IOException
      throw err instanceof IOException ? (err as IOException)
        : new IOException('decompress failed (' + encoding + '): ' + String(err));
    }

    const contentType: MediaType | null = body.contentType();
    const builder: ResponseBuilder = response.newBuilder();
    builder.removeHeader('Content-Encoding');
    builder.removeHeader('Content-Length');
    builder.body(ResponseBody.ofBytes(contentType, decoded, -1));
    return builder.build();
  }

  /** body 是否真的是 gzip 流（RFC1952 魔数 1f 8b；不看 Content-Encoding 头） */
  static isGzipStream(data: Uint8Array): boolean {
    return data.length >= 2 && data[0] === 0x1f && data[1] === 0x8b;
  }

  /**
   * 原始 deflate 试解（java.util.zip.Inflater(true) 语义，等价 Zlib.inflateRaw）。
   * 解得开才认「未解压的原始 deflate」；解不开返回 null，调用方按平台已解压直通。
   */
  static tryInflateRaw(data: Uint8Array): Uint8Array | null {
    try {
      return inflateRaw(data);
    } catch (err) {
      return null;
    }
  }

  /** okhttp internal fun Response.promisesBody(): Boolean */
  static promisesBody(response: Response): boolean {
    if (response.request.method === 'HEAD') {
      return false;
    }
    const code: number = response.code;
    if ((code < 100 || code >= 200) && code !== 204 && code !== 304) {
      return true;
    }
    const contentLength: number = DecompressInterceptor.contentLength(response);
    if (contentLength !== -1) {
      return true;
    }
    const transferEncoding: string | null = response.header('Transfer-Encoding');
    return transferEncoding !== null && transferEncoding.toLowerCase() === 'chunked';
  }

  /** okhttp Headers.contentLength() */
  static contentLength(response: Response): number {
    const values: string[] = response.headers.values('Content-Length');
    if (values.length === 0) {
      return -1;
    }
    const text: string = values[values.length - 1].trim();
    if (!/^-?\d+$/.test(text)) {
      return -1;
    }
    return Number(text);
  }
}
