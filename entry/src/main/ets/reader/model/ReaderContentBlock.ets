// 阅读器正文块模型：正文从「一段字符串」升级成「文本块 / 图片块」的序列。
//
// 为什么需要（不是移植遗漏）：上游正文链 LocalBookSemanticHtml.plainText 按 formatKeepImg 口径
// **刻意保留**字面 `<img src="...">`，图片由渲染侧解析（Android 走 LocalBook.getImage 拿 Drawable）。
// 鸿蒙阅读器没有 Android 那条 Drawable 通道，只能按 zip 路径取字节，所以正文里的标签需要一张
// 「标签 src → EPUB 包内路径」的接线（BookContentAdapter 在管线末尾做），图片块就是渲染侧那条通道：
// 图片成为独立块，由 ReaderView 用 Image() 渲染。
//
// 约定：
//   1. 上游口径下正文文本只保留标签本身：解析不到包内路径时**原样保留标签**，不换占位、不剥标签。
//      图片块的 imagePath 是 **EPUB 包内路径**（相对 zip 根），由 BookContentAdapter 用解析器写回
//      `<img src>`；本文件只做标签扫描，不做路径解析。
//   2. 渲染侧取不到的图片（文件不存在 / 解码失败）**不产生图片块**，由 ReaderView 降级成文本块
//      「[图片]」——这是平台能力边界，不属于正文文本。
//   3. 本文件不 import 任何 @kit.*，保持平台无关（可整份复制成 .ts 在 Node 里跑离线验证）。

/** 图片取不到时的占位文本（单独成块，避免和前后文粘成一行）。 */
export const IMAGE_PLACEHOLDER: string = '[图片]';

/** 正文块类型 */
export type ReaderContentBlockKind = 'Text' | 'Image';

/** `<img src>` → EPUB 包内路径；取不到返回 null。 */
export type ReaderImagePathResolver = (src: string) => string | null;

/** 图片原始像素尺寸（px）：分页按它算显示几何，渲染按它算宽高比。 */
export class ReaderImageSize {
  readonly widthPx: number;
  readonly heightPx: number;

  constructor(widthPx: number, heightPx: number) {
    this.widthPx = widthPx;
    this.heightPx = heightPx;
  }
}

/** ReaderContentBlock 的构造参数 */
export interface ReaderContentBlockOptions {
  kind: ReaderContentBlockKind;
  text?: string;
  imagePath?: string;
  imageSrc?: string;
  /** 章节语义坐标（高亮规则按此坐标 resolve，#792）。 */
  chapterPosition?: number;
}

/**
 * 一个正文块。文本块只有 text；图片块只有 imagePath / imageSrc，两者不会同时有值。
 * 用单一类 + kind 而不是判别联合：与 reader/ 其余 block 模型（ReaderMeasuredBlock）保持一致。
 */
export class ReaderContentBlock {
  readonly kind: ReaderContentBlockKind;
  /** 文本块正文；图片块为空串 */
  readonly text: string;
  /** 图片块的 EPUB 包内路径；文本块为空串 */
  readonly imagePath: string;
  /** 图片块的原始 src（日志/诊断用）；文本块为空串 */
  readonly imageSrc: string;
  /** 章节语义坐标（高亮规则按此坐标 resolve；缺省 0 = 旧调用点/测试口径）。 */
  readonly chapterPosition: number;

  constructor(options: ReaderContentBlockOptions) {
    this.kind = options.kind;
    this.text = options.text !== undefined ? options.text : '';
    this.imagePath = options.imagePath !== undefined ? options.imagePath : '';
    this.imageSrc = options.imageSrc !== undefined ? options.imageSrc : '';
    this.chapterPosition = options.chapterPosition ?? 0;
  }

  static text(value: string, chapterPosition: number = 0): ReaderContentBlock {
    return new ReaderContentBlock({ kind: 'Text', text: value, chapterPosition: chapterPosition });
  }

  static image(imagePath: string, imageSrc: string, chapterPosition: number = 0): ReaderContentBlock {
    return new ReaderContentBlock({
      kind: 'Image', imagePath: imagePath, imageSrc: imageSrc, chapterPosition: chapterPosition,
    });
  }
}

/**
 * 字面 `<img ...>` 标签的匹配范围与 src。
 *
 * 正则构造与旧 BookContentAdapter 的 IMG_TAG_REGEX 一致（= MixedContentSegments.LEGACY_TAG 同族）：
 * 属性值里的 `>` 不能当标签结束（`alt="a > b"` 在真实 EPUB 里很常见），所以先吞引号段。
 *   - `\b` 让 `<image>` / `<imgx>` 不被误伤；
 *   - `<` 与 `img` 之间**不**允许空白：上游 LocalBookSemanticHtml.plainText 会把源码里的
 *     `&lt;img` 改写成 `&lt; img`，解码后是作者本来就要显示的正文 `< img>`（语料
 *     synth/s14_entities.xhtml 就有），当成标签会改正文。
 */
const IMG_TAG_REGEX: RegExp = /<\/?img\b(?:(?:"[^"]*")|(?:'[^']*')|[^'">])*>/gi;

/** src 属性：`src=` 前必须是空白，避免命中 `data-src`（formatter 只产出 `src`，这里兜住脏输入）。 */
const SRC_DOUBLE_REGEX: RegExp = /(?:^|[ \t\n\r])src\s*=\s*"([^"]*)"/i;
const SRC_SINGLE_REGEX: RegExp = /(?:^|[ \t\n\r])src\s*=\s*'([^']*)'/i;
const SRC_BARE_REGEX: RegExp = /(?:^|[ \t\n\r])src\s*=\s*([^\s>]+)/i;

/** 一个 `<img>` 标签：src + 在宿主字符串里的半开区间 [start, end)。 */
export class ReaderImageTag {
  readonly src: string;
  readonly start: number;
  readonly end: number;

  constructor(src: string, start: number, end: number) {
    this.src = src;
    this.start = start;
    this.end = end;
  }
}

/**
 * 字面 `<img>` 标签的扫描 / 改写 / 拆分。
 *
 * BookContentAdapter（管线末尾决定「保留成图片块」还是「剥成占位」）与 ReaderView（把段落拆成
 * 正文块）共用这一份实现，避免两处正则漂移。
 */
export class ReaderImageTags {
  /** 找出全部 `<img>` 标签；没有则返回空数组。 */
  static findAll(text: string): ReaderImageTag[] {
    const tags: ReaderImageTag[] = [];
    // 全局正则的 lastIndex 在 exec 返回 null 时会自动归零；开头再显式重置一次，避免上一次中断留下脏状态
    IMG_TAG_REGEX.lastIndex = 0;
    let match: RegExpExecArray | null = IMG_TAG_REGEX.exec(text);
    while (match !== null) {
      tags.push(new ReaderImageTag(
        ReaderImageTags.srcOf(match[0]),
        match.index,
        match.index + match[0].length));
      match = IMG_TAG_REGEX.exec(text);
    }
    return tags;
  }

  /** 取标签里的 src 属性值；没有 src 返回空串。 */
  static srcOf(tag: string): string {
    const doubleQuoted: RegExpExecArray | null = SRC_DOUBLE_REGEX.exec(tag);
    if (doubleQuoted !== null) {
      return doubleQuoted[1].trim();
    }
    const singleQuoted: RegExpExecArray | null = SRC_SINGLE_REGEX.exec(tag);
    if (singleQuoted !== null) {
      return singleQuoted[1].trim();
    }
    const bare: RegExpExecArray | null = SRC_BARE_REGEX.exec(tag);
    if (bare !== null) {
      return bare[1].trim();
    }
    return '';
  }

  /**
   * 按解析器把 `<img src>` 归一成 EPUB 包内路径（渲染侧按 zip 路径取字节），**这是唯一的判定点**。
   *
   * 口径与上游 HtmlFormatter.formatKeepImg 一致：正文里**始终保留**字面标签，解析是渲染侧的事。
   * 所以这里只有一种行为：
   *   - resolver 解析成功：只改写 src → `<img src="包内路径">`（标签形态与上游 formatKeepImg 输出相同）；
   *   - 解析失败 / resolver 为 null：**原样返回**（不换占位、不剥标签），正文文本与上游逐字一致。
   * 取不到图片的降级发生在 ReaderView 的图片通道（平台能力边界），不在正文文本里。
   */
  static rewrite(text: string, resolver: ReaderImagePathResolver | null): string {
    if (resolver === null) {
      return text;
    }
    const tags: ReaderImageTag[] = ReaderImageTags.findAll(text);
    if (tags.length === 0) {
      return text;
    }
    let out: string = '';
    let cursor: number = 0;
    let changed: boolean = false;
    for (const tag of tags) {
      out += text.substring(cursor, tag.start);
      const path: string | null = resolver(tag.src);
      if (path !== null && path.length > 0) {
        out += '<img src="' + path + '">';
        changed = true;
      } else {
        out += text.substring(tag.start, tag.end);
      }
      cursor = tag.end;
    }
    if (cursor < text.length) {
      out += text.substring(cursor);
    }
    return changed ? out : text;
  }

  /**
   * 把一段正文拆成正文块：文本段保留原样（含段首缩进字符），图片标签成为独立图片块。
   *
   * 行内图（正文中间夹一张图）也会被拆成独立块，阅读器按块级图片渲染：鸿蒙端没有行内图通道，
   * 这是已知取舍，见 ReaderView 的注释。
   */
  static parse(paragraph: string): ReaderContentBlock[] {
    const blocks: ReaderContentBlock[] = [];
    const tags: ReaderImageTag[] = ReaderImageTags.findAll(paragraph);
    if (tags.length === 0) {
      ReaderImageTags.pushText(blocks, paragraph);
      return blocks;
    }
    let cursor: number = 0;
    for (const tag of tags) {
      if (tag.start > cursor) {
        ReaderImageTags.pushText(blocks, paragraph.substring(cursor, tag.start));
      }
      if (tag.src.length > 0) {
        // 管线已经把 src 归一化成包内路径（见 rewrite），这里直接当路径用
        blocks.push(ReaderContentBlock.image(tag.src, tag.src));
      } else {
        blocks.push(ReaderContentBlock.text(IMAGE_PLACEHOLDER));
      }
      cursor = tag.end;
    }
    if (cursor < paragraph.length) {
      ReaderImageTags.pushText(blocks, paragraph.substring(cursor));
    }
    return blocks;
  }

  /**
   * 同 parse()，但按章节语义坐标给每个块落 chapterPosition（#792 高亮规则用）：
   * 文本块按字符数推进；图片标签在语义内容里占 1 个字符（ReaderSemanticContract.IMAGE_CHAR），
   * 与上游 ReaderChapterSourceParser 的 position 推进一致；被丢弃的纯空白文本仍占语义坐标。
   */
  static parseWithPositions(paragraph: string, basePosition: number = 0): ReaderContentBlock[] {
    const blocks: ReaderContentBlock[] = [];
    const tags: ReaderImageTag[] = ReaderImageTags.findAll(paragraph);
    if (tags.length === 0) {
      if (paragraph.trim().length > 0) {
        blocks.push(ReaderContentBlock.text(paragraph, basePosition));
      }
      return blocks;
    }
    let cursor: number = 0;
    let position: number = basePosition;
    for (const tag of tags) {
      if (tag.start > cursor) {
        const value: string = paragraph.substring(cursor, tag.start);
        if (value.trim().length > 0) {
          blocks.push(ReaderContentBlock.text(value, position));
        }
        position += value.length;
      }
      if (tag.src.length > 0) {
        blocks.push(ReaderContentBlock.image(tag.src, tag.src, position));
      } else {
        blocks.push(ReaderContentBlock.text(IMAGE_PLACEHOLDER, position));
      }
      position += 1;
      cursor = tag.end;
    }
    if (cursor < paragraph.length) {
      const value: string = paragraph.substring(cursor);
      if (value.trim().length > 0) {
        blocks.push(ReaderContentBlock.text(value, position));
      }
    }
    return blocks;
  }

  /** 纯空白片段（只剩缩进/换行）不单独成块；真实文本保留原样，段首缩进字符不能 trim 掉。 */
  private static pushText(blocks: ReaderContentBlock[], value: string): void {
    if (value.trim().length === 0) {
      return;
    }
    blocks.push(ReaderContentBlock.text(value));
  }
}

/** 正文块序列的组装 / 投影。 */
export class ReaderContentBlocks {
  /** ContentProcessor 的段落数组 → 正文块序列。 */
  static fromParagraphs(paragraphs: string[]): ReaderContentBlock[] {
    const blocks: ReaderContentBlock[] = [];
    for (const paragraph of paragraphs) {
      const parsed: ReaderContentBlock[] = ReaderImageTags.parse(paragraph);
      for (const block of parsed) {
        blocks.push(block);
      }
    }
    return blocks;
  }

  /**
   * 纯文本投影：书签摘录 / 划线摘录 / 分页失败时的滚动兜底用。
   * 图片块投影成「[图片]」——兜底通道没有图片渲染，不能把标签再漏给用户。
   */
  static textProjection(blocks: ReaderContentBlock[]): string {
    const parts: string[] = [];
    for (const block of blocks) {
      parts.push(block.kind === 'Image' ? IMAGE_PLACEHOLDER : block.text);
    }
    return parts.join('\n');
  }
}
