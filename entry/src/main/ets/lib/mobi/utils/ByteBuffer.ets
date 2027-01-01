// ArkTS 版 java.nio.ByteBuffer 最小替身（mobi 域字节读取用，语言标准库重写，不是 Android 平台能力）。
//
// 上游 app/src/main/java/io/legado/app/lib/mobi/utils/ByteBufferExtensions.kt 以及本域
// PDBFile/MobiReader/MobiBook/HuffcdicDecompressor 均以 java.nio.ByteBuffer 承载大端字节读取；
// ArkTS 没有该类型，这里按 JVM ByteBuffer 的默认大端语义实现本域实际用到的读取方法子集。
//
// 与 java.nio.ByteBuffer 的差异（逐条）：
//   1. Java 的 get() 与 get(byte[]) 重载在 ArkTS 不能重载：单字节用 get()，批量拷贝用 getBytes(dst)。
//      getBytes(dst) 的语义 = Java get(byte[] dst)：从当前 position 起拷 dst.length 字节并前移 position。
//   2. Java long 用 bigint 承载，保留 64 位有符号语义。
//   3. 越界读取抛 BufferUnderflowException（与 Java get 系方法越界同名）；position 超界抛
//      IllegalArgumentException（与 Java ByteBuffer.position(int) 校验同一口径）。
//   4. 未实现 limit()/slice()/remaining() 等 B1 未消费的方法；本域后续批（PDBFile/MobiBook 等）
//      真要消费时再按同样的 Java 语义补，不预置未验证表面。

export class IllegalArgumentException extends Error {
  constructor(message: string = '') {
    super(message);
    this.name = 'IllegalArgumentException';
  }
}

export class BufferUnderflowException extends Error {
  constructor() {
    super('null');
    this.name = 'BufferUnderflowException';
  }
}

export class ByteBuffer {
  private readonly bytes: Uint8Array;
  private _position: number = 0;

  constructor(bytes: Uint8Array) {
    this.bytes = bytes;
  }

  static wrap(bytes: Uint8Array): ByteBuffer {
    return new ByteBuffer(bytes);
  }

  static allocate(capacity: number): ByteBuffer {
    return new ByteBuffer(new Uint8Array(capacity));
  }

  /** 上游 buffer.position(offset) / buffer.position() 的合并形式：传参设置并返回新位置，不传参读取当前位置。 */
  position(pos?: number): number {
    if (pos !== undefined) {
      if (pos < 0 || pos > this.bytes.length) {
        throw new IllegalArgumentException('position ' + pos + ' out of bounds');
      }
      this._position = pos;
    }
    return this._position;
  }

  private requireBytes(remaining: number): void {
    if (remaining < 0 || this._position + remaining > this.bytes.length) {
      throw new BufferUnderflowException();
    }
  }

  /** Java ByteBuffer.get()：返回 8 位补码（-128..127）并前移 1。 */
  get(): number {
    this.requireBytes(1);
    const b: number = this.bytes[this._position];
    this._position += 1;
    return b >= 128 ? b - 256 : b;
  }

  /** Java ByteBuffer.get(byte[] dst)：从当前 position 起拷 dst.length 字节并按量前移。 */
  getBytes(dst: Uint8Array): void {
    this.requireBytes(dst.length);
    for (let i = 0; i < dst.length; i++) {
      dst[i] = this.bytes[this._position + i];
    }
    this._position += dst.length;
  }

  /** Java ByteBuffer.getShort()：大端 16 位有符号。 */
  getShort(): number {
    this.requireBytes(2);
    const p: number = this._position;
    const v: number = (this.bytes[p] << 8) | this.bytes[p + 1];
    this._position = p + 2;
    return v >= 0x8000 ? v - 0x10000 : v;
  }

  /** Java ByteBuffer.getInt()：大端 32 位有符号。 */
  getInt(): number {
    this.requireBytes(4);
    const p: number = this._position;
    const v: number = (this.bytes[p] << 24) | (this.bytes[p + 1] << 16) |
      (this.bytes[p + 2] << 8) | this.bytes[p + 3];
    this._position = p + 4;
    return v;
  }

  /** Java ByteBuffer.getLong()：大端 64 位有符号，返回 bigint。 */
  getLong(): bigint {
    this.requireBytes(8);
    const p: number = this._position;
    const hi: number = (this.bytes[p] << 24) | (this.bytes[p + 1] << 16) |
      (this.bytes[p + 2] << 8) | this.bytes[p + 3];
    const lo: number = (this.bytes[p + 4] << 24) | (this.bytes[p + 5] << 16) |
      (this.bytes[p + 6] << 8) | this.bytes[p + 7];
    this._position = p + 8;
    return BigInt(hi) * BigInt(4294967296) + BigInt(lo >>> 0);
  }
}
