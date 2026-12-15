/**
 * cases/restore-transaction-injection/stub-kit.ts —— @kit.* 平台导入的替身（C 类）。
 *
 * common/fileIo 只被 Restore.restore()/restoreUnzipped()/readText()（解压与读盘上半段）使用，
 * Restore.apply 路径不触达；触达即响亮失败。hilog 给真身复制的 AppLog.ts 用（no-op，
 * AppLog 自己的环形缓冲照跑）。
 */
export const common: Record<string, unknown> = {};

export const fileIo = {
  OpenMode: {},
  readTextSync(_path: string, _options?: unknown): string {
    throw new Error('stub-kit: fileIo.readTextSync 不在本 case 重放路径（Restore.apply 不读盘）');
  },
  open(): never {
    throw new Error('stub-kit: fileIo.open 不在本 case 重放路径（Restore.apply 不碰文件）');
  },
};

export const hilog = {
  info(_domain: number, _tag: string, _fmt: string, _msg?: string): void {},
  warn(_domain: number, _tag: string, _fmt: string, _msg?: string): void {},
  error(_domain: number, _tag: string, _fmt: string, _msg?: string): void {},
};
