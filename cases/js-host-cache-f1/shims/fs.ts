// 内存文件系统 shim：replay 只测行为语义，不测真实 IO。
// 同时提供默认导出（旧 CacheManager 的 @ohos.file.fs 形态）与命名导出 fileIo（ACache 的 @kit.CoreFileKit 形态）。
const files = new Map();
const OpenMode = { READ_WRITE: 1, READ_ONLY: 2, CREATE: 4, TRUNC: 8, APPEND: 16 };
const fileIo = {
  OpenMode,
  accessSync(p) { return files.has(String(p)); },
  mkdirSync() {},
  openSync(p, _m) { return { fd: String(p) }; },
  writeSync(fd, data) { files.set(String(fd), String(data)); return 0; },
  closeSync() {},
  statSync(p) { const v = files.get(String(p)) ?? ""; return { size: v.length, mtime: 0 }; },
  readSync(fd, buf) { const v = files.get(String(fd)) ?? ""; const enc = new TextEncoder().encode(v); new Uint8Array(buf).set(enc.subarray(0, buf.byteLength)); return Math.min(enc.length, buf.byteLength); },
  readTextSync(p) { return files.get(String(p)) ?? ""; },
  listFileSync(dir) {
    const pre = String(dir) + '/';
    return [...files.keys()].filter((k) => String(k).startsWith(pre)).map((k) => String(k).slice(pre.length));
  },
  unlinkSync(p) { files.delete(String(p)); },
};
export { fileIo };
export default fileIo;
