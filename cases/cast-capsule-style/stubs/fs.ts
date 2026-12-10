// 平台替身：@kit.CoreFileKit 的 fs（内存文件系统）。只实现产品侧用到的调用，语义见各函数注释。
// 期望值不在这里：本文件只「记录」，断言在 scenario.ts。
export const fsState = {
  dirs: new Set<string>(),
  files: new Map<string, Uint8Array>(),
  sources: new Map<string, Uint8Array>(),
  handles: new Map<number, { path: string; read: Uint8Array | null; write: Uint8Array | null }>(),
  nextHandle: 1,
  reset(): void {
    fsState.dirs.clear();
    fsState.files.clear();
    fsState.sources.clear();
    fsState.handles.clear();
    fsState.nextHandle = 1;
  },
  namesUnder(dir: string): string[] {
    const out: string[] = [];
    for (const path of fsState.files.keys()) {
      if (path.startsWith(dir + '/')) {
        out.push(path.substring(dir.length + 1));
      }
    }
    out.sort();
    return out;
  },
};

function fdOf(fd: number | { fd: number }): number {
  return typeof fd === 'number' ? fd : fd.fd;
}

export const fs = {
  OpenMode: { READ_ONLY: 0, CREATE: 1, READ_WRITE: 2, TRUNC: 4 },
  accessSync(path: string): boolean {
    return fsState.dirs.has(path) || fsState.files.has(path);
  },
  mkdirSync(path: string, _recursive?: boolean): void {
    fsState.dirs.add(path);
  },
  openSync(path: string, mode: number): { fd: number } {
    const id = fsState.nextHandle;
    fsState.nextHandle += 1;
    let read: Uint8Array | null = null;
    if (mode === 0) {
      const source = fsState.sources.get(path) ?? fsState.files.get(path);
      if (source === undefined) {
        throw new Error('openSync: 打不开这张图片（桩）: ' + path);
      }
      read = source;
    }
    fsState.handles.set(id, { path, read, write: null });
    return { fd: id };
  },
  statSync(fd: number | { fd: number }): { size: number } {
    const handle = fsState.handles.get(fdOf(fd));
    return { size: handle === undefined || handle.read === null ? 0 : handle.read.length };
  },
  readSync(fd: number | { fd: number }, buffer: ArrayBuffer): number {
    const handle = fsState.handles.get(fdOf(fd));
    if (handle === undefined || handle.read === null) {
      return 0;
    }
    const target = new Uint8Array(buffer);
    const count = Math.min(target.length, handle.read.length);
    target.set(handle.read.subarray(0, count));
    return count;
  },
  writeSync(fd: number | { fd: number }, data: ArrayBuffer | Uint8Array): void {
    const handle = fsState.handles.get(fdOf(fd));
    if (handle === undefined) {
      return;
    }
    handle.write = data instanceof Uint8Array ? data : new Uint8Array(data);
  },
  closeSync(fd: number | { fd: number }): void {
    const id = fdOf(fd);
    const handle = fsState.handles.get(id);
    if (handle === undefined) {
      return;
    }
    if (handle.write !== null) {
      fsState.files.set(handle.path, handle.write);
    }
    fsState.handles.delete(id);
  },
  unlinkSync(path: string): void {
    fsState.files.delete(path);
  },
};
