// 转写自 modules/book/src/main/java/me/ag2s/epublib/epub/PackageDocumentBase.java
// 闭包 1 文件 / 95 行 / stubs 0。golden 覆盖 7 个 public 常量；
// protected 接口表逐字转写但无 golden（harness 不可达），见 README 证据缺口。

/**
 * PackageDocumentReader 与 PackageDocumentWriter 共享的常量基类。
 * 上游是 class + protected 嵌套接口；TS 侧按 ArkTS 语义转成常量对象聚合
 * （protected 接口在 TS 无对应物，转 const 对象，成员名与值逐字对齐）。
 */
export class PackageDocumentBase {
  public static readonly BOOK_ID_ID: string = "duokan-book-id";
  public static readonly NAMESPACE_OPF: string = "http://www.idpf.org/2007/opf";
  public static readonly NAMESPACE_DUBLIN_CORE: string = "http://purl.org/dc/elements/1.1/";
  public static readonly PREFIX_DUBLIN_CORE: string = "dc";
  // EPUB3 中 package 无 opf 头，一些阅读器不支持，PREFIX_OPF 置空（上游注释语义）。
  public static readonly PREFIX_OPF: string = "";
  public static readonly version: string = "version";
  public static readonly dateFormat: string = "yyyy-MM-dd";

  // —— protected 接口表（无 golden，逐字转写）——
  public static readonly DC_TAGS = {
    title: "title", creator: "creator", subject: "subject", description: "description",
    publisher: "publisher", contributor: "contributor", date: "date", type: "type",
    format: "format", identifier: "identifier", source: "source", language: "language",
    relation: "relation", coverage: "coverage", rights: "rights",
  };
  public static readonly DC_ATTRIBUTES = { scheme: "scheme", id: "id" };
  public static readonly OPF_TAGS = {
    metadata: "metadata", meta: "meta", manifest: "manifest", packageTag: "package",
    itemref: "itemref", spine: "spine", reference: "reference", guide: "guide", item: "item",
  };
  public static readonly OPF_ATTRIBUTES = {
    uniqueIdentifier: "unique-identifier", idref: "idref", name: "name", content: "content",
    type: "type", href: "href", linear: "linear", event: "event", role: "role",
    file_as: "file-as", id: "id", media_type: "media-type", title: "title", toc: "toc",
    version: "version", scheme: "scheme", property: "property", properties: "properties",
  };
  public static readonly OPF_VALUES = {
    meta_cover: "cover", reference_cover: "cover", no: "no",
    generator: "generator", duokan: "duokan-body-font",
  };
}
