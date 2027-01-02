// case 替身：@kit.CoreFileKit fileIo → Node fs（仅重放，不进产品编译）。
// 可证：openSync(READ_ONLY)/readSync(fd, ArrayBuffer, {offset,length})/statSync(path).size/closeSync/accessSync。
// 失效：OHOS fileIo 的权限/沙箱/错误码语义不在 Node 重放面上。
import { accessSync as nodeAccessSync, closeSync, openSync, readSync as nodeReadSync, statSync as nodeStatSync } from 'node:fs';
export const fileIo = {
  OpenMode: { READ_ONLY: 0 },
  accessSync(path: string): boolean {
    try { nodeAccessSync(path); return true; } catch { return false; }
  },
  openSync(path: string, _mode: number): { fd: number } {
    return { fd: openSync(path, 'r') };
  },
  readSync(fd: number, buffer: ArrayBuffer, options?: { offset?: number; length?: number }): number {
    const view: Uint8Array = new Uint8Array(buffer);
    const length: number = options?.length !== undefined ? options.length : view.length;
    const position: number | null = options?.offset !== undefined ? options.offset : null;
    return nodeReadSync(fd, view, 0, length, position);
  },
  statSync(path: string): { size: number } {
    return { size: nodeStatSync(path).size };
  },
  closeSync(file: { fd: number }): void {
    closeSync(file.fd);
  },
};
