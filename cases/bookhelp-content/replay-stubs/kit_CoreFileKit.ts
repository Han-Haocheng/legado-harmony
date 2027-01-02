// [case-glue] 边界替身：@kit.CoreFileKit fileIo 同步面 -> node:fs（仅覆盖本 case 产品文件用到的 API）。
import * as nodefs from 'node:fs';

export const fileIo = {
  OpenMode: { READ_ONLY: 0, WRITE_ONLY: 1, READ_WRITE: 2, CREATE: 64, TRUNC: 512, APPEND: 1024 },
  accessSync(path: string): void { nodefs.accessSync(path); },
  statSync(target: string | number): { isFile: () => boolean; isDirectory: () => boolean; size: number; mtime: number } {
    const s = nodefs.statSync(target as string);
    return {
      isFile: (): boolean => s.isFile(),
      isDirectory: (): boolean => s.isDirectory(),
      size: s.size,
      mtime: Math.floor(s.mtimeMs / 1000),
    };
  },
  mkdirSync(path: string, recursion: boolean = false): void { nodefs.mkdirSync(path, { recursive: recursion }); },
  listFileSync(path: string): string[] { return nodefs.readdirSync(path) as string[]; },
  readTextSync(path: string, _options?: any): string { return nodefs.readFileSync(path, 'utf8'); },
  openSync(path: string, mode: number): { fd: number } {
    const READ_WRITE = 2, CREATE = 64, TRUNC = 512, APPEND = 1024;
    let flags: string = 'r';
    const access: number = mode & 3;
    if ((mode & (CREATE | TRUNC | APPEND)) !== 0) {
      if ((mode & APPEND) !== 0) flags = 'a';
      else if (access === READ_WRITE) flags = ((mode & TRUNC) !== 0) ? 'w+' : 'a+';
      else if (access === 1) flags = ((mode & TRUNC) !== 0) ? 'w' : 'a';
      else flags = 'r';
    } else if (access === READ_WRITE) {
      flags = 'r+';
    } else if (access === 1) {
      flags = 'r';
    }
    return { fd: nodefs.openSync(path, flags) };
  },
  writeSync(fdOrFile: number | { fd: number }, data: string | ArrayBuffer | Uint8Array, options?: any): number {
    const fd: number = typeof fdOrFile === 'number' ? fdOrFile : fdOrFile.fd;
    if (typeof data === 'string') {
      return nodefs.writeSync(fd, data);
    }
    const buf: Buffer = data instanceof ArrayBuffer ? Buffer.from(data) : Buffer.from(data.buffer, data.byteOffset, data.byteLength);
    if (options && typeof options.offset === 'number') {
      const len: number = typeof options.length === 'number' ? options.length : buf.length;
      return nodefs.writeSync(fd, buf, 0, len, options.offset);
    }
    return nodefs.writeSync(fd, buf);
  },
  readSync(fdOrFile: number | { fd: number }, buffer: ArrayBuffer, options?: any): number {
    const fd: number = typeof fdOrFile === 'number' ? fdOrFile : fdOrFile.fd;
    const len: number = (options && typeof options.length === 'number') ? options.length : buffer.byteLength;
    const out: Buffer = Buffer.alloc(len);
    const pos: number | null = (options && typeof options.offset === 'number') ? options.offset : null;
    const got: number = nodefs.readSync(fd, out, 0, len, pos);
    Buffer.from(buffer).set(out.subarray(0, got));
    return got;
  },
  closeSync(file: number | { fd: number }): void {
    nodefs.closeSync(typeof file === 'number' ? file : file.fd);
  },
  unlinkSync(path: string): void { nodefs.unlinkSync(path); },
  rmdirSync(path: string): void { nodefs.rmdirSync(path); },
  fsyncSync(fd: number): void { nodefs.fsyncSync(fd); },
  truncateSync(fd: number, length: number): void { nodefs.ftruncateSync(fd, length); },
  renameSync(oldPath: string, newPath: string): void { nodefs.renameSync(oldPath, newPath); },
  copyFileSync(src: string, dest: string): void { nodefs.copyFileSync(src, dest); },
  utimes(path: string, mtime: number): void {
    const t: Date = new Date(mtime);
    nodefs.utimesSync(path, t, t);
  },
};
