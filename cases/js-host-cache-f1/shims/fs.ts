// 内存文件系统 shim：replay 只测行为语义，不测真实 IO。
const files = new Map();
const OpenMode = { READ_WRITE: 1, READ_ONLY: 2, CREATE: 4, TRUNC: 8 };
export default {
  OpenMode,
  accessSync(p) { return files.has(String(p)); },
  mkdirSync() {},
  openSync(p, _m) { return { fd: String(p) }; },
  writeSync(fd, data) { files.set(String(fd), String(data)); return 0; },
  closeSync() {},
  statSync(p) { const v = files.get(String(p)) ?? ""; return { size: v.length }; },
  readSync(fd, buf) { const v = files.get(String(fd)) ?? ""; new Uint8Array(buf).set(new TextEncoder().encode(v)); return 0; },
  unlinkSync(p) { files.delete(String(p)); },
};
