// 上游 app/src/main/java/io/legado/app/lib/mobi/decompress/Decompressor.kt（7 行）：
// interface Decompressor { fun decompress(data: ByteArray): ByteArray }。
// ByteArray -> Uint8Array（仓库现代口径）。

export interface Decompressor {
  decompress(data: Uint8Array): Uint8Array;
}
