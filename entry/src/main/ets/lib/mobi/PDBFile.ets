// 上游 app/src/main/java/io/legado/app/lib/mobi/PDBFile.kt（49 行）逐条转写。
//
// 平台替身（B 档，登记见 cases/mobi-b5/README.md 与 docs/known-deviations.md）：
//   android.os.ParcelFileDescriptor + java.io.FileInputStream/FileChannel
//     -> 构造入参改为本地文件路径 string（Holder 命名为 pfd），@kit.CoreFileKit fileIo 随机读。
//   可证：79B 头（name/type/creator/recordCount）、78 起点的偏移表、getRecordData 的偏移/长度/越界；
//   失效：Android 文件描述符所有权与 close 语义（本端 close() = fileIo.closeSync 关闭打开的 file）。
//
// 其余差异：
//   - java IndexOutOfBoundsException -> 本文件导出的同名 Error 子类。
//   - FileChannel.read(buffer, position) 绝对读 -> readChannel()：按当前 buffer.position() 写入至 limit，
//     读完前移 position（与 FileChannel.read 前移 buffer.position 同口径）。
//   - fc.size() -> statSync 得到的文件字节数（文件不变，构造时取一次）。

import { fileIo } from '@kit.CoreFileKit';
import { ByteBuffer } from './utils/ByteBuffer';
import { readString, readUInt16, readUInt32 } from './utils/ByteBufferExtensions';

/** java.lang.IndexOutOfBoundsException 的同名替身（PDBFile / MobiBook 越界用）。 */
export class IndexOutOfBoundsException extends Error {
  constructor(message: string = '') {
    super(message);
    this.name = 'IndexOutOfBoundsException';
  }
}

export class PDBFile {
  private readonly pfd: string;
  private readonly file: fileIo.File;
  private readonly fileSize: number;
  private readonly offsets: Array<number>;
  readonly name: string;
  readonly type: string;
  readonly creator: string;
  readonly recordCount: number;

  constructor(pfd: string) {
    this.pfd = pfd;
    this.file = fileIo.openSync(pfd, fileIo.OpenMode.READ_ONLY);
    this.fileSize = fileIo.statSync(pfd).size;
    let buffer: ByteBuffer = ByteBuffer.allocate(79);
    this.readChannel(buffer, 0);
    this.name = readString(buffer, 0, 32);
    this.type = readString(buffer, 60, 4);
    this.creator = readString(buffer, 64, 4);
    this.recordCount = readUInt16(buffer, 76);

    buffer = ByteBuffer.allocate(this.recordCount * 8);
    this.readChannel(buffer, 78);
    const offsets: Array<number> = new Array<number>(this.recordCount);
    for (let i = 0; i < this.recordCount; i++) {
      offsets[i] = readUInt32(buffer, i * 8);
    }
    this.offsets = offsets;
  }

  /** FileChannel.read(ByteBuffer, long) 的替身：把文件 filePosition 起的数据读入 buffer 当前 position 到 limit。 */
  private readChannel(buffer: ByteBuffer, filePosition: number): number {
    const pos: number = buffer.position();
    const length: number = buffer.limit() - pos;
    if (length <= 0) {
      return 0;
    }
    const raw: ArrayBuffer = new ArrayBuffer(length);
    const count: number = fileIo.readSync(this.file.fd, raw, { offset: filePosition, length: length });
    const src: Uint8Array = new Uint8Array(raw, 0, count);
    const dst: Uint8Array = buffer.array();
    for (let i = 0; i < count; i++) {
      dst[pos + i] = src[i];
    }
    buffer.position(pos + count);
    return count;
  }

  getRecordData(index: number): ByteBuffer {
    if (index < 0 || index >= this.recordCount) {
      throw new IndexOutOfBoundsException('Record index out of bounds');
    }
    const nextOffset: number = index + 1 < this.offsets.length ? this.offsets[index + 1] : this.fileSize;
    const len: number = nextOffset - this.offsets[index];
    const buffer: ByteBuffer = ByteBuffer.allocate(len);
    this.readChannel(buffer, this.offsets[index]);
    return buffer;
  }

  close(): void {
    fileIo.closeSync(this.file);
  }
}
