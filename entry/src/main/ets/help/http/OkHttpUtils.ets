/**
 * 上游 help/http/OkHttpUtils.kt 逐行对应。
 *
 * ArkTS 没有扩展函数，上游的 `OkHttpClient.newCallResponse(...)` / `Request.Builder.get(...)`
 * 一律改成「第一个参数是被扩展的接收者」的普通函数：
 *   OkHttpClient.newCallResponse(retry, onCall) { ... }  -> newCallResponse(client, retry, onCall, builder)
 *   Request.Builder.get(url, queryMap)                  -> get(builder, url, queryMap)
 *   ResponseBody.text(encode)                           -> text(body, encode)
 * 参数名、默认值、分支顺序、异常行为都保持上游写法。
 */
import { Call } from './Call';
import { OkHttpClient } from './OkHttpClient';
import { Request, RequestBuilder } from './Request';
import { Response } from './Response';
import { ResponseBody } from './ResponseBody';
import { Headers, HeadersBuilder } from './Headers';
import { HttpUrl, percentDecode } from './HttpUrl';
import { MediaType } from './MediaType';
import { RequestBody, FormBody, FormBodyBuilder, MultipartBody, MultipartBodyBuilder } from './RequestBody';
import { StrResponse } from './StrResponse';
import { EncodingDetect, decodeWithCharset } from './EncodingDetect';
import { Utf8BomUtils } from '../../utils/Utf8BomUtils';
import { gunzip, inflateRaw, unzipFirstEntry } from './Zlib';
import { IOException } from './IOException';

const FORM_CONTENT_TYPE: MediaType = MediaType.toMediaType('application/x-www-form-urlencoded');
const JSON_CONTENT_TYPE: MediaType = MediaType.toMediaType('application/json; charset=UTF-8');

/**
 * 上游 suspend fun OkHttpClient.newCallResponse(retry, onCall, builder): Response
 *
 * 重试语义照抄：for (i in 0..retry) 每轮先 close 上一轮响应，再发一次；
 * 拿到 isSuccessful 的响应立刻返回，否则跑满 retry+1 次后返回最后一次（哪怕是失败响应）。
 */
export async function newCallResponse(client: OkHttpClient, retry: number = 0,
  onCall: ((call: Call) => void) | null, builder: (b: RequestBuilder) => void): Promise<Response> {
  const requestBuilder = new RequestBuilder();
  builder(requestBuilder);
  const request: Request = requestBuilder.build();
  let response: Response | null = null;
  for (let i = 0; i <= retry; i++) {
    if (response !== null) {
      response.close();
    }
    const call: Call = client.newCall(request);
    if (onCall !== null) {
      onCall(call);
    }
    response = await call.await();
    if (response.isSuccessful()) {
      return response;
    }
  }
  return response as Response;
}

/** 上游 suspend fun OkHttpClient.newCallResponseBody(retry, builder): ResponseBody */
export async function newCallResponseBody(client: OkHttpClient, retry: number,
  builder: (b: RequestBuilder) => void): Promise<ResponseBody> {
  const response: Response = await newCallResponse(client, retry, null, builder);
  return response.body;
}

/** 上游 suspend fun OkHttpClient.newCallStrResponse(retry, builder): StrResponse */
export async function newCallStrResponse(client: OkHttpClient, retry: number,
  builder: (b: RequestBuilder) => void): Promise<StrResponse> {
  const response: Response = await newCallResponse(client, retry, null, builder);
  return StrResponse.fromRaw(response, text(response.body, null));
}

/**
 * 上游 fun ResponseBody.text(encode: String? = null): String
 * 优先级：显式 encode > contentType.charset > EncodingDetect.getHtmlEncode。
 * 注意 `Utf8BomUtils.removeUTF8BOMBytes(bytes())` 在最前面（上游同样先剥 BOM 再解码）。
 */
export function text(body: ResponseBody, encode: string | null): string {
  const responseBytes: Uint8Array = Utf8BomUtils.removeUTF8BOMBytes(body.bytes());
  if (encode !== null) {
    return decodeWithCharset(responseBytes, encode);
  }
  const contentType: MediaType | null = body.contentType();
  if (contentType !== null) {
    const charset: string | null = contentType.charset();
    if (charset !== null) {
      return decodeWithCharset(responseBytes, charset);
    }
  }
  const charsetName: string = EncodingDetect.getHtmlEncode(responseBytes);
  return decodeWithCharset(responseBytes, charsetName);
}

/** 上游 fun ResponseBody.decompressed(): ResponseBody（只处理 contentType == "application/zip"） */
export function decompressed(body: ResponseBody): ResponseBody {
  const contentType: MediaType | null = body.contentType();
  const contentTypeText: string | null = contentType === null ? null : contentType.toString();
  if (contentTypeText !== 'application/zip') {
    return body;
  }
  try {
    const inflated: Uint8Array = unzipFirstEntry(body.bytes());
    return ResponseBody.ofBytes(null, inflated, -1);
  } catch (err) {
    throw new IOException('decompressed zip failed: ' + String(err));
  }
}

/** 上游 fun Request.Builder.addHeaders(headers: Map<String, String>) */
export function addHeaders(builder: RequestBuilder, headers: Map<string, string>): void {
  const keys: string[] = Array.from(headers.keys());
  for (const key of keys) {
    const value: string | undefined = headers.get(key);
    if (value === undefined) {
      continue;
    }
    builder.addHeader(key, value);
  }
}

/**
 * 上游 fun Request.Builder.get(url: String, queryMap: Map<String, String>, encoded: Boolean = false)
 * 逐个 addQueryParameter / addEncodedQueryParameter —— 编码走 HttpUrlBuilder（与 okhttp 同码表）。
 */
export function getWithQuery(builder: RequestBuilder, url: string, queryMap: Map<string, string>,
  encoded: boolean = false): void {
  const httpUrl: HttpUrl = HttpUrl.toHttpUrl(url);
  const urlBuilder = httpUrl.newBuilder();
  const keys: string[] = Array.from(queryMap.keys());
  for (const key of keys) {
    const value: string | undefined = queryMap.get(key);
    if (value === undefined) {
      continue;
    }
    if (encoded) {
      urlBuilder.addEncodedQueryParameter(key, value);
    } else {
      urlBuilder.addQueryParameter(key, value);
    }
  }
  builder.urlOf(urlBuilder.build());
}

/** 上游 fun Request.Builder.get(url: String, encodedQuery: String?) */
export function getWithEncodedQuery(builder: RequestBuilder, url: string,
  encodedQuery: string | null): void {
  const httpUrl: HttpUrl = HttpUrl.toHttpUrl(url);
  const urlBuilder = httpUrl.newBuilder();
  urlBuilder.encodedQuery(encodedQuery);
  builder.urlOf(urlBuilder.build());
}

/** 上游 fun Request.Builder.postForm(encodedForm: String) */
export function postForm(builder: RequestBuilder, encodedForm: string): void {
  builder.post(RequestBody.create(FORM_CONTENT_TYPE, encodedForm));
}

/** 上游 fun Request.Builder.postForm(form: Map<String, String>, encoded: Boolean = false) */
export function postFormMap(builder: RequestBuilder, form: Map<string, string>,
  encoded: boolean = false): void {
  const formBuilder: FormBodyBuilder = FormBody.builder();
  const keys: string[] = Array.from(form.keys());
  for (const key of keys) {
    const value: string | undefined = form.get(key);
    if (value === undefined) {
      continue;
    }
    if (encoded) {
      formBuilder.addEncoded(key, value);
    } else {
      formBuilder.add(key, value);
    }
  }
  builder.post(formBuilder.build());
}

/**
 * 上游 fun Request.Builder.postMultipart(type: String?, form: Map<String, Any>)
 * 嵌套 Map（fileName/file/contentType）分支照抄：File / ByteArray / String / 其它走 GSON 序列化。
 */
export function postMultipart(builder: RequestBuilder, type: string | null,
  form: Map<string, Object>): void {
  const multipartBuilder: MultipartBodyBuilder = MultipartBody.builder();
  if (type !== null) {
    multipartBuilder.setType(MediaType.toMediaType(type));
  }
  const keys: string[] = Array.from(form.keys());
  for (const key of keys) {
    const value: Object = form.get(key) as Object;
    if (value instanceof Map) {
      const part: Map<string, Object> = value as Map<string, Object>;
      const fileName: string = String(part.get('fileName'));
      const file: Object | undefined = part.get('file');
      const contentTypeValue: Object | undefined = part.get('contentType');
      const mediaType: MediaType | null = contentTypeValue === undefined
        ? null : MediaType.toMediaType(String(contentTypeValue));
      let body: RequestBody;
      if (file instanceof Uint8Array) {
        body = RequestBody.fromBytes(mediaType, file as Uint8Array);
      } else if (typeof file === 'string') {
        body = RequestBody.create(mediaType, file as string);
      } else {
        body = RequestBody.create(mediaType, JSON.stringify(file));
      }
      multipartBuilder.addFormDataPart(key, fileName, body);
      continue;
    }
    multipartBuilder.addFormDataValue(key, String(value));
  }
  builder.post(multipartBuilder.build());
}

/** 上游 fun Request.Builder.postJson(json: String?) */
export function postJson(builder: RequestBuilder, json: string | null): void {
  if (json !== null) {
    builder.post(RequestBody.create(JSON_CONTENT_TYPE, json));
  }
}
