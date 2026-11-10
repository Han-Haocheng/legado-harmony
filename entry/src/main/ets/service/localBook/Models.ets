import { CharsetCodec, forName } from "../../utils/Charsets";

/**
 * 上游 Book 的最小集（逐字段对应 src/io/legado/app/data/entities/Book.kt）。
 * fileCharset() / getSplitLongChapter() / isLocalModified() 与上游同名同义。
 */
export class Book {
  bookUrl: string;
  originName: string;
  name: string;
  charset: string | null;
  tocUrl: string;
  intro: string | null;
  wordCount: string | null;
  latestChapterTime: number;
  isLocal: boolean;
  kind: string | null;
  private splitLongChapterFlag: boolean;
  localModified: boolean;

  constructor(
    bookUrl: string = "",
    originName: string = "",
    name: string = "",
    charset: string | null = null,
    tocUrl: string = "",
    intro: string | null = null,
    wordCount: string | null = null,
    latestChapterTime: number = 0,
    isLocal: boolean = false,
    kind: string | null = null,
    splitLongChapterFlag: boolean = false,
    localModified: boolean = false,
  ) {
    this.bookUrl = bookUrl;
    this.originName = originName;
    this.name = name;
    this.charset = charset;
    this.tocUrl = tocUrl;
    this.intro = intro;
    this.wordCount = wordCount;
    this.latestChapterTime = latestChapterTime;
    this.isLocal = isLocal;
    this.kind = kind;
    this.splitLongChapterFlag = splitLongChapterFlag;
    this.localModified = localModified;
  }

  fileCharset(): CharsetCodec {
    return forName(this.charset !== null ? this.charset : "UTF-8");
  }

  setSplitLongChapter(limitLongContent: boolean): void {
    this.splitLongChapterFlag = limitLongContent;
  }

  getSplitLongChapter(): boolean {
    return this.splitLongChapterFlag;
  }

  isLocalModified(): boolean {
    return this.localModified;
  }
}

/** 上游 BookChapter 的最小集：字段、顺序、默认值全部保留。 */
export class BookChapter {
  url: string = "";
  title: string = "";
  isVolume: boolean = false;
  tocLevel: number = 0;
  baseUrl: string = "";
  bookUrl: string = "";
  index: number = 0;
  isVip: boolean = false;
  isPay: boolean = false;
  resourceUrl: string | null = null;
  tag: string | null = null;
  wordCount: string | null = null;
  start: number | null = null;
  end: number | null = null;
  startFragmentId: string | null = null;
  endFragmentId: string | null = null;
  variable: string | null = null;
  reviewImg: string | null = null;
}

/** 上游 TxtTocRule 的最小集（TextFile 只用 chapterRule / volumeRule / serialNumber / enable）。 */
export class TxtTocRule {
  id: number;
  name: string;
  chapterRule: string;
  volumeRule: string;
  example: string | null;
  serialNumber: number;
  enable: boolean;

  constructor(
    id: number = 0,
    name: string = "",
    chapterRule: string = "",
    volumeRule: string = "",
    example: string | null = null,
    serialNumber: number = -1,
    enable: boolean = true,
  ) {
    this.id = id;
    this.name = name;
    this.chapterRule = chapterRule;
    this.volumeRule = volumeRule;
    this.example = example;
    this.serialNumber = serialNumber;
    this.enable = enable;
  }
}
