// Kotlin 源: app/src/main/java/io/legado/app/help/book/MixedContentSegments.kt（抽取版）
//
// 与抽取版 Kotlin 的差异是**表示层**，不是行为：
//   Kotlin 的 sealed interface Segment 有两个子类，JS/ArkTS 侧用「rich 标志 + text」的单一结构承载，
//   调用点照样只有两路分支，split 的切分点、光标推进、拼接顺序逐行保留。
//   不使用交叉类型/联合类型，方便 ArkTS 严格模式过关。

/** <usehtml> 切分单元。rich = true 时 text 是去掉 <usehtml> 标签后的 HTML 片段。 */
export interface MixedSegment {
  rich: boolean;
  text: string;
}

/** 上游 AppPattern.useHtmlRegex = Regex("<usehtml>.*?</usehtml>", RegexOption.DOT_MATCHES_ALL) */
const USE_HTML_REGEX: RegExp = /<usehtml>.*?<\/usehtml>/gs;

/** 上游 MixedContentSegments.legacyTag（匹配任意标签，含属性里的引号） */
const LEGACY_TAG: RegExp = /<(?:(?:"[^"]*")|(?:'[^']*')|[^'">])*>/g;

/** Kotlin line.trim { it.code <= 0x20 || it == '　' } */
function paragraphTrimChar(code: number): boolean {
  return code <= 0x20 || code === 0x3000;
}

function trimParagraphLine(line: string): string {
  let start: number = 0;
  let end: number = line.length;
  while (start < end && paragraphTrimChar(line.charCodeAt(start))) start++;
  while (end > start && paragraphTrimChar(line.charCodeAt(end - 1))) end--;
  return line.substring(start, end);
}

/** 上游 MixedContentSegments.split */
export function split(content: string): MixedSegment[] {
  const segments: MixedSegment[] = [];
  let cursor: number = 0;
  // Kotlin: useHtmlRegex.findAll(content).forEach —— 左到右不重叠，与 exec + lastIndex 等价
  USE_HTML_REGEX.lastIndex = 0;
  let match: RegExpExecArray | null = USE_HTML_REGEX.exec(content);
  while (match !== null) {
    const index: number = match.index;
    if (cursor < index) {
      segments.push({ rich: false, text: content.substring(cursor, index) });
    }
    // Kotlin: match.value.removePrefix("<usehtml>").removeSuffix("</usehtml>")
    let html: string = match[0];
    if (html.startsWith("<usehtml>")) html = html.substring("<usehtml>".length);
    if (html.endsWith("</usehtml>")) html = html.substring(0, html.length - "</usehtml>".length);
    segments.push({ rich: true, text: html });
    cursor = index + match[0].length;
    match = USE_HTML_REGEX.exec(content);
  }
  if (cursor < content.length) {
    segments.push({ rich: false, text: content.substring(cursor) });
  }
  return segments;
}

/** 上游 MixedContentSegments.transform */
export function transform(
  content: string,
  plain: (text: string) => string,
  rich: (html: string) => string,
): string {
  const segments: MixedSegment[] = split(content);
  let out: string = "";
  for (const segment of segments) {
    out += segment.rich ? "<usehtml>" + rich(segment.text) + "</usehtml>" : plain(segment.text);
  }
  return out;
}

/** 上游 MixedContentSegments.transformPlainText（只改标签之外的文本） */
export function transformPlainText(text: string, transformText: (text: string) => string): string {
  let cursor: number = 0;
  let out: string = "";
  LEGACY_TAG.lastIndex = 0;
  let tag: RegExpExecArray | null = LEGACY_TAG.exec(text);
  while (tag !== null) {
    out += transformText(text.substring(cursor, tag.index));
    out += tag[0];
    cursor = tag.index + tag[0].length;
    tag = LEGACY_TAG.exec(text);
  }
  out += transformText(text.substring(cursor));
  return out;
}

/**
 * 上游 MixedContentSegments.paragraphs —— 正文切段的唯一出口，与最终渲染一致。
 * 标题行（firstUnindented 且是第一段）不加缩进，其余每段都加 indent；
 * 富文本段整段作为一个段落输出，不加缩进（与上游一致）。
 */
export function paragraphs(
  content: string,
  indent: string,
  adaptHtml: boolean,
  firstUnindented: boolean = false,
): string[] {
  const out: string[] = [];
  const plain = (text: string): void => {
    const lines: string[] = text.split("\n");
    for (const line of lines) {
      const value: string = trimParagraphLine(line);
      if (value.length > 0) out.push(firstUnindented && out.length === 0 ? value : indent + value);
    }
  };
  if (!adaptHtml) {
    plain(content);
  } else {
    const segments: MixedSegment[] = split(content);
    for (const segment of segments) {
      if (segment.rich) out.push("<usehtml>" + segment.text + "</usehtml>");
      else plain(segment.text);
    }
  }
  return out;
}
