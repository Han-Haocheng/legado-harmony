/**
 * MultiTtsZlibSourceReader —— MultiTtsSourceReader 端口的真实平台实现（issue #392 接线）。
 *
 * 端口语义（见 help/tts/MultiTtsVoicePackImporter.ets）：root 标识一个语音包，listEntries 给「包内条目名」，
 * readEntry 给「条目正文」，release 释放该 root 占用的临时资源。本实现支持两形态：
 *   - 目录形态：root 就是包目录 → 递归列文件（相对名），直接读；
 *   - zip 形态：root 是 .zip 沙箱路径或 picker 返回的 uri → 先把字节复制成沙箱内的 .zip，再解包到
 *     cacheDir 下的临时目录，之后按目录形态读。
 *
 * 解包本体只有一处：utils/ZipUtils.ets 的 unZipToPath（@ohos.zlib decompressFile，其文件头已取证
 * 「inFile 必须沙箱路径且以 .zip 结尾、outFile 必须已存在目录」）。本文件**不新写第二处解包逻辑**，
 * 也不复制 help/config/BubblePackageArchive.ets 的气泡包专用私有 ZIP 核（issue #393 的 canonical 判定未定，
 * 本卡只做调用方接线；见卡内评论）。
 *
 * C 类平台替身（登记 docs/known-deviations.md）：
 *   - @ohos.zlib 只提供整包解压，拿不到条目名与压缩比；端口因此以「解包后目录」为载体。
 *     可证范围 = 条目名与条目正文；失效范围 = 加密包 / 分卷包 / 平台解包错误码语义 / 解包后磁盘占用。
 *   - 目录形态本身是回退路径（不依赖 zlib），zip 形态失败时用户仍可改用目录形态导入。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { Logger } from '../../utils/AppLog';
import { FileUtils } from '../../utils/FileUtils';
import { ZipUtils } from '../../utils/ZipUtils';
import { MultiTtsSourceReader } from './MultiTtsVoicePackImporter';

/** 语音包体积上限：包内只有 4 个 yaml，64MB 之外按异常拒绝（防误选大文件与解包放大） */
export class MultiTtsZlibSourceReader implements MultiTtsSourceReader {
  static readonly MAX_PACK_BYTES: number = 64 * 1024 * 1024;
  /** 临时目录名前缀（release 只清理自己造的目录，不动用户目录） */
  private static readonly TEMP_PREFIX: string = '/multitts-';
  private readonly cacheDir: string;
  /** root → 已物化的包目录；同一 root 只解包一次（一次导入里 listEntries 与 readEntry 会各调一次） */
  private readonly roots: Map<string, string> = new Map<string, string>();
  private seq: number = 0;

  constructor(cacheDir: string) {
    this.cacheDir = cacheDir;
  }

  async listEntries(root: string): Promise<string[]> {
    const dir: string = await this.materialize(root);
    const files: string[] = ZipUtils.listFilesRecursive(dir);
    const out: string[] = [];
    for (let i: number = 0; i < files.length; i++) {
      out.push(files[i].substring(dir.length + 1));
    }
    return out;
  }

  async readEntry(root: string, name: string): Promise<string> {
    const dir: string = await this.materialize(root);
    const bytes: Uint8Array | null = FileUtils.readBytes(dir + '/' + name);
    if (bytes === null) {
      throw new Error('voice pack entry is unreadable: ' + name);
    }
    return util.TextDecoder.create('utf-8').decodeToString(bytes);
  }

  async release(root: string): Promise<void> {
    const dir: string | undefined = this.roots.get(root);
    if (dir === undefined) {
      return;
    }
    this.roots.delete(root);
    if (dir === root) {
      return;
    }
    FileUtils.deleteByPath(dir);
  }

  /**
   * zip 形态物化：复制成沙箱内 .zip → unZipToPath 解包到临时目录 → 记住 root→目录。
   * 目录形态原样返回（不复制、不清理用户目录）。
   */
  private async materialize(root: string): Promise<string> {
    const cached: string | undefined = this.roots.get(root);
    if (cached !== undefined) {
      return cached;
    }
    if (MultiTtsZlibSourceReader.isDirectory(root)) {
      this.roots.set(root, root);
      return root;
    }
    const stamp: string = Date.now().toString() + '-' + (this.seq++).toString();
    const zipPath: string = this.cacheDir + MultiTtsZlibSourceReader.TEMP_PREFIX + stamp + '.zip';
    const destDir: string = this.cacheDir + MultiTtsZlibSourceReader.TEMP_PREFIX + stamp;
    const src: fs.File = await fs.open(root, fs.OpenMode.READ_ONLY);
    try {
      const size: number = (await fs.stat(src.fd)).size;
      if (size <= 0 || size > MultiTtsZlibSourceReader.MAX_PACK_BYTES) {
        throw new Error('voice pack size out of range: ' + size.toString());
      }
      await fs.copyFile(src.fd, zipPath);
    } finally {
      await fs.close(src);
    }
    try {
      await ZipUtils.unZipToPath(zipPath, destDir);
    } catch (err) {
      Logger.error('MultiTts 解包失败: ' + (err as Error).message);
      MultiTtsZlibSourceReader.cleanup(destDir);
      throw new Error('voice pack unzip failed: ' + (err as Error).message);
    } finally {
      if (FileUtils.exist(zipPath)) {
        FileUtils.deleteByPath(zipPath);
      }
    }
    this.roots.set(root, destDir);
    return destDir;
  }

  private static cleanup(dir: string): void {
    if (FileUtils.exist(dir)) {
      FileUtils.deleteByPath(dir);
    }
  }

  private static isDirectory(path: string): boolean {
    try {
      return fs.statSync(path).isDirectory();
    } catch (err) {
      return false;
    }
  }
}
