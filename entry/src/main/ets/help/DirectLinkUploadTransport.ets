/**
 * DirectLinkUpload 的网络上传传输（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H6」）。
 *
 * 上游 DirectLinkUpload.upLoad 调 `AnalyzeUrl(url).upload(fileName, file, contentType)`；
 * 产品 model/analyzeRule/AnalyzeUrl.ets 的实例面尚未落 upload（见该文件「仍未落」清单），
 * 因此把「上传传输」单列成本文件 + 可注入端口，默认实现走产品 help/http 同一条栈：
 *  - URL 选项段（',{...}'）切分与 body 取用复用 AnalyzeUrl.splitSpec（与上游同一规则）；
 *  - 选项 type 字段从原始选项 JSON 读取（UrlJsonOptions 无 type 字段）；
 *  - 请求 = multipart POST：body 里值为 "fileRequest" 的条目替换为 {fileName,file,contentType}，
 *    复用 OkHttpUtils.postMultipart / newCallResponse + HttpHelper.okHttpClient()；
 *  - 上游 java.io.File → UploadLocalFile（本地路径；压缩临时 zip 也用它），发送前读成字节。
 *
 * 替身可证范围：upLoad 编排/校验/压缩分支/下载地址规则（cases/help-h6-direct-upload，传输经 stub 注入）。
 * 替身失效范围：本文件传输本体未进 golden（无上游对拍，等价性未证明）；body 非合法 JSON 时上游返回
 *   带异常栈文本的 errStrResponse，本端返回固定文案「请求体不是合法的JSON格式」（随后 upLoad 抛
 *   上传失败,... 的前缀一致、正文不同）；retry/headers/Charset/JS 选项未参与上传。
 */
import { AnalyzeUrl } from '../../model/analyzeRule/AnalyzeUrl';
import type { UrlSpec } from '../../model/analyzeRule/AnalyzeUrl';
import { fileIo as fs } from '@kit.CoreFileKit';
import { HttpHelper } from '../http/HttpHelper';
import { newCallResponse, postMultipart, text } from '../http/OkHttpUtils';
import type { RequestBuilder } from '../http/Request';
import type { Response } from '../http/Response';
import { StrResponse } from '../http/StrResponse';

/** 上游 java.io.File 的替身：以本地路径表示文件对象（压缩后的临时 zip 也用它）。 */
export class UploadLocalFile {
  readonly path: string;

  constructor(path: string) {
    this.path = path;
  }

  /** 上游 File.name（最后一个路径段） */
  get name(): string {
    const index: number = this.path.lastIndexOf('/');
    return index >= 0 ? this.path.substring(index + 1) : this.path;
  }

  /** 上游 File.delete()（返回值上游不管；失败忽略） */
  delete(): void {
    try {
      fs.unlinkSync(this.path);
    } catch (e) {
      // 上游 File.delete() 失败也只返回 false
    }
  }
}

/** 上传传输端口（上游 AnalyzeUrl.upload 的等价入口；可经 DirectLinkUpload.configureTransport 注入） */
export interface DirectLinkUploadTransport {
  upload(url: string, fileName: string, file: Object, contentType: string): Promise<StrResponse>;
}

function readLocalFile(path: string): Uint8Array {
  const stat = fs.statSync(path);
  const size: number = stat.size;
  if (size <= 0) {
    return new Uint8Array(0);
  }
  const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
  try {
    const buffer: ArrayBuffer = new ArrayBuffer(size);
    const readLen: number = fs.readSync(file.fd, buffer);
    return new Uint8Array(buffer, 0, readLen);
  } finally {
    fs.closeSync(file);
  }
}

/** 选项段里的 type 字段（UrlJsonOptions 未建模；非法 JSON/缺省 → null） */
function optionTypeOf(url: string): string | null {
  const trimmed: string = url.trim();
  const index: number = trimmed.indexOf(',{');
  if (index < 0) {
    return null;
  }
  try {
    const parsed: Object = JSON.parse(trimmed.substring(index + 1)) as Object;
    if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
      const value: Object | undefined = (parsed as Record<string, Object>)['type'];
      if (value !== undefined && value !== null) {
        return String(value);
      }
    }
  } catch (e) {
    return null;
  }
  return null;
}

/** 默认传输：复用产品 help/http 同一条栈（OkHttpClient + multipart POST）。 */
export class HttpDirectLinkUploadTransport implements DirectLinkUploadTransport {
  async upload(url: string, fileName: string, file: Object, contentType: string): Promise<StrResponse> {
    const spec: UrlSpec = AnalyzeUrl.splitSpec(url);
    const urlNoQuery: string = spec.url;
    const bodyText: string | null = spec.options === null ? null : spec.options.body;
    let bodyMap: Map<string, Object> | null = null;
    if (bodyText !== null) {
      try {
        const parsed: Object = JSON.parse(bodyText) as Object;
        if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
          const record: Record<string, Object> = parsed as Record<string, Object>;
          const ordered: Map<string, Object> = new Map<string, Object>();
          const keys: string[] = Object.keys(record);
          for (const key of keys) {
            ordered.set(key, record[key]);
          }
          bodyMap = ordered;
        }
      } catch (e) {
        bodyMap = null;
      }
    }
    if (bodyMap === null) {
      // 上游返回 errStrResponse（body 是 NoStackTraceException 的栈文本）；本端固定文案
      return StrResponse.fromUrl(urlNoQuery, '请求体不是合法的JSON格式');
    }
    const type: string | null = optionTypeOf(url);
    const keys: string[] = Array.from(bodyMap.keys());
    for (const key of keys) {
      const value: Object | undefined = bodyMap.get(key);
      if (String(value) === 'fileRequest') {
        const part: Map<string, Object> = new Map<string, Object>();
        part.set('fileName', fileName);
        if (file instanceof UploadLocalFile) {
          part.set('file', readLocalFile((file as UploadLocalFile).path));
        } else {
          part.set('file', file);
        }
        part.set('contentType', contentType);
        bodyMap.set(key, part);
      }
    }
    const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
      (builder: RequestBuilder): void => {
        builder.url(urlNoQuery);
        postMultipart(builder, type, bodyMap as Map<string, Object>);
      });
    try {
      return StrResponse.fromRaw(response, text(response.body, null));
    } finally {
      response.close();
    }
  }
}
