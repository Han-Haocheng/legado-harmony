// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/KF8Header.kt（9 行）逐字段转写。

export class KF8Header {
  readonly fdst: number;
  readonly numFdst: number;
  readonly frag: number;
  readonly skel: number;
  readonly guide: number;

  constructor(fdst: number, numFdst: number, frag: number, skel: number, guide: number) {
    this.fdst = fdst;
    this.numFdst = numFdst;
    this.frag = frag;
    this.skel = skel;
    this.guide = guide;
  }
}
