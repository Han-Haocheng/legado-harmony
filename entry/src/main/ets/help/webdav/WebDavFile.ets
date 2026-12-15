/**
 * 上游 lib/webdav/WebDavFile.kt（29 行）的 1:1 落地。
 *
 * 逐项对应：
 *  - 构造参数顺序与语义照上游 (urlStr, authorization, displayName, urlName, size,
 *    contentType, resourceType, lastModify)；
 *  - \`val isDir by lazy { isDir(contentType, resourceType) }\` -> 实例取值器 isDir；
 *  - companion \`fun isDir(contentType, resourceType)\` 的唯一实现落在 help/webdav/WebDavXml.ets
 *    的 isDirResource()（同一份实现，零 import，可由 cases/webdav-multistatus 在 Node 侧复算），
 *    本类与 WebDav.parseMultistatus 都委托它——不写第二份判据（AGENTS.md §5.1 替换即删除）。
 *
 * 与上游的唯一形态差异（平台边界，不改变行为）：上游 \`class WebDavFile(...) : WebDav(...)\`
 * 用继承拿到 url/authorization 与 download/upload/delete；本端改成**组合**持有一个 WebDav，
 * 原因见 help/webdav/WebDav.ets 文件头「循环 import」段（ArkTS 下 extends + 双向 import 会在
 * 模块求值期命中 TDZ）。对外字段名保持 path / authorization，调用方读到的语义与上游一致。
 */
import { Authorization } from './Authorization';
import { WebDav } from './WebDav';
import { isDirResource } from './WebDavXml';

export class WebDavFile {
  /** 等价上游继承来的 WebDav 本体（本端组合持有；构造时求值，故不构成模块求值期循环） */
  private readonly dav: WebDav;
  /** 上游 val displayName */
  readonly displayName: string;
  /** 上游 val urlName */
  readonly urlName: string;
  /** 上游 val size: Long（毫秒语义无关，这里是字节数） */
  readonly size: number;
  /** 上游 val contentType */
  readonly contentType: string;
  /** 上游 val resourceType（<resourcetype> 内部 XML，见 WebDavXml.ets 文件头偏差 1） */
  readonly resourceType: string;
  /** 上游 val lastModify: Long（epoch 毫秒） */
  readonly lastModify: number;

  constructor(urlStr: string, authorization: Authorization, displayName: string, urlName: string,
    size: number, contentType: string, resourceType: string, lastModify: number) {
    this.dav = new WebDav(urlStr, authorization);
    this.displayName = displayName;
    this.urlName = urlName;
    this.size = size;
    this.contentType = contentType;
    this.resourceType = resourceType;
    this.lastModify = lastModify;
  }

  /** 上游继承来的 WebDav.path */
  get path(): string {
    return this.dav.path;
  }

  /** 上游继承来的 WebDav.authorization */
  get authorization(): Authorization {
    return this.dav.authorization;
  }

  /** 上游 val isDir by lazy { isDir(contentType, resourceType) } */
  get isDir(): boolean {
    return isDirResource(this.contentType, this.resourceType);
  }

  /** 上游继承来的 WebDav.download()（WebDavFile 的既有调用方在 model/remote 侧；本端先转发） */
  download(): Promise<Uint8Array> {
    return this.dav.download();
  }

  /** 上游继承来的 WebDav.delete() */
  delete(): Promise<boolean> {
    return this.dav.delete();
  }
}
