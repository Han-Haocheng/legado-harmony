// 仅用于 Node 重放：产品 .ets 里的 `import { fileIo as fs } from '@kit.CoreFileKit'` 换成本文件。
// 语义对齐：renameSync 目标已存在即失败（对应 NioFileExchange 的 ATOMIC_MOVE 语义）；其余直通 node:fs。
import { closeSync as nClose, existsSync, fsyncSync as nFsync, mkdirSync as nMkdir, openSync as nOpen, readFileSync, readdirSync, readSync as nRead, renameSync as nRename, rmdirSync as nRmdir, statSync as nStat, unlinkSync as nUnlink, writeSync as nWrite } from 'node:fs';

const OpenMode = { CREATE: 0o0100, WRITE_ONLY: 0o1, TRUNC: 0o1000 } as const;

export const fileIo = {
  OpenMode,
  accessSync(path: string): boolean {
    return existsSync(path);
  },
  renameSync(source: string, target: string): void {
    if (existsSync(target)) {
      throw new Error('target already exists: ' + target);
    }
    nRename(source, target);
  },
  unlinkSync(path: string): void {
    nUnlink(path);
  },
  listFileSync(path: string): string[] {
    return readdirSync(path) as string[];
  },
  rmdirSync(path: string): void {
    nRmdir(path);
  },
  mkdirSync(path: string, recursive?: boolean): boolean {
    nMkdir(path, { recursive: recursive === true });
    return true;
  },
  statSync(path: string): { size: number; isFile(): boolean; isDirectory(): boolean } {
    const stat = nStat(path);
    return { size: stat.size, isFile: () => stat.isFile(), isDirectory: () => stat.isDirectory() };
  },
  openSync(path: string, mode: number, _perm?: number): { fd: number } {
    const writeMode = (mode & OpenMode.WRITE_ONLY) !== 0 || (mode & OpenMode.CREATE) !== 0 || (mode & OpenMode.TRUNC) !== 0;
    return { fd: nOpen(path, writeMode ? 'w' : 'r') };
  },
  readSync(fd: number, buffer: ArrayBuffer, options?: { offset?: number; length?: number }): number {
    const bytes = new Uint8Array(buffer);
    const position = options?.offset ?? null;
    const length = options?.length ?? bytes.length;
    return nRead(fd, bytes, 0, length, position);
  },
  writeSync(fd: number, data: string | ArrayBuffer | Uint8Array): void {
    if (typeof data === 'string') {
      nWrite(fd, data);
      return;
    }
    nWrite(fd, data instanceof Uint8Array ? data : new Uint8Array(data));
  },
  fsyncSync(fd: number): void {
    nFsync(fd);
  },
  closeSync(handle: { fd: number }): void {
    nClose(handle.fd);
  },
  readTextSync(path: string): string {
    return readFileSync(path, 'utf8');
  },
};
