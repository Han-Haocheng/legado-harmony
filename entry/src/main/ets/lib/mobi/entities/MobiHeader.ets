// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/MobiHeader.kt（22 行）逐字段转写。
// 字段名/构造参数顺序逐字保留（含上游拼写 languege）。

export class MobiHeader {
  readonly identifier: string;
  readonly length: number;
  readonly type: number;
  readonly encoding: number;
  readonly uid: number;
  readonly version: number;
  readonly titleOffset: number;
  readonly titleLength: number;
  readonly localeRegion: number;
  readonly localeLanguage: number;
  readonly resourceStart: number;
  readonly huffcdic: number;
  readonly numHuffcdic: number;
  readonly exthFlag: number;
  readonly trailingFlags: number;
  readonly indx: number;
  readonly title: string;
  readonly languege: string;

  constructor(identifier: string, length: number, type: number, encoding: number, uid: number,
    version: number, titleOffset: number, titleLength: number, localeRegion: number, localeLanguage: number,
    resourceStart: number, huffcdic: number, numHuffcdic: number, exthFlag: number, trailingFlags: number,
    indx: number, title: string, languege: string) {
    this.identifier = identifier;
    this.length = length;
    this.type = type;
    this.encoding = encoding;
    this.uid = uid;
    this.version = version;
    this.titleOffset = titleOffset;
    this.titleLength = titleLength;
    this.localeRegion = localeRegion;
    this.localeLanguage = localeLanguage;
    this.resourceStart = resourceStart;
    this.huffcdic = huffcdic;
    this.numHuffcdic = numHuffcdic;
    this.exthFlag = exthFlag;
    this.trailingFlags = trailingFlags;
    this.indx = indx;
    this.title = title;
    this.languege = languege;
  }
}
