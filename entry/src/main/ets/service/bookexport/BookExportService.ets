import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { BookExportSettings } from '../../help/config/settings/BookExportSettings';
import { BookParser } from '../BookParser';
import { BookChapterDao } from '../../data/dao/BookChapterDao';
import { createContentProcessor } from '../BookContentAdapter';
import { BookContent, ContentProcessor } from '../../help/book/ContentProcessor';
import { format as formatIntroHtml } from '../../utils/HtmlFormatter';
import { FileUtils } from '../../utils/FileUtils';
import { Logger } from '../../utils/AppLog';

/**
 * 书架导出执行面（issue #155，Goal #144）。上游：
 *   service/ExportBookService.kt（导出编排）+ help/book/BookExtensions.kt:635 getExportFileName（文件名模板）
 *   + feature/bookexport/BookExportOptions.kt:25 exportTypeFor（格式判定）。
 *
 * 平台等价承载（C 类，可证范围 / 失效范围）：
 *   - 上游是前台 Service + 导出队列（waitExportBooks + 常驻通知），导出路径由 SAF 目录选择器预先选定；
 *     本端无长时任务/通知，改为「逐本 DocumentViewPicker.save() 选目标文件 → 内存组装 → fileIo 写入」。
 *     可证：每本书的导出格式判定、文件名模板、正文组装链与上游同序同参。
 *     失效：批量导出时上游选一次目录写全部，本端每本弹一次保存框（用户可逐本取消）；通知进度面缺失。
 *   - epub 写出：上游走 epublib EpubWriter（write-side），本端 epublib 只移植了读侧（lib/epublib），
 *     这里手写最小 EPUB 2.0（container/OPF/NCX/xhtml）+ zlib.compressFile 打包。
 *     可证：包内条目名 → 字节内容映射（mimetype/container/content.opf/toc.ncx/ch*.xhtml）。
 *     失效：mimetype 首条目未压缩的规范要求不保证；封面与内置 CSS 资源未嵌入（上游 setCover/setAssets 未转写）；
 *     目录按章节平铺（上游按卷嵌套）；GBK 等编码经由 zlib 不影响（epub 内 XML 恒 UTF-8，与上游一致）。
 *   - 内容来源：上游 exportTxt/exportEpub 经 BookHelp.getContent 只读缓存（在线书无缓存则跳过）；
 *     本端缓存读取面（BookHelp.getContent）未移植，在线书导出显式报错不静默；本地书走
 *     AppModule.parserOf(book).loadChapterContent（epub → EpubBookParser/KitEpubInfoProvider 兜底链，txt → TextFile）。
 *   - txt 头部：上游 getString(R.string.author_show/intro_show)；本端 string.json 同键值为英文占位，
 *     按上游字面量「作者：」「简介：」拼接（资源值差异已登记，见 PR）。
 *
 * 装配（CacheBook getter 惯用法的实例版）：AppModule.init 里显式 new，parserOf/isLocalBook 以函数注入，
 * 避免 service → di 的循环 import（2026-12-11 #156 修过同类问题）。
 */
export class BookExportPlan {
  /** 上游 exportTypeFor 的结果：'epub' | 'txt'（图片书在本端不可达，见 planExport） */
  format: string = 'txt';
  /** 含扩展名的目标文件名（DocumentSaveOptions.newFileNames 预填） */
  fileName: string = '';
  /** picker.fileSuffixChoices 用：'.txt' | '.epub' */
  suffix: string = '.txt';
}

/** epub 打包的内存文件（显式类，不用形状字面量） */
class ExportFile {
  readonly path: string;
  readonly text: string;

  constructor(path: string, text: string) {
    this.path = path;
    this.text = text;
  }
}

export class BookExportService {
  private readonly chapters: BookChapterDao;
  private readonly parserOf: (book: Book) => BookParser;
  private readonly isLocalBook: (book: Book) => boolean;
  /** 临时目录根（AppModule.init 注入 context.cacheDir；epub 打包中转） */
  private tempRoot: string = '';

  constructor(chapters: BookChapterDao, parserOf: (book: Book) => BookParser,
    isLocalBook: (book: Book) => boolean) {
    this.chapters = chapters;
    this.parserOf = parserOf;
    this.isLocalBook = isLocalBook;
  }

  setTempRoot(dir: string): void {
    this.tempRoot = dir;
  }

  /**
   * 导出计划：格式判定 + 文件名。上游两段：
   *   BookExportOptions.exportTypeFor(isManga)（BookExportOptions.kt:25）：
   *     isManga -> mangaExportFormat（本端图片导出未接入，显式报错）；否则 exportType==1 -> 'epub'，其余 'txt'。
   *   在线书：上游 BookHelp.getContent 只读缓存，本端缓存读取未移植 -> 显式报错（不静默失败）。
   */
  planExport(book: Book, settings: BookExportSettings): BookExportPlan {
    if (!this.isLocalBook(book)) {
      throw new Error('在线书导出依赖缓存正文读取（上游 BookHelp.getContent），本端未移植');
    }
    if (Book.isImage(book)) {
      throw new Error('图片书导出（mangaExportFormat）未接入');
    }
    const format: string = settings.exportType === 1 ? 'epub' : 'txt';
    const plan: BookExportPlan = new BookExportPlan();
    plan.format = format;
    plan.suffix = '.' + format;
    plan.fileName = this.exportFileName(book, format, settings.bookExportFileName);
    return plan;
  }

  /**
   * 上游 BookExtensions.kt:635 getExportFileName(suffix, template)：
   * 模板空 -> "{name} 作者：{getRealAuthor()}.{suffix}"；令牌 {name|author|group|source|remark}，
   * 未知令牌按上游 else 分支保留字面量；模板异常回落默认名（上游 catch 同）。
   * group 令牌：上游取查询注入的 Book.group，本端实体无该字段 -> 按上游 null 分支保留 "group" 字面量。
   */
  private exportFileName(book: Book, suffix: string, template: string | null): string {
    const fallback: string = book.name + ' 作者：' + book.getRealAuthor() + '.' + suffix;
    if (template === null || template.trim().length === 0) {
      return fallback;
    }
    try {
      const regex: RegExp = new RegExp('\\{([^}]*)\\}', 'g');
      let result: string = '';
      let lastEnd: number = 0;
      for (;;) {
        const match: RegExpExecArray | null = regex.exec(template);
        if (match === null) {
          break;
        }
        result += template.substring(lastEnd, match.index);
        result += this.templateField(book, match[1]);
        lastEnd = match.index + match[0].length;
      }
      if (lastEnd < template.length) {
        result += template.substring(lastEnd);
      }
      return result + '.' + suffix;
    } catch (err) {
      Logger.warn('BookExportService.exportFileName 模板错误，回落默认名: ' + (err as Error).message);
      return fallback;
    }
  }

  /** 上游 when(inside) 的字段表；未知/缺失按上游 append(inside) 保留字面量 */
  private templateField(book: Book, inside: string): string {
    const key: string = inside.toLowerCase();
    if (key === 'name') {
      return book.name;
    }
    if (key === 'author') {
      return book.getRealAuthor();
    }
    if (key === 'group') {
      return 'group';
    }
    if (key === 'source') {
      return book.originName;
    }
    if (key === 'remark') {
      return book.remark === null ? '' : book.remark;
    }
    return inside;
  }

  /**
   * txt 组装（上游 exportTxt -> getAllContents/getExportData，ExportBookService.kt:309/379/420）：
   * 头 = name / 作者：realAuthor / 简介：+\n+HtmlFormatter.format(intro)；每章 = "\n\n" + 处理后正文。
   * 处理参数与上游逐项一致：includeTitle = !exportNoChapterName，useReplace = exportUseReplace
   * （书级 getUseReplaceRule 在处理器内部按设置默认值套用），chineseConvert = false，reSegment = false。
   */
  async assembleTxt(book: Book, settings: BookExportSettings, rules: ReplaceRule[]): Promise<Uint8Array> {
    const chapters: BookChapter[] = await this.chapters.getChapterList(book.bookUrl);
    const includeTitle: boolean = !settings.exportNoChapterName;
    const parts: string[] = [];
    parts.push(book.name);
    parts.push('\n作者：' + book.getRealAuthor());
    const intro: string = formatIntroHtml(book.getDisplayIntro());
    parts.push('\n简介：' + '\n' + intro);
    for (const chapter of chapters) {
      const raw: string = chapter.isVolume ? '' : await this.parserOf(book).loadChapterContent(book, chapter);
      const processor: ContentProcessor = createContentProcessor(book, chapter, rules);
      const content: BookContent = processor.getContent(raw, includeTitle, settings.exportUseReplace, false, false);
      parts.push('\n\n' + content.contents.join('\n'));
    }
    return BookExportService.encodeText(parts.join(''), settings.exportCharset);
  }

  /**
   * epub 组装（上游 exportEpub，ExportBookService.kt:477-509 的最小等价面）：
   * container.xml + content.opf（metadata/manifest/spine）+ toc.ncx + 每章 xhtml，zlib 打包。
   * 章节顺序 = getChapterList 顺序（spine/itemref 同序）；正文组装链与 assembleTxt 同参。
   */
  async assembleEpub(book: Book, settings: BookExportSettings, rules: ReplaceRule[]): Promise<Uint8Array> {
    const chapters: BookChapter[] = await this.chapters.getChapterList(book.bookUrl);
    const uuid: string = BookExportService.randomUuid();
    const includeTitle: boolean = !settings.exportNoChapterName;
    const files: ExportFile[] = [];
    const manifestItems: string[] = [];
    const spineRefs: string[] = [];
    const navPoints: string[] = [];
    for (let i: number = 0; i < chapters.length; i++) {
      const chapter: BookChapter = chapters[i];
      const id: string = BookExportService.pad5(i + 1);
      const href: string = 'ch' + id + '.xhtml';
      const raw: string = chapter.isVolume ? '' : await this.parserOf(book).loadChapterContent(book, chapter);
      const processor: ContentProcessor = createContentProcessor(book, chapter, rules);
      const content: BookContent = processor.getContent(raw, includeTitle, settings.exportUseReplace, false, false);
      files.push(new ExportFile('OEBPS/' + href,
        BookExportService.chapterXhtml(chapter.title, content.contents)));
      manifestItems.push('<item id="ch' + id + '" href="' + href + '" media-type="application/xhtml+xml"/>');
      spineRefs.push('<itemref idref="ch' + id + '"/>');
      navPoints.push(BookExportService.navPoint(i + 1, chapter.title, href));
    }
    files.push(new ExportFile('mimetype', 'application/epub+zip'));
    files.push(new ExportFile('META-INF/container.xml', BookExportService.containerXml()));
    files.push(new ExportFile('OEBPS/content.opf',
      BookExportService.contentOpf(book, uuid, manifestItems, spineRefs)));
    files.push(new ExportFile('OEBPS/toc.ncx', BookExportService.tocNcx(book, uuid, navPoints)));
    return await this.zipFiles(files);
  }

  /** container.xml：rootfile 指向 OEBPS/content.opf（与上游 epublib 读取面解析的布局一致） */
  private static containerXml(): string {
    return '<?xml version="1.0" encoding="utf-8"?>\n'
      + '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">\n'
      + '  <rootfiles>\n'
      + '    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>\n'
      + '  </rootfiles>\n'
      + '</container>\n';
  }

  /** content.opf：EPUB 2.0 metadata（dc:title/creator/identifier/language）+ manifest + spine */
  private static contentOpf(book: Book, uuid: string, manifestItems: string[], spineRefs: string[]): string {
    return '<?xml version="1.0" encoding="utf-8"?>\n'
      + '<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="bookid" version="2.0">\n'
      + '  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf">\n'
      + '    <dc:title>' + BookExportService.escapeXml(book.name) + '</dc:title>\n'
      + '    <dc:creator opf:role="aut">' + BookExportService.escapeXml(book.getRealAuthor()) + '</dc:creator>\n'
      + '    <dc:identifier id="bookid">urn:uuid:' + uuid + '</dc:identifier>\n'
      + '    <dc:language>zh</dc:language>\n'
      + '  </metadata>\n'
      + '  <manifest>\n'
      + '    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>\n'
      + manifestItems.map((line: string): string => '    ' + line).join('\n') + '\n'
      + '  </manifest>\n'
      + '  <spine toc="ncx">\n'
      + spineRefs.map((line: string): string => '    ' + line).join('\n') + '\n'
      + '  </spine>\n'
      + '</package>\n';
  }

  /** toc.ncx：按章节平铺 navPoint（上游按卷嵌套的偏差已登记） */
  private static tocNcx(book: Book, uuid: string, navPoints: string[]): string {
    return '<?xml version="1.0" encoding="utf-8"?>\n'
      + '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">\n'
      + '  <head>\n'
      + '    <meta name="dtb:uid" content="urn:uuid:' + uuid + '"/>\n'
      + '    <meta name="dtb:depth" content="1"/>\n'
      + '    <meta name="dtb:totalPageCount" content="0"/>\n'
      + '    <meta name="dtb:maxPageNumber" content="0"/>\n'
      + '  </head>\n'
      + '  <docTitle><text>' + BookExportService.escapeXml(book.name) + '</text></docTitle>\n'
      + '  <navMap>\n'
      + navPoints.map((line: string): string => '    ' + line).join('\n') + '\n'
      + '  </navMap>\n'
      + '</ncx>\n';
  }

  private static navPoint(order: number, title: string, href: string): string {
    return '<navPoint id="np' + order + '" playOrder="' + order + '">'
      + '<navLabel><text>' + BookExportService.escapeXml(title) + '</text></navLabel>'
      + '<content src="' + href + '"/>'
      + '</navPoint>';
  }

  /** 章节页：XHTML 1.1 骨架 + 逐段 <p>（正文段来自 ContentProcessor，已是纯文本） */
  private static chapterXhtml(title: string, paragraphs: string[]): string {
    const body: string[] = [];
    for (const paragraph of paragraphs) {
      if (paragraph.trim().length === 0) {
        continue;
      }
      body.push('    <p>' + BookExportService.escapeXml(paragraph) + '</p>');
    }
    return '<?xml version="1.0" encoding="utf-8"?>\n'
      + '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.1//EN" "http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd">\n'
      + '<html xmlns="http://www.w3.org/1999/xhtml">\n'
      + '  <head><title>' + BookExportService.escapeXml(title) + '</title></head>\n'
      + '  <body>\n'
      + body.join('\n') + '\n'
      + '  </body>\n'
      + '</html>\n';
  }

  /** XML 五个保留字符转义（本端无现成 escapeXml，纯文本面；全局替换） */
  private static escapeXml(text: string): string {
    return text
      .replace(new RegExp('&', 'g'), '&amp;')
      .replace(new RegExp('<', 'g'), '&lt;')
      .replace(new RegExp('>', 'g'), '&gt;')
      .replace(new RegExp('"', 'g'), '&quot;')
      .replace(new RegExp('\'', 'g'), '&apos;');
  }

  /**
   * zlib 打包（MangaExportWriter.writeCbz 同一惯用法）：先落真实文件树，再对目录整体压缩，
   * 成功/失败都删临时目录；zip 只读进内存随即删除。等级用上游 Deflater 默认。
   */
  private async zipFiles(files: ExportFile[]): Promise<Uint8Array> {
    if (this.tempRoot.length === 0) {
      throw new Error('BookExportService.tempRoot 未注入（AppModule.init）');
    }
    const workDir: string = this.tempRoot + '/book_export_' + BookExportService.randomUuid();
    const zipPath: string = workDir + '.zip';
    try {
      fileIo.mkdirSync(workDir, true);
      const encoder: util.TextEncoder = new util.TextEncoder();
      for (const file of files) {
        const target: string = workDir + '/' + file.path;
        const slash: number = target.lastIndexOf('/');
        if (slash > 0) {
          fileIo.mkdirSync(target.substring(0, slash), true);
        }
        const out: fileIo.File = fileIo.openSync(target,
          fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
        try {
          fileIo.writeSync(out.fd, encoder.encodeInto(file.text));
        } finally {
          fileIo.closeSync(out);
        }
      }
      const options: zlib.Options = {
        level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION
      };
      await zlib.compressFile(workDir, zipPath, options);
      return BookExportService.readAllBytes(zipPath);
    } finally {
      FileUtils.delete(workDir, true);
      FileUtils.delete(zipPath, false);
    }
  }

  private static readAllBytes(path: string): Uint8Array {
    const stat: fileIo.Stat = fileIo.statSync(path);
    const file: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      const read: number = fileIo.readSync(file.fd, buffer);
      return new Uint8Array(buffer.slice(0, read));
    } finally {
      fileIo.closeSync(file);
    }
  }

  /**
   * txt 用 exportCharset（上游 Charset.forName(exportCharset)）。util.TextEncoder 只有 UTF-8：
   * 非 UTF-8（GBK 等）记日志后按 UTF-8 写出（失效范围登记：GBK 导出文件编码与上游不同）。
   */
  private static encodeText(text: string, charset: string): Uint8Array {
    if (charset !== 'UTF-8') {
      Logger.warn('BookExportService.encodeText 编码 ' + charset + ' 不受支持（util.TextEncoder 仅 UTF-8），按 UTF-8 写出');
    }
    const encoder: util.TextEncoder = new util.TextEncoder();
    return encoder.encodeInto(text);
  }

  private static pad5(value: number): string {
    let text: string = value.toString();
    while (text.length < 5) {
      text = '0' + text;
    }
    return text;
  }

  private static randomUuid(): string {
    let out: string = '';
    for (let i: number = 0; i < 32; i++) {
      out += Math.floor(Math.random() * 16).toString(16);
    }
    return out;
  }
}
