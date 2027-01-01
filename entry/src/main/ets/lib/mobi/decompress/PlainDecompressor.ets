// 上游 app/src/main/java/io/legado/app/lib/mobi/decompress/PlainDecompressor.kt（9 行）：
// compression=1，原样返回入参（同一个数组引用，不做拷贝）。

import type { Decompressor } from './Decompressor';

export class PlainDecompressor implements Decompressor {
  decompress(data: Uint8Array): Uint8Array {
    return data;
  }
}
