// 转写自 modules/book/src/main/java/me/ag2s/epublib/util/ResourceUtil.java 的读面（createResource / getAsDocument）。
// IO/编码链与 ZipInputStream 由平台桥（XmlDocumentParser / ZipInputStreamLike）承载，见 README 转写面。
import type { DomDocument } from "./epubDomUtil.ts";
import { Resource } from "./epubDomain.ts";
import { parseXmlDocument } from "./epubXmlBridge.ts";
import type { ZipInputStreamLike } from "./epubReaderTypes.ts";

function utf8Decode(bytes: number[]): string {
  let out: string = "";
  let i: number = 0;
  while (i < bytes.length) {
    const b0: number = bytes[i];
    if (b0 < 0x80) {
      out += String.fromCharCode(b0);
      i += 1;
      continue;
    }
    let cp: number = 0xfffd;
    let len: number = 1;
    if (b0 >= 0xc0 && b0 < 0xe0 && i + 1 < bytes.length) {
      len = 2;
      cp = ((b0 & 0x1f) << 6) | (bytes[i + 1] & 0x3f);
    } else if (b0 >= 0xe0 && b0 < 0xf0 && i + 2 < bytes.length) {
      len = 3;
      cp = ((b0 & 0x0f) << 12) | ((bytes[i + 1] & 0x3f) << 6) | (bytes[i + 2] & 0x3f);
    } else if (b0 >= 0xf0 && b0 < 0xf8 && i + 3 < bytes.length) {
      len = 4;
      cp = ((b0 & 0x07) << 18) | ((bytes[i + 1] & 0x3f) << 12) | ((bytes[i + 2] & 0x3f) << 6) | (bytes[i + 3] & 0x3f);
    }
    out += String.fromCodePoint(cp);
    i += len;
  }
  return out;
}

export function bytesToText(bytes: number[]): string {
  return utf8Decode(bytes);
}

export class ResourceUtil {
  static createResource(href: string, bytes: number[]): Resource {
    return Resource.ofDataHref(bytesToText(bytes), href);
  }

  static createResourceFromStream(name: string, stream: ZipInputStreamLike): Resource {
    return ResourceUtil.createResource(name, stream.readEntryBytes());
  }

  static getAsDocument(resource: Resource | null): DomDocument | null {
    if (resource === null) {
      return null;
    }
    const data: string | null = resource.getData();
    if (data === null) {
      return null;
    }
    return parseXmlDocument(data);
  }
}
