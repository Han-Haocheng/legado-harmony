// 上游 app/src/main/java/io/legado/app/model/localBook/MobiFile.kt（351 行）1:1 转写（M-3 / #664）。
//
// 结构：上游 `class MobiFile(var book: Book)` + `companion object : BaseLocalBookParse`。
// ArkTS 没有 companion object：companion 静态面写成 MobiFile 的 static 方法（getChapterList / getContent /
// getImage / upBookInfo / format / clear），单例缓存字段 mFile 同为 static。
//
// 平台替身（B 档，登记见 cases/model-m3-localbook/README.md 与 PR 正文）：
//   1) ParcelFileDescriptor -> 本地文件路径 string。BookHelp.getBookPFD(book) -> LocalBook.getBookPFD(book)
//      （可空，文件不可读返回 null，落进上游 `?.let` 的 null 分支）；MobiReader.readMobi(path) 由 lib/mobi 承接。
//   2) BitmapFactory.decodeByteArray + Bitmap.compress(JPEG, 90, out) -> @kit.ImageKit
//      createImageSource → createPixelMap → ImagePacker.packToData(image/jpeg, 90) → FileUtils.writeBytes；
//      可证：封面字节解码/编码/落盘这条链的端到端调用与失败分支；失效：Android Bitmap 像素语义。
//   3) org.jsoup 的类式 API -> 本仓 lib/jsoup/Dom 的函数式 DOM（parseHtml / selectInDocument /
//      outerHtmlOf / textOf / attrOf；节点删除与删属性是本地 DOM 的 Record/children 改写）。
//      与 LocalBookSemanticHtml.ets 同一载体，不新造第二套解析器。
//   4) LocalBook.getCoverPath -> LocalBook.ets#getCoverPath（cacheRoot/covers/<md5Encode16>.jpg）。
//   5) 异常处理细节：readMobi 上游 runCatching{...}.getOrThrow() 会向上抛；本端记 error 日志后返回 null，
//      落进上游既有的 mobiBook == null 分支（intro = 书籍导入异常）。
//   6) 转写面缺口（登记在读本 README）：上游 getPresentation / presentationHtml 依赖未移植的
//      LocalBookSemanticHtml.inlineDocumentCssSemantics 与 feature/reader/platform/ReaderLocalPresentationResolver，
//      本批不转；普通正文链路（format / getContent 非 presentation 分支）完整转写。
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { Logger } from '../../utils/AppLog';
import { FileUtils } from '../../utils/FileUtils';
import { format as htmlFormat } from '../../utils/HtmlFormatter';
import { KF6Book } from '../../lib/mobi/KF6Book';
import { KF8Book } from '../../lib/mobi/KF8Book';
import { MobiBook } from '../../lib/mobi/MobiBook';
import { MobiReader } from '../../lib/mobi/MobiReader';
import { TOC } from '../../lib/mobi/entities/TOC';
import { KF6Section } from '../../lib/mobi/entities/KF6Section';
import { KF8Section } from '../../lib/mobi/entities/KF8Section';
import { KF8Pos } from '../../lib/mobi/entities/KF8Pos';
import { MobiMetadata } from '../../lib/mobi/entities/MobiMetadata';
import { LocalBook } from './LocalBook';
import { kotlinIsBlank, plainText, sanitizeImage } from './LocalBookSemanticHtml';
import {
  AnyNode,
  DocumentNode,
  attrOf,
  outerHtmlOf,
  parseHtml,
  selectInDocument,
  textOf,
} from '../../lib/jsoup/Dom';

const HIDDEN_SELECTOR: string = '[style*=display:none]';

/** jsoup Node.remove()：从父节点子列表摘掉并把 parent 置 null（本地 DOM 的等价改写） */
function removeNodes(nodes: AnyNode[]): void {
  for (let i = 0; i < nodes.length; i++) {
    const node: AnyNode = nodes[i];
    const parent: AnyNode | null = node.parent;
    if (parent !== null) {
      const idx: number = parent.children.indexOf(node);
      if (idx >= 0) {
        parent.children.splice(idx, 1);
      }
      node.parent = null;
    }
  }
}

/** jsoup Element.attr(key, value)：本地 DOM 写 attribs 的等价表达 */
function setAttrOf(node: AnyNode, key: string, value: string): void {
  node.attribs[key] = value;
}

/** jsoup Element.removeAttr(key)：重建 Record（ArkTS 不用 delete） */
function removeAttrOf(node: AnyNode, key: string): void {
  const next: Record<string, string> = {};
  const keys: string[] = Object.keys(node.attribs);
  for (let i = 0; i < keys.length; i++) {
    if (keys[i] !== key) {
      next[keys[i]] = node.attribs[keys[i]];
    }
  }
  node.attribs = next;
}

/** Kotlin String.substringAfter(delimiter)（未命中返回原串） */
function substringAfter(value: string, delimiter: string): string {
  const idx: number = value.indexOf(delimiter);
  return idx < 0 ? value : value.substring(idx + delimiter.length);
}

/** Kotlin String.toIntOrNull()（本仓口径：仅十进制有符号整数；越界返回 null） */
function toIntOrNull(value: string): number | null {
  if (!/^[+-]?[0-9]+$/.test(value)) {
    return null;
  }
  const n: number = Number(value);
  if (!Number.isFinite(n) || n > 2147483647 || n < -2147483648) {
    return null;
  }
  return n;
}

export class MobiFile {
  private static mFile: MobiFile | null = null;

  book: Book;
  /** 上游 fileDescriptor 的替身：本地路径 string（null = 未打开/不可读） */
  private fileDescriptor: string | null = null;
  private mobiBookField: MobiBook | null = null;

  constructor(book: Book) {
    this.book = book;
    this.upBookCover(true);
  }

  /** 上游 companion format(soup)：去掉 display:none 节点后走纯文本通道（decodeEntities = false） */
  static format(soup: DocumentNode): string {
    removeNodes(selectInDocument(soup, HIDDEN_SELECTOR));
    const channel: string = plainText(outerHtmlOf(soup), false);
    return kotlinIsBlank(channel) ? '' : channel;
  }

  private static getMFile(book: Book): MobiFile {
    if (MobiFile.mFile === null || MobiFile.mFile.book.bookUrl !== book.bookUrl) {
      MobiFile.mFile = new MobiFile(book);
      return MobiFile.mFile;
    }
    MobiFile.mFile.book = book;
    return MobiFile.mFile;
  }

  static getChapterList(book: Book): BookChapter[] {
    return MobiFile.getMFile(book).getChapterList();
  }

  static getContent(book: Book, chapter: BookChapter): string | null {
    return MobiFile.getMFile(book).getContent(chapter);
  }

  static getImage(book: Book, href: string): Promise<Uint8Array | null> {
    return Promise.resolve(MobiFile.getMFile(book).getImage(href));
  }

  static upBookInfo(book: Book): void {
    MobiFile.getMFile(book).upBookInfo();
  }

  static clear(): void {
    MobiFile.mFile = null;
  }

  /** 上游懒 getter mobiBook：field == null || fileDescriptor == null 就重读 */
  private get mobiBook(): MobiBook | null {
    if (this.mobiBookField === null || this.fileDescriptor === null) {
      this.mobiBookField = this.readMobi();
    }
    return this.mobiBookField;
  }

  private readMobi(): MobiBook | null {
    try {
      const pfd: string | null = LocalBook.getBookPFD(this.book);
      if (pfd === null) {
        return null;
      }
      this.fileDescriptor = pfd;
      return new MobiReader().readMobi(pfd);
    } catch (err) {
      Logger.error('读取Mobi文件失败\n' + (err as Error).message);
      return null;
    }
  }

  private getChapterList(): BookChapter[] {
    const book: MobiBook | null = this.mobiBook;
    if (book instanceof KF8Book) {
      return this.getChapterListKF8(book);
    }
    if (book instanceof KF6Book) {
      return this.getChapterListKF6(book);
    }
    throw new Error('impossible condition');
  }

  private getChapterListKF6(kF6Book: KF6Book): BookChapter[] {
    const chapterList: BookChapter[] = [];
    const toc: Array<TOC> | null = kF6Book.toc;

    if (!kF6Book.sectionIdMap.has(0)) {
      const section: KF6Section | null = kF6Book.sections.length > 0 ? kF6Book.sections[0] : null;
      if (section !== null) {
        const chapter: BookChapter = new BookChapter();
        const content: string = kF6Book.getSectionText(section);
        const soup: DocumentNode = parseHtml(content);
        const titleEls: AnyNode[] = selectInDocument(soup, 'title');
        const title: string = titleEls.length > 0 ? textOf(titleEls[0]) : '卷首';
        chapter.bookUrl = this.book.bookUrl;
        chapter.title = title;
        chapter.url = '0:' + section.href;
        chapterList.push(chapter);
      }
    }

    const append = (ref: TOC): void => {
      const chapter: BookChapter = new BookChapter();
      chapter.bookUrl = this.book.bookUrl;
      chapter.title = ref.label;
      chapter.url = chapterList.length.toString() + ':' + ref.href;
      chapter.isVolume = ref.subitems !== null;
      const lastChapter: BookChapter | null = chapterList.length > 0 ? chapterList[chapterList.length - 1] : null;
      if (lastChapter !== null && lastChapter.isVolume &&
        substringAfter(lastChapter.url, ':') === substringAfter(chapter.url, ':')) {
        lastChapter.url = 'skip:' + lastChapter.url;
      }
      if (lastChapter !== null) {
        lastChapter.putVariable('nextUrl', chapter.url);
      }
      chapterList.push(chapter);
      if (ref.subitems !== null) {
        for (let i = 0; i < ref.subitems.length; i++) {
          append(ref.subitems[i]);
        }
      }
    };
    if (toc !== null) {
      for (let i = 0; i < toc.length; i++) {
        append(toc[i]);
      }
    }
    return chapterList;
  }

  private getChapterListKF8(kf8Book: KF8Book): BookChapter[] {
    const chapterList: BookChapter[] = [];
    const toc: Array<TOC> | null = kf8Book.toc;

    if (!kf8Book.sectionIdMap.has(0)) {
      let section: KF8Section | null = null;
      for (let i = 0; i < kf8Book.sections.length; i++) {
        if (kf8Book.sections[i].href.length > 0) {
          section = kf8Book.sections[i];
          break;
        }
      }
      if (section !== null) {
        const chapter: BookChapter = new BookChapter();
        const content: string = kf8Book.getSectionText(section);
        const soup: DocumentNode = parseHtml(content);
        const titleEls: AnyNode[] = selectInDocument(soup, 'title');
        const title: string = titleEls.length > 0 ? textOf(titleEls[0]) : '卷首';
        chapter.bookUrl = this.book.bookUrl;
        chapter.title = title;
        chapter.url = '0:' + section.href;
        chapterList.push(chapter);
      }
    }

    const append = (ref: TOC): void => {
      const chapter: BookChapter = new BookChapter();
      chapter.bookUrl = this.book.bookUrl;
      chapter.title = ref.label;
      chapter.url = chapterList.length.toString() + ':' + ref.href;
      chapter.isVolume = ref.subitems !== null;
      const lastChapter: BookChapter | null = chapterList.length > 0 ? chapterList[chapterList.length - 1] : null;
      if (lastChapter !== null && lastChapter.isVolume &&
        substringAfter(lastChapter.url, ':') === substringAfter(chapter.url, ':')) {
        lastChapter.url = 'skip:' + lastChapter.url;
      }
      if (lastChapter !== null) {
        lastChapter.putVariable('nextUrl', chapter.url);
      }
      chapterList.push(chapter);
      if (ref.subitems !== null) {
        for (let i = 0; i < ref.subitems.length; i++) {
          append(ref.subitems[i]);
        }
      }
    };
    if (toc !== null) {
      for (let i = 0; i < toc.length; i++) {
        append(toc[i]);
      }
    }
    return chapterList;
  }

  private getContent(chapter: BookChapter): string | null {
    const book: MobiBook | null = this.mobiBook;
    if (book instanceof KF8Book) {
      return this.getContentKF8(book, chapter);
    }
    if (book instanceof KF6Book) {
      return this.getContentKF6(book, chapter);
    }
    throw new Error('impossible condition');
  }

  private getContentKF6(kf6Book: KF6Book, chapter: BookChapter): string | null {
    if (chapter.isVolume && chapter.url.startsWith('skip:')) {
      return '';
    }
    let section: KF6Section | null = kf6Book.getSectionByHref(chapter.url);
    if (section === null) {
      return null;
    }
    const nextSectionHref: string = chapter.getVariable('nextUrl');

    let sb: string = kf6Book.getSectionText(section);
    while (true) {
      const next: KF6Section | null = section.next;
      if (next === null) {
        break;
      }
      section = next;
      if (section.href === nextSectionHref) {
        break;
      }
      if (kf6Book.sectionIdMap.has(section.index)) {
        break;
      }
      sb += kf6Book.getSectionText(section);
    }

    const soup: DocumentNode = parseHtml(sb);
    removeNodes(selectInDocument(soup, 'title'));
    removeNodes(selectInDocument(soup, HIDDEN_SELECTOR));
    const imgs: AnyNode[] = selectInDocument(soup, 'img[recindex]');
    for (let i = 0; i < imgs.length; i++) {
      const img: AnyNode = imgs[i];
      const recindex: string = attrOf(img, 'recindex');
      removeAttrOf(img, 'recindex');
      setAttrOf(img, 'src', 'recindex:' + recindex);
      sanitizeImage(img, false);
    }
    const links: AnyNode[] = selectInDocument(soup, 'a[filepos]');
    for (let i = 0; i < links.length; i++) {
      const link: AnyNode = links[i];
      const filepos: number | null = toIntOrNull(attrOf(link, 'filepos').trim());
      if (filepos !== null && kotlinIsBlank(attrOf(link, 'href'))) {
        setAttrOf(link, 'href', 'filepos:' + filepos.toString().padStart(10, '0'));
      }
      removeAttrOf(link, 'filepos');
    }
    return MobiFile.format(soup);
  }

  private getContentKF8(kf8Book: KF8Book, chapter: BookChapter): string | null {
    if (chapter.isVolume && chapter.url.startsWith('skip:')) {
      return '';
    }
    let section: KF8Section | null = kf8Book.getSectionByHref(chapter.url);
    if (section === null) {
      return null;
    }
    const nextSectionHref: string = chapter.getVariable('nextUrl');
    const nextPos: KF8Pos | null = kf8Book.parsePosURI(nextSectionHref);

    let sb: string = kf8Book.getTextByHref(chapter.url, nextSectionHref);
    while (true) {
      if (nextPos !== null) {
        let hit: boolean = false;
        for (let i = 0; i < section.frags.length; i++) {
          if (section.frags[i].index === nextPos.fid) {
            hit = true;
            break;
          }
        }
        if (hit) {
          break;
        }
      }
      const next: KF8Section | null = section.next;
      if (next === null) {
        break;
      }
      section = next;
      if (!section.linear) {
        continue;
      }
      if (section.href === nextSectionHref) {
        break;
      }
      if (kf8Book.sectionIdMap.has(section.index)) {
        break;
      }
      sb += kf8Book.getSectionText(section);
    }

    const soup: DocumentNode = parseHtml(sb);
    removeNodes(selectInDocument(soup, 'title'));
    removeNodes(selectInDocument(soup, HIDDEN_SELECTOR));
    const imgs: AnyNode[] = selectInDocument(soup, 'img[recindex]');
    for (let i = 0; i < imgs.length; i++) {
      const img: AnyNode = imgs[i];
      const recindex: string = attrOf(img, 'recindex');
      removeAttrOf(img, 'recindex');
      setAttrOf(img, 'src', 'recindex:' + recindex);
      sanitizeImage(img, false);
    }
    return MobiFile.format(soup);
  }

  private getImage(href: string): Uint8Array | null {
    const book: MobiBook | null = this.mobiBook;
    if (book instanceof KF8Book) {
      return this.getImageKF8(book, href);
    }
    if (book instanceof KF6Book) {
      return this.getImageKF6(book, href);
    }
    throw new Error('impossible condition');
  }

  private getImageKF6(kf6Book: KF6Book, href: string): Uint8Array | null {
    return kf6Book.getResourceByHref(href);
  }

  private getImageKF8(kf8Book: KF8Book, href: string): Uint8Array | null {
    return kf8Book.getResourceByHref(href);
  }

  /** 封面字节解码 → JPEG 90 重编码（上游 BitmapFactory.decodeByteArray + Bitmap.compress 的替身） */
  private static async encodeCoverJpeg(bytes: Uint8Array): Promise<Uint8Array | null> {
    try {
      const buffer: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset,
        bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      const source: image.ImageSource = image.createImageSource(buffer);
      const pixelMap: image.PixelMap = await source.createPixelMap();
      const packer: image.ImagePacker = image.createImagePacker();
      const option: image.PackingOption = { format: 'image/jpeg', quality: 90 };
      const packed: ArrayBuffer = await packer.packToData(pixelMap, option);
      return new Uint8Array(packed);
    } catch (err) {
      Logger.warn('MOBI 封面编码失败: ' + (err as Error).message);
      return null;
    }
  }

  private async upBookCover(fastCheck: boolean = false): Promise<void> {
    try {
      const mobi: MobiBook | null = this.mobiBook;
      if (mobi === null) {
        return;
      }
      if (this.book.coverUrl === null || this.book.coverUrl.length === 0) {
        this.book.coverUrl = LocalBook.getCoverPath(this.book);
      }
      const coverUrl: string | null = this.book.coverUrl;
      if (fastCheck && coverUrl !== null && coverUrl.length > 0 && fileIo.accessSync(coverUrl)) {
        return;
      }
      const bytes: Uint8Array | null = mobi.getCover();
      if (bytes !== null && coverUrl !== null && coverUrl.length > 0) {
        const jpeg: Uint8Array | null = await MobiFile.encodeCoverJpeg(bytes);
        if (jpeg !== null) {
          FileUtils.writeBytes(coverUrl, jpeg);
        }
      }
    } catch (err) {
      Logger.warn('加载书籍封面失败\n' + (err as Error).message);
    }
  }

  private upBookInfo(): void {
    const mobi: MobiBook | null = this.mobiBook;
    if (mobi === null) {
      MobiFile.mFile = null;
      this.book.intro = '书籍导入异常';
    } else {
      this.upBookCover();
      const metadata: MobiMetadata = mobi.metadata;
      this.book.name = metadata.title;
      if (this.book.name.length === 0) {
        this.book.name = this.book.originName.replace(/\.(mobi|azw3)$/i, '');
      }
      if (metadata.author.length > 0) {
        this.book.author = metadata.author[0];
      }
      if (!kotlinIsBlank(metadata.description)) {
        this.book.intro = htmlFormat(metadata.description);
      }
    }
  }
}
