// 上游 app/src/main/java/io/legado/app/lib/mobi/decompress/Lz77Decompressor.kt（49 行）逐行转写。
//
// 边界替身（第四档，登记见 docs/known-deviations.md「MOBI B1/B2 平台替身」）：
//   1. androidx.core.util.Pools.SynchronizedPool<ByteArray>(2) -> 本文件内的 SynchronizedPool<T>：
//      容量 2、后进先出（AndroidX SimplePool 的数组池语义）。池只复用输出缓冲，不影响输出字节；
//      本端不做跨线程加锁（ArkTS 单线程/每个 Worker 各自实例，无共享可变对象）。
//   2. ' '.code.toByte() -> 0x20；c.toByte() -> put() 写 Uint8Array 时按 & 0xFF 截断。
//   3. JVM 固定长度 ByteArray 写越界抛 ArrayIndexOutOfBoundsException；JS Uint8Array 越界赋值会静默丢弃，
//      故用 put() 显式检查并抛同名 Error 子类，保持与上游相同的可观测失败。

import type { Decompressor } from './Decompressor';
import { byteAnd } from '../utils/BitwiseExtensions';

/** 上游 androidx.core.util.Pools.SynchronizedPool 的局部替身：容量 maxPoolSize 的后进先出池。 */
export class SynchronizedPool<T> {
  private readonly items: Array<T | null>;
  private size: number = 0;

  constructor(maxPoolSize: number) {
    this.items = new Array<T | null>(maxPoolSize);
    for (let i = 0; i < maxPoolSize; i++) {
      this.items[i] = null;
    }
  }

  acquire(): T | null {
    if (this.size > 0) {
      this.size -= 1;
      const item: T | null = this.items[this.size];
      this.items[this.size] = null;
      return item;
    }
    return null;
  }

  release(instance: T): boolean {
    if (this.size < this.items.length) {
      this.items[this.size] = instance;
      this.size += 1;
      return true;
    }
    return false;
  }
}

/** JVM 数组写越界的同名错误（见文件头第 3 条）。 */
export class ArrayIndexOutOfBoundsException extends Error {
  constructor() {
    super('Array index out of bounds');
    this.name = 'ArrayIndexOutOfBoundsException';
  }
}

function put(out: Uint8Array, index: number, value: number): void {
  if (index < 0 || index >= out.length) {
    throw new ArrayIndexOutOfBoundsException();
  }
  out[index] = value & 0xFF;
}

export class Lz77Decompressor implements Decompressor {
  private readonly textRecordSize: number;
  readonly pool: SynchronizedPool<Uint8Array> = new SynchronizedPool<Uint8Array>(2);

  constructor(textRecordSize: number) {
    this.textRecordSize = textRecordSize;
  }

  decompress(data: Uint8Array): Uint8Array {
    const pooled: Uint8Array | null = this.pool.acquire();
    const out: Uint8Array = pooled !== null ? pooled : new Uint8Array(this.textRecordSize);

    let i: number = 0;
    let o: number = 0;
    while (i < data.length) {
      let c: number = byteAnd(data[i], 0x00FF);
      i++;
      if (c >= 0x01 && c <= 0x08) {
        let j: number = 0;
        while (j < c && i + j < data.length) {
          put(out, o, data[i + j]);
          o++;
          j++;
        }
        i += c;
      } else if (c <= 0x7f) {
        put(out, o, c);
        o++;
      } else if (c >= 0xC0) {
        put(out, o, 0x20);
        o++;
        put(out, o, c ^ 0x80);
        o++;
      } else {
        if (i < data.length) {
          c = (c << 8) | byteAnd(data[i], 0xFF);
          i++;
          const length: number = (c & 0x0007) + 3;
          const location: number = (c >> 3) & 0x7FF;
          if (location >= 1 && location <= o) {
            for (let j = 0; j < length; j++) {
              const idx: number = o - location;
              put(out, o, out[idx]);
              o++;
            }
          }
        }
      }
    }

    const result: Uint8Array = new Uint8Array(o);
    for (let k = 0; k < o; k++) {
      result[k] = out[k];
    }
    this.pool.release(out);
    return result;
  }
}
