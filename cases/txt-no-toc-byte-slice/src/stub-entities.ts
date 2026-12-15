// 边界替身：Book / BookChapter / TxtTocRule 只保留无目录切块链读到的字段。
import { CharsetCodec } from './stub-charsets.ts';
export class Book {
  constructor(charset = null) {
    this.bookUrl = 'file:///txt-case/a.txt';
    this.originName = 'a.txt';
    this.name = 'a.txt';
    this.charset = charset;
    this.tocUrl = '';
    this.wordCount = '';
    this.intro = '';
  }
  fileCharset() { return new CharsetCodec(this.charset === null ? 'UTF-8' : this.charset); }
  isLocalModified() { return false; }
  getSplitLongChapter() { return false; }
}
export class BookChapter {
  constructor() { this.title = ''; this.start = null; this.end = null; this.wordCount = ''; this.isVolume = false; this.tocLevel = 0; this.index = 0; this.bookUrl = ''; this.url = ''; }
}
export class TxtTocRule {
  constructor(id = 0, name = '', chapterRule = '', volumeRule = '', ruleAnchor = null, serialNumber = 0, enable = true) {
    this.id = id; this.name = name; this.chapterRule = chapterRule; this.volumeRule = volumeRule;
    this.ruleAnchor = ruleAnchor; this.serialNumber = serialNumber; this.enable = enable;
  }
}
