// 重放边界替身：@kit.CoreFileKit 的 fileIo（KtorServer /addLocalBook 临时文件与 /cover 读取；Node 侧用 node:fs 承载）
import * as nodeFs from 'node:fs';
export const fileIo = {
  OpenMode: { READ_ONLY: 0, WRITE_ONLY: 1, READ_WRITE: 2, CREATE: 64, TRUNC: 512 },
  statSync(path: string): { size: number } {
    return { size: nodeFs.statSync(path).size };
  },
  openSync(path: string, flags: number): { fd: number } {
    const fd = nodeFs.openSync(path, (flags & 512) !== 0 ? 'w' : 'r');
    return { fd };
  },
  writeSync(fd: number, buffer: ArrayBuffer): number {
    return nodeFs.writeSync(fd, new Uint8Array(buffer));
  },
  readSync(fd: number, buffer: ArrayBuffer): number {
    return nodeFs.readSync(fd, new Uint8Array(buffer), 0, buffer.byteLength, 0);
  },
  closeSync(file: any): void { nodeFs.closeSync(typeof file === 'number' ? file : file.fd); },
  unlinkSync(path: string): void { nodeFs.unlinkSync(path); },
};
