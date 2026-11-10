/**
 * 富文本片段 → 可读文本（HTML 标签剥离 + 行级标签折成换行 + 实体解码）。

 * 两个消费方共用同一份实现，避免「语义长度」和「实际显示」各说各话：
 *   - view/ReaderView 的 Html 块渲染（屏幕上的段落）
 *   - help/book/SemanticChapterBridge 的书内搜索正文（语义投影）
 *
 * 上游对应 AndroidReaderHtmlSemanticTextResolver（依赖 android.text.Spanned，未移植）；
 * 这里是鸿蒙端的降级实现：只保证标记不进正文，不承载 span 装饰。
 */

const HTML_COMMENT: RegExp = /<!--[\s\S]*?-->/g;
const HTML_SCRIPT_BLOCK: RegExp = /<script\b[^>]*>[\s\S]*?<\/script\s*>/gi;
const HTML_STYLE_BLOCK: RegExp = /<style\b[^>]*>[\s\S]*?<\/style\s*>/gi;
const HTML_HEAD_BLOCK: RegExp = /<head\b[^>]*>[\s\S]*?<\/head\s*>/gi;

/** 任意标签：与 MixedContentSegments.LEGACY_TAG 同族（属性值里的 '>' 不算标签结束）。 */
const HTML_TAG: RegExp = /<(?:(?:"[^"]*")|(?:'[^']*')|[^'">])*>/g;

/** 标签名（保留小写形式做行级标签判定）。 */
const HTML_TAG_NAME: RegExp = /^<\/?([a-zA-Z][a-zA-Z0-9]*)/;

/** 行级标签：出现即视为换行。 */
const HTML_BLOCK_TAGS: Set<string> = new Set<string>([
  'p', 'div', 'br', 'hr', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'ul', 'ol',
  'blockquote', 'table', 'thead', 'tbody', 'tr', 'td', 'th', 'section', 'article',
  'aside', 'header', 'footer', 'nav', 'pre', 'figure', 'figcaption', 'dl', 'dt', 'dd', 'center',
]);

/** 行内连续空白折叠（不含换行；全角空格同样折叠）。 */
const HTML_INLINE_SPACE: RegExp = /[ \t\u00A0\u3000]{2,}/g;

/** 数字实体（十进制 / 十六进制）。 */
const HTML_NUMERIC_ENTITY: RegExp = /&#(x?)([0-9a-fA-F]+);/g;

/**
 * 常见命名实体（名字表与值表一一对应，不用 Map 字面量：ArkTS 对嵌套数组初始化的类型推断不友好）。
 * &lt; / &gt; 故意不在表里：理由见上面的注释。
 */
const HTML_ENTITY_NAMES: string[] = [
  '&nbsp;', '&ensp;', '&emsp;', '&thinsp;', '&zwnj;', '&zwj;', '&amp;', '&quot;', '&apos;', '&#39;',
  '&mdash;', '&ndash;', '&hellip;', '&middot;', '&ldquo;', '&rdquo;', '&lsquo;', '&rsquo;', '&times;', '&copy;',
];
const HTML_ENTITY_VALUES: string[] = [
  ' ', ' ', ' ', '', '', '', '&', '"', "'", "'",
  '—', '–', '…', '·', '“', '”', '‘', '’', '×', '©',
];

/** 码点 → UTF-16 串（不用 String.fromCodePoint：ArkTS 对它的支持面比 fromCharCode 窄）。 */
function codePointToString(code: number): string {
  if (code <= 0xffff) {
    return String.fromCharCode(code);
  }
  const offset: number = code - 0x10000;
  return String.fromCharCode(0xd800 + (offset >> 10), 0xdc00 + (offset & 0x3ff));
}

/** 实体解码：命名实体逐个替换，数字实体按码点还原（跳过 '<' / '>'）。 */
function decodeHtmlEntities(text: string): string {
  let out: string = text;
  for (let i: number = 0; i < HTML_ENTITY_NAMES.length; i++) {
    out = out.split(HTML_ENTITY_NAMES[i]).join(HTML_ENTITY_VALUES[i]);
  }
  return out.replace(HTML_NUMERIC_ENTITY, (whole: string, hex: string, digits: string): string => {
    const code: number = hex === 'x' ? parseInt(digits, 16) : parseInt(digits, 10);
    if (Number.isNaN(code) || code <= 0 || code > 0x10ffff || code === 0x3c || code === 0x3e) {
      return whole;
    }
    return codePointToString(code);
  });
}

/**
 * 富文本片段 → 可读文本（行之间用换行符分隔，空行已丢弃）。
 *
 * 唯一调用方是 ReaderView.htmlSemanticText：解析层（Html 块的 semanticLength）与渲染层
 * （屏幕上的段落）共用同一份输出，避免「语义长度」和「实际显示」各说各话。
 */
export function htmlToReaderText(html: string): string {
  let source: string = html;
  source = source.replace(HTML_COMMENT, '');
  source = source.replace(HTML_SCRIPT_BLOCK, '');
  source = source.replace(HTML_STYLE_BLOCK, '');
  source = source.replace(HTML_HEAD_BLOCK, '');
  let flat: string = '';
  let cursor: number = 0;
  HTML_TAG.lastIndex = 0;
  let tag: RegExpExecArray | null = HTML_TAG.exec(source);
  while (tag !== null) {
    if (tag.index > cursor) {
      flat += decodeHtmlEntities(source.substring(cursor, tag.index));
    }
    const raw: string = tag[0];
    if (/^<img\b/i.test(raw)) {
      // 图片标签原样保留：后面由 ReaderImageTags.parse 变成图片块（与正文里的 <img> 同一条通道）
      flat += raw;
    } else {
      const name: RegExpExecArray | null = HTML_TAG_NAME.exec(raw);
      if (name !== null && HTML_BLOCK_TAGS.has(name[1].toLowerCase())) {
        flat += '\n';
      }
    }
    cursor = tag.index + raw.length;
    tag = HTML_TAG.exec(source);
  }
  if (cursor < source.length) {
    flat += decodeHtmlEntities(source.substring(cursor));
  }
  const lines: string[] = flat.split('\n');
  const kept: string[] = [];
  for (const line of lines) {
    const value: string = line.replace(HTML_INLINE_SPACE, ' ').trim();
    if (value.length > 0) {
      kept.push(value);
    }
  }
  return kept.join('\n');
}
