// 边界替身：Book / BookChapter / ReplaceRule / BookExportSettings / NoStackTraceException。
// 行为对齐 cases/misc-m5b2-export/stubs 的实体替身（观测事件同名）。
import { record } from './runtime.ts';

const lastModified: Map<string, number> = new Map<string, number>();

export function setLastModified(bookUrl: string, value: number): void {
  lastModified.set(bookUrl, value);
}

export function resetLastModified(): void {
  lastModified.clear();
}

export class ReplaceRule {
  id: number = 0;
  name: string = '';
  group: string | null = null;
  pattern: string = '';
  replacement: string = '';
  isEnabled: boolean = true;
  isRegex: boolean = true;
}

export class BookExportSettings {
  bookExportFileName: string | null = null;
  episodeExportFileName: string = '';
  exportCharset: string = 'UTF-8';
  exportUseReplace: boolean = true;
  exportToWebDav: boolean = false;
  exportNoChapterName: boolean = false;
  enableCustomExport: boolean = false;
  exportType: number = 0;
  exportPictureFile: boolean = false;
  parallelExportBook: boolean = false;
  mangaExportFormat: string = 'cbz';
}

export class NoStackTraceException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'NoStackTraceException';
  }
}

export class Book {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  kind: string | null = null;
  intro: string | null = null;
  customIntro: string | null = null;
  coverUrl: string | null = null;
  customCoverUrl: string | null = null;
  customTag: string | null = null;
  origin: string = '';
  originName: string = '';
  wordCount: string | null = null;
  type: number = 0;
  group: number = 0;
  remark: string | null = null;
  totalChapterNum: number = 0;
  latestChapterTime: number = 0;
  useReplaceRule: boolean | null = null;
  reSegment: boolean | null = null;

  getRealAuthor(): string {
    return this.author.replace(new RegExp('^\\s*作\\s*者[:：\\s]+|\\s+著', 'g'), '');
  }

  getDisplayIntro(): string {
    if (this.customIntro !== null && this.customIntro.length > 0) {
      return this.customIntro;
    }
    return this.intro !== null && this.intro !== undefined ? this.intro : '';
  }

  getDisplayCover(): string | null {
    if (this.customCoverUrl !== null && this.customCoverUrl !== undefined && this.customCoverUrl.length > 0) {
      return this.customCoverUrl;
    }
    return this.coverUrl;
  }

  getUseReplaceRule(defaultReplaceEnabled: boolean): boolean {
    if (this.useReplaceRule !== null && this.useReplaceRule !== undefined) {
      return this.useReplaceRule;
    }
    return defaultReplaceEnabled;
  }

  isLocalModified(): boolean {
    const isLocal: boolean = this.type === 0
      ? (this.origin === 'loc_book' || this.origin.startsWith('webDav::'))
      : ((this.type & 256) > 0);
    if (!isLocal) {
      return false;
    }
    record('localBook.getLastModified:' + this.bookUrl);
    const lm: number = lastModified.get(this.bookUrl) ?? 0;
    return lm > this.latestChapterTime;
  }

  static isImage(book: Book): boolean {
    return (book.type & 64) > 0;
  }
}

export class BookChapter {
  bookUrl: string = '';
  index: number = 0;
  title: string = '';
  url: string = '';
  isVolume: boolean = false;
  isVip: boolean = false;

  getDisplayTitle(replaceRules: ReplaceRule[] | null = null, useReplace: boolean = true,
    chineseConvert: boolean = true, chineseConverterType: number = 0): string {
    record('chapter.getDisplayTitle:' + this.bookUrl + '#' + this.index +
      '|useReplace=' + useReplace + ',chineseConvert=' + chineseConvert +
      ',converterType=' + chineseConverterType + ',rules=' + (replaceRules ? replaceRules.length : -1));
    return this.title;
  }
}
