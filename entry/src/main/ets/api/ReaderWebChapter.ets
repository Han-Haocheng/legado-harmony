/**
 * 上游 api/ReaderWebChapter.kt（47 行）1:1 落盘：#679 D1（卡 #682）。
 *
 * Web API 章节表示：由 ReaderChapterSource 组装每段 HTML（TextNode/img 的 outerHtml），
 * 标题块（isTitle 的 Text block）被过滤；endExclusive <= start 的空段在计算完 html 后丢弃
 * （与上游 map + filter 的顺序一致：空段仍会消费 block 游标）。
 *
 * 平台边界：上游 jsoup 的 TextNode(value).outerHtml() / Element("img").attr(...).outerHtml()
 * 由本端 lib/jsoup/Dom.ets 的 outerHtmlOf 承载（同一份 jsoup 1.16.2 序列化语义）。
 */
import type {
  ReaderChapterInlineSourceImage,
  ReaderChapterInlineSourceText,
  ReaderChapterSource,
  ReaderChapterSourceBlock,
  ReaderChapterSourceBlockHtml,
  ReaderChapterSourceBlockParagraph,
  ReaderChapterSourceBlockText,
} from '../feature/reader/core/source/ReaderChapterSource';
import { outerHtmlOf } from '../lib/jsoup/Dom';
import type { DomNode } from '../lib/jsoup/lib/DomBridge';

export class ReaderWebChapter {
  readonly title: string;
  readonly characterCount: number;
  readonly paragraphs: ReaderWebParagraph[];

  constructor(title: string, characterCount: number, paragraphs: ReaderWebParagraph[]) {
    this.title = title;
    this.characterCount = characterCount;
    this.paragraphs = paragraphs;
  }

  static fromSource(source: ReaderChapterSource): ReaderWebChapter {
    const contentBlocks: ReaderChapterSourceBlock[] = [];
    for (let i: number = 0; i < source.blocks.length; i++) {
      const item: ReaderChapterSourceBlock = source.blocks[i];
      if (item.kind === 'Text' && (item as ReaderChapterSourceBlockText).isTitle) {
        continue;
      }
      contentBlocks.push(item);
    }
    let blockIndex: number = 0;
    let block: ReaderChapterSourceBlock | null = contentBlocks.length > 0 ? contentBlocks[0] : null;
    const paragraphs: ReaderWebParagraph[] = [];
    for (let p: number = 0; p < source.paragraphs.length; p++) {
      const paragraph = source.paragraphs[p];
      let html: string = '';
      while (true) {
        const current: ReaderChapterSourceBlock | null = block;
        if (current === null) break;
        if (current.chapterPosition >= paragraph.endExclusive) break;
        if (current.kind === 'Html') {
          html += (current as ReaderChapterSourceBlockHtml).value;
        } else if (current.kind === 'Paragraph') {
          const items = (current as ReaderChapterSourceBlockParagraph).items;
          for (let j: number = 0; j < items.length; j++) {
            const inline = items[j];
            if (inline.kind === 'Text') {
              html += textNodeOuterHtml((inline as ReaderChapterInlineSourceText).value);
            } else if (inline.kind === 'Image') {
              html += imageOuterHtml((inline as ReaderChapterInlineSourceImage).source);
            }
          }
        }
        blockIndex++;
        block = blockIndex < contentBlocks.length ? contentBlocks[blockIndex] : null;
      }
      if (paragraph.endExclusive > paragraph.start) {
        paragraphs.push(new ReaderWebParagraph(html, paragraph.start, paragraph.endExclusive));
      }
    }
    return new ReaderWebChapter(source.title, source.characterCount, paragraphs);
  }
}

export class ReaderWebParagraph {
  readonly html: string;
  readonly start: number;
  readonly endExclusive: number;

  constructor(html: string, start: number, endExclusive: number) {
    this.html = html;
    this.start = start;
    this.endExclusive = endExclusive;
  }
}

/** 上游 TextNode(item.value).outerHtml()（独立节点，默认 prettyPrint=true） */
function textNodeOuterHtml(value: string): string {
  const node: DomNode = {
    type: 'text',
    name: '',
    data: value,
    attribs: {},
    children: [],
    parent: null,
    xmlMode: false,
  };
  return outerHtmlOf(node, null);
}

/** 上游 Element("img").attr("src", item.source).outerHtml() */
function imageOuterHtml(source: string): string {
  const attribs: Record<string, string> = {};
  attribs['src'] = source;
  const node: DomNode = {
    type: 'tag',
    name: 'img',
    data: '',
    attribs: attribs,
    children: [],
    parent: null,
    xmlMode: false,
  };
  return outerHtmlOf(node, null);
}
