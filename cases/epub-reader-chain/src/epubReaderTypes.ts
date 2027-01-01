// 平台桥接口：TS 侧替代 java.util.zip.ZipInputStream 的条目迭代/读字节能力（replay 注入实现）。
export interface StreamZipEntry {
  getName(): string;
  isDirectory(): boolean;
}

export interface ZipInputStreamLike {
  getNextEntry(): StreamZipEntry | null;
  readEntryBytes(): number[];
  closeEntry(): void;
}
