import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { MangaExportNaming } from '../../../utils/MangaExportNaming';

/**
 * MangaExportWriter —— 上游 data/repository/manga/MangaExportWriter.kt（142 行）的导出流程。
 *
 * ## C 类偏差（重点，不是遗漏）
 *
 * 上游 writeCbz 用 java.util.zip 的 ZipOutputStream 流式逐 entry 写入（自己管 entry 顺序、Deflater 压缩方法）。
 * 本端按 2026-11-30 裁定走方案 B：先把条目写成临时目录里的真实文件树，再用 zlib 对目录整体压缩。
 *
 * | 项 | 上游 | 本端 | 是否可证 |
 * |---|---|---|---|
 * | 解压后的条目名（相对路径） | 章号_安全章名/页号.ext | 同 | 可证（MangaExportNaming.entryPath 1:1 + 目录树同名落盘） |
 * | 条目字节内容 | 原始编码字节直拷 | 同（逐文件 copy，不解码） | 可证 |
 * | entry 在 zip 内的排列顺序 | 按 pages 顺序 | zip 库决定（目录遍历顺序） | 不可证（消费者只解压，不依赖顺序） |
 * | 压缩方法与参数 | Deflater 默认 | zlib 默认 | 不可证 |
 * | 是否含顶层目录名 | 无（entry 直接从章目录开始） | 取决于 zlib 打包方式 | 见 TODO，接入时必须实测并把结论补进本表 |
 *
 * 可证范围一句话：解压后「条目名 → 字节内容」映射与上游一致；压缩容器层面的顺序与算法不做等价声明。
 *
 * ## 临时目录清理（硬要求）
 * writeCbz 的临时工作目录在 finally 里删除：成功、失败、抛错三种路径都删，不在用户目录留垃圾。
 */
export class MangaExportPage {
  readonly chapterNumber: number;
  readonly chapterTitle: string;
  readonly pageNumber: number;
  /** 源图片的绝对路径（上游 openStream: () -> InputStream 的替身；本端是文件系统路径） */
  readonly sourcePath: string;

  constructor(chapterNumber: number, chapterTitle: string, pageNumber: number, sourcePath: string) {
    this.chapterNumber = chapterNumber;
    this.chapterTitle = chapterTitle;
    this.pageNumber = pageNumber;
    this.sourcePath = sourcePath;
  }
}

export class PreparedMangaExportPage {
  readonly page: MangaExportPage;
  /** 相对条目路径：章号_安全章名/页号.ext */
  readonly path: string;

  constructor(page: MangaExportPage, path: string) {
    this.page = page;
    this.path = path;
  }
}

/** 上游 internal class MangaExportPageException(val page, cause: Exception) : IOException(cause) */
export class MangaExportPageException extends Error {
  readonly page: MangaExportPage;

  constructor(page: MangaExportPage, cause: Error) {
    super(cause.message);
    this.page = page;
  }
}

/** 上游 internal object MangaExportWriter */
export class MangaExportWriter {
  /** 上游 suspend fun prepare(pages) —— 定扩展名与条目路径，1:1 */
  static async prepare(pages: MangaExportPage[]): Promise<PreparedMangaExportPage[]> {
    const chapterNumbers: number[] = [];
    const pageNumbers: number[] = [];
    for (const page of pages) {
      chapterNumbers.push(page.chapterNumber);
      pageNumbers.push(page.pageNumber);
    }
    const chapterWidth: number = MangaExportNaming.chapterWidthOf(chapterNumbers);
    const pageWidth: number = MangaExportNaming.pageWidthOf(pageNumbers);
    const out: PreparedMangaExportPage[] = [];
    for (const page of pages) {
      let extension: string = '';
      try {
        const header: Uint8Array = await MangaExportWriter.readHeader(page.sourcePath);
        extension = MangaExportNaming.imageExtension(header);
      } catch (err) {
        throw new MangaExportPageException(page, err as Error);
      }
      out.push(new PreparedMangaExportPage(page,
        MangaExportNaming.entryPath(page.chapterNumber, page.chapterTitle, page.pageNumber,
          extension, chapterWidth, pageWidth)));
    }
    return out;
  }

  /** 上游 suspend fun writeFolder(pages, openOutput, onProgress) —— 逐页写真实文件（不解码） */
  static async writeFolder(pages: PreparedMangaExportPage[], rootDir: string,
    onProgress: (done: number, total: number) => void): Promise<void> {
    for (let index = 0; index < pages.length; index++) {
      const prepared: PreparedMangaExportPage = pages[index];
      const target: string = rootDir + '/' + prepared.path;
      MangaExportWriter.ensureParentDir(target);
      await fs.copyFile(prepared.page.sourcePath, target);
      onProgress(index + 1, pages.length);
    }
  }

  /**
   * 上游 suspend fun writeCbz(pages, output, onProgress) —— 方案 B：
   * 写临时目录 → zlib 整目录压缩到 outputPath → finally 删临时目录（成功失败都删）。
   */
  static async writeCbz(pages: PreparedMangaExportPage[], outputPath: string, tempDir: string,
    onProgress: (done: number, total: number) => void): Promise<void> {
    try {
      if (!fs.accessSync(tempDir)) fs.mkdirSync(tempDir, true);
      await MangaExportWriter.writeFolder(pages, tempDir, onProgress);
      // TODO(能力待核实)：zlib.compressFile 对目录的打包语义需在目标设备实测——
      // 是否包含顶层目录名、空目录是否保留。实测后把结论补进文件头的 C 类偏差表。
      // SDK 签名：compressFile(inFile, outFile, options: Options): Promise<void> —— options 必填（3 参），
      // 不传会报 "Expected 3-4 arguments, but got 2"。等级用上游 Deflater 默认（DEFAULT_COMPRESSION）。
      const options: zlib.Options = {
        level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION
      };
      await zlib.compressFile(tempDir, outputPath, options);
    } finally {
      // 硬要求：临时目录用完必删，失败也要删，不在用户目录留垃圾
      MangaExportWriter.deleteTreeQuietly(tempDir);
    }
  }

  /** 读文件头最多 HEADER_SIZE 字节（上游 ByteArray(64) 循环读满） */
  private static async readHeader(sourcePath: string): Promise<Uint8Array> {
    const buffer: ArrayBuffer = new ArrayBuffer(MangaExportNaming.HEADER_SIZE);
    const file = fs.openSync(sourcePath, fs.OpenMode.READ_ONLY);
    try {
      const read: number = await fs.read(file.fd, buffer, { offset: 0, length: buffer.byteLength });
      return new Uint8Array(buffer.slice(0, read > 0 ? read : 0));
    } finally {
      fs.closeSync(file);
    }
  }

  private static ensureParentDir(targetPath: string): void {
    const slash: number = targetPath.lastIndexOf('/');
    if (slash <= 0) return;
    const dir: string = targetPath.substring(0, slash);
    if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
  }

  /** 递归删除（失败只吞掉，不掩盖主流程异常） */
  private static deleteTreeQuietly(path: string): void {
    try {
      if (!fs.accessSync(path)) return;
      const stat = fs.statSync(path);
      if (stat.isDirectory()) {
        const names: string[] = fs.listFileSync(path);
        for (const name of names) {
          MangaExportWriter.deleteTreeQuietly(path + '/' + name);
        }
      }
      fs.rmdirSync(path);
    } catch (err) {
      // 清理失败不掩盖主流程异常
    }
  }
}
