// cases/mobi-import-wire 的合成 PDB smoke 替身（非产品树）：
//   Book / BookChapter / BookParser / Logger / LocalBook / FileUtils / HtmlFormatter.format /
//   LocalBookSemanticHtml.{kotlinIsBlank,plainText,sanitizeImage} / lib/jsoup/Dom 最小面。
// 可证范围：MobiBookParser → MobiFile → lib/mobi 的目录/正文/upBookInfo 串接；
// 失效范围：实体字段全集、真实 LocalBook 规划/封面落点注入、jsoup DOM（本 case kf6_basic 语料无 HTML 标签，
//   selectInDocument 恒返回 []，outerHtmlOf 直接回原文）、HtmlFormatter 清洗、ImageKit 编解码。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

export class Book {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  originName: string = '';
  origin: string = 'local';
  type: number = 0;
  intro: string | null = null;
  totalChapterNum: number = 0;
  latestChapterTitle: string = '';
  coverUrl: string | null = null;
}
export class BookChapter {
  index: number = 0;
  bookUrl: string = '';
  title: string = '';
  url: string = '';
  isVolume: boolean = false;
  variable: string | null = null;
  private variableMap: Map<string, string> = new Map<string, string>();
  putVariable(key: string, value: string | null): boolean {
    const existed: boolean = this.variableMap.has(key);
    if (value === null) this.variableMap.delete(key); else this.variableMap.set(key, value);
    return existed;
  }
  getVariable(key: string): string { return this.variableMap.get(key) ?? ''; }
}
export class BookParser {}

export const smokeLogs: string[] = [];
export class Logger {
  static info(message: string): void { smokeLogs.push('[I] ' + message); }
  static warn(message: string): void { smokeLogs.push('[W] ' + message); }
  static error(message: string): void { smokeLogs.push('[E] ' + message); }
}

function md5Encode16(text: string): string {
  return createHash('md5').update(text, 'utf8').digest('hex').substring(8, 24);
}
function pathOf(uri: string): string {
  return uri.indexOf('file://') === 0 ? uri.substring(7) : uri;
}
export class LocalBook {
  static cacheRoot: string = '';
  static setCacheRoot(dir: string): void { LocalBook.cacheRoot = dir; }
  static getBookPFD(book: Book): string | null {
    const path: string = pathOf(book.bookUrl);
    if (path.length === 0 || !existsSync(path)) return null;
    return path;
  }
  static getCoverPath(book: Book): string {
    if (LocalBook.cacheRoot.length === 0) return '';
    return LocalBook.cacheRoot + '/covers/' + md5Encode16(book.bookUrl) + '.jpg';
  }
}

export class FileUtils {
  static writeBytes(filepath: string, data: Uint8Array): boolean {
    mkdirSync(dirname(filepath), { recursive: true });
    writeFileSync(filepath, data);
    return true;
  }
}
export function format(html: string | null): string { return html ?? ''; }
export function kotlinIsBlank(text: string): boolean { return text.trim().length === 0; }
export function plainText(html: string, _decodeEntities: boolean = true): string {
  const text: string = String(html).replace(/<[^>]+>/g, '');
  return text.replace(/\s+/g, ' ').trim();
}

export class AnyNode {
  type: string = 'tag';
  tag: string = '';
  attribs: Record<string, string> = {};
  children: AnyNode[] = [];
  parent: AnyNode | null = null;
  text: string = '';
}
export class DocumentNode extends AnyNode {}
export function parseHtml(source: string): DocumentNode {
  const doc: DocumentNode = new DocumentNode();
  doc.type = 'document';
  doc.text = source;
  return doc;
}
export function selectInDocument(_doc: DocumentNode, _selector: string): AnyNode[] { return []; }
export function textOf(node: AnyNode): string { return node.text; }
export function outerHtmlOf(node: AnyNode): string { return node.text; }
export function attrOf(node: AnyNode, key: string): string { return node.attribs[key] ?? ''; }
export function sanitizeImage(_img: AnyNode, _preserveAppearance: boolean = true): void {}
