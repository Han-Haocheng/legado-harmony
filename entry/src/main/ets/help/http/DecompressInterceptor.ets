/**
 * 上游 help/http/DecompressInterceptor.kt 逐行对应。
 *
 * 上游逻辑：如果调用方没设 Accept-Encoding 且没有 Range 头，就自己加 gzip, deflate，
 * 然后按 Content-Encoding 手工解压（gzip / deflate(nowrap)），并删掉 Content-Encoding 与
 * Content-Length（解压后长度已知为 -1）。
 *
 * 为什么 ArkTS 端还要保留这一层：@ohos.net.http 默认会自己解压，但**一旦调用方显式设置了
 * Accept-Encoding** 平台就不保证解压；书源里显式写 Accept-Encoding: gzip 的很常见，
 * 没有这层兜底就会把 gzip 字节当成文本解出乱码。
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
import { gunzip, inflateRaw } from './Zlib';
import { IOException } from './IOException';

export class DecompressInterceptor implements Interceptor {
  async intercept(chain: Chain): Promise<Response> {
    const request: Request = chain.request();
    const requestBuilder: RequestBuilder = request.newBuilder();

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
        decoded = gunzip(body.bytes());
      } else if (encoding === 'deflate') {
        // java.util.zip.Inflater(true) = 无 zlib 头的原始 deflate
        decoded = inflateRaw(body.bytes());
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
