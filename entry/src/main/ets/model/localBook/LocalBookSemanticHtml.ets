// Kotlin 源: app/src/main/java/io/legado/app/model/localBook/LocalBookSemanticHtml.kt:24-34
// 逐行等价转写 plainText / plainTextMapped（本路径 projection 恒为 null，但签名与分支保持原样，
// 便于后续富文本通道复用同一实现）。
//
// 与 JVM 语义显式对齐的地方：
//   1. decodeEntities=true：先 literal 替换 "&lt;img"→"&lt; img"（ignoreCase，Kotlin
//      String.replace(old, new, ignoreCase)），再做一次 HTML4 实体解码；顺序不可交换。
//   2. decodeEntities=false：先删 <?xml ...?> 再删 <!DOCTYPE ...>，两次 replace 的投影语义
//      彼此独立（上游就是两条独立 replaceMapped）。
//   3. 两条分支都作用在 formatKeepImgMapped 之后的文本上，formatter 的怪行为全部继承（不修正）。

import { TextProjection } from "../../domain/model/TextProjection";
import { formatKeepImgMapped } from "../../utils/HtmlFormatter";
import { replaceMapped, replaceMappedLiteral, unescapeHtml4Mapped } from "../../utils/TextProjectionExtensions";

const XML_DECL_REGEX: RegExp = /<\?xml[^>]*>/;
const DOCTYPE_REGEX: RegExp = /<!DOCTYPE[^>]*>/;

/** The pre-rich-channel local-book transport. Decoding happens once at this boundary. */
export function plainText(html: string, decodeEntities: boolean = true): string {
  return plainTextMapped(html, decodeEntities, null);
}

export function plainTextMapped(html: string, decodeEntities: boolean, projection: TextProjection | null): string {
  const text: string = formatKeepImgMapped(html, null, projection);
  if (decodeEntities) {
    const escaped: string = replaceMappedLiteral(text, "&lt;img", "&lt; img", projection, true);
    return unescapeHtml4Mapped(escaped, projection);
  }
  const withoutXml: string = replaceMapped(text, XML_DECL_REGEX, "", projection);
  return replaceMapped(withoutXml, DOCTYPE_REGEX, "", projection);
}
