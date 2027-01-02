// case 替身：@kit.CoreFileKit fileIo 的最小面（node:fs 垫片；accessSync 返回 boolean，与产品调用口径一致）
import * as nodefs from 'node:fs';

export const fileIo = {
  accessSync(path: string): boolean {
    nodefs.accessSync(path);
    return true;
  },
  statSync(path: string): { isFile: () => boolean } {
    const stat = nodefs.statSync(path);
    return { isFile: (): boolean => stat.isFile() };
  },
  openSync(path: string, mode: number): { fd: number } {
    const flags: string = (mode & 512) !== 0 ? 'w+' : ((mode & 64) !== 0 ? 'a+' : 'r');
    return { fd: nodefs.openSync(path, flags) };
  },
  readSync(fd: number, buffer: ArrayBuffer): number {
    return nodefs.readSync(fd, new Uint8Array(buffer), 0, buffer.byteLength, null);
  },
  closeSync(file: { fd: number }): void { nodefs.closeSync(file.fd); },
};