// 上游 app/src/main/java/io/legado/app/lib/mobi/decompress/CDICData.kt（6 行）逐字段转写。
// 类名逐字保留：CDICEntry（文件名为 CDICData.kt）。data/decompressed 是 var（解压后回写缓存）。

export class CDICEntry {
  data: Uint8Array;
  decompressed: boolean;

  constructor(data: Uint8Array, decompressed: boolean) {
    this.data = data;
    this.decompressed = decompressed;
  }
}
