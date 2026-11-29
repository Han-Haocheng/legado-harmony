// plan: EPUB 书信息同步子集的 1:1 转写
// 上游：io.legado.app.model.localBook.EpubFile.upBookInfo()（EpubFile.kt:266-292，27 行）
//       io.legado.app.utils.isXml（StringExtensions.kt:69-73，5 行）
//       me.ag2s.epublib.epub.PackageDocumentMetadataReader.{createAuthor:180-196, readAuthors:145-178}
//       me.ag2s.epublib.epub.DOMUtil.getTextChildrenContent:161-177（返回前 trim）
//       me.ag2s.epublib.domain.{Metadata.getFirstTitle,Author.toString}
//       me.ag2s.epublib.util.StringUtil.{isBlank,isNotBlank}
// 未转写在 README「转写面（重要）」逐条登记；本文件不静默兜底，缺的能力直接抛出。

// [转写] me.ag2s.epublib.util.StringUtil.isBlank（StringUtil.java:70-80）
// 空白口径是 Character.isWhitespace，不是 String.trim()：0x00A0 / 0x2007 / 0x202F 不算空白。
export function isWhitespaceChar(code: number): boolean {
  if (code === 0x20 || code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d) return true;
  if (code >= 0x1c && code <= 0x1f) return true;
  if (code === 0x1680) return true;
  if (code >= 0x2000 && code <= 0x2006) return true;
  if (code >= 0x2008 && code <= 0x200a) return true;
  if (code === 0x2028 || code === 0x2029 || code === 0x205f || code === 0x3000) return true;
  return false;
}

export function isBlank(text: string | null): boolean {
  if (text === null || text.length === 0) return true;
  for (let i = 0; i < text.length; i++) {
    if (!isWhitespaceChar(text.charCodeAt(i))) return false;
  }
  return true;
}

// [转写] me.ag2s.epublib.util.StringUtil.isNotBlank（StringUtil.java:61-63）
export function isNotBlank(text: string | null): boolean {
  return !isBlank(text);
}

// [转写] me.ag2s.epublib.domain.Author（Author.java:21-51）
// Author(String singleName) → this("", singleName)；Author(String firstname, String lastname) 直接赋值。
// toString() = lastname + ", " + firstname —— 单字段作者会带出尾部 ", "，由 upBookInfo 的正则吃掉。
export class Author {
  firstname: string;
  lastname: string;

  constructor(firstname: string, lastname?: string) {
    if (lastname === undefined) {
      this.firstname = "";
      this.lastname = firstname;
    } else {
      this.firstname = firstname;
      this.lastname = lastname;
    }
  }

  toString(): string {
    return this.lastname + ", " + this.firstname;
  }
}

// [转写] java.lang.String.trim()：只剥 <= 0x20 的字符，不是 Character.isWhitespace，
// 所以 U+3000 全角空格 trim 不掉（与 JavaScript 的 trim() 口径不同，别换成 str.trim()）。
export function javaTrim(text: string): string {
  let start: number = 0;
  let end: number = text.length;
  while (start < end && text.charCodeAt(start) <= 0x20) start += 1;
  while (end > start && text.charCodeAt(end - 1) <= 0x20) end -= 1;
  return text.substring(start, end);
}

// [转写] PackageDocumentMetadataReader.createAuthor（PackageDocumentMetadataReader.java:180-196）
//   180 authorString = DOMUtil.getTextChildrenContent(authorElement)   ← 已 trim，见 javaTrim
//   181 if (StringUtil.isBlank(authorString)) return null
//   185 spacePos = authorString.lastIndexOf(' ')，只在**最后一个**空格处切：< 0 走单名字构造，
//       否则 first = 空格前、last = 空格后；"J. K. Rowling" 因此得 "J. K." / "Rowling"。
//   196 result.setRole(...) 不转写：relator 只影响 getRelator()，不进 toString()，也不进 book.author。
export function createAuthor(text: string): Author | null {
  if (isBlank(text)) return null;
  const spacePos: number = text.lastIndexOf(" ");
  if (spacePos < 0) return new Author(text);
  return new Author(text.substring(0, spacePos), text.substring(spacePos + 1));
}

// [转写] PackageDocumentMetadataReader.readAuthors（PackageDocumentMetadataReader.java:145-178）
// 循环取 dc:creator（→ readCreators，:137-139）逐个造 Author，只有 null 才跳过 —— 即唯一的过滤点
// 是 createAuthor 里的 isBlank。空串/全空白作者不进 authors，upBookInfo 的 length > 0 判定随之不成立。
export function readCreators(creatorTexts: Array<string>): Array<Author> {
  const result: Array<Author> = [];
  for (const text of creatorTexts) {
    const author: Author | null = createAuthor(javaTrim(text));
    if (author !== null) result.push(author);
  }
  return result;
}

// [转写] me.ag2s.epublib.domain.Metadata.getFirstTitle()（Metadata.java:138-148）
// 返回**原始**字符串（不 trim）；全部空白时返回 ""。
export class Metadata {
  titles: Array<string> = [];
  authors: Array<Author> = [];
  descriptions: Array<string> = [];

  get firstTitle(): string {
    if (this.titles === null || this.titles.length === 0) return "";
    for (const title of this.titles) {
      if (isNotBlank(title)) return title;
    }
    return "";
  }
}

// [转写] me.ag2s.epublib.domain.EpubBook（EpubBook.java:43-57）—— 只转 metadata 字段
export class EpubBook {
  metadata: Metadata = new Metadata();
}

// [case-glue] 边界替身：上游 Book 是 Room 实体，本切片只用五个字段
export class Book {
  bookUrl: string = "";
  name: string = "";
  originName: string = "";
  author: string = "";
  intro: string | null = null;
}

// [未转写] 上游 Jsoup.parse(html).text()（jsoup 归一化 HTML 再取文本）。
// XML 简介分支不在转写面内（README「转写面（重要）」第 4 条）；这里显式抛出，
// 绝不返回近似值 —— 误入即红，不会假绿。
export function jsoupParseText(html: string): string {
  throw new Error("未转写：XML 简介分支需要 jsoup，html=" + html);
}

// [转写] io.legado.app.utils.isXml（StringExtensions.kt:69-73）
export function isXml(text: string | null): boolean {
  if (text === null) return false;
  const str: string = text.trim();
  return str.startsWith("<") && str.endsWith(">");
}

/**
 * [转写] EpubFile.upBookInfo()（EpubFile.kt:266-292）逐行对应：
 *   266 private fun upBookInfo() {
 *   267   if (epubBook == null) { eFile = null; book.intro = "书籍导入异常" }
 *   271   else { upBookCover(); metadata = epubBook!!.metadata; book.name = metadata.firstTitle
 *   274     if (book.name.isEmpty()) book.name = book.originName.replace(".epub", "")
 *   278     if (metadata.authors.isNotEmpty()) book.author = authors[0].toString().替换("^, |, $")
 *   283     if (metadata.descriptions.isNotEmpty()) intro = desc.isXml() ? Jsoup.parse(desc).text() : desc }
 */
export class EpubFile {
  book: Book;
  epubBook: EpubBook | null = null;
  coverCalls: number = 0;
  static eFile: EpubFile | null = null;

  constructor(book: Book) {
    this.book = book;
  }

  // [case-glue] 上游 upBookCover(fastCheck)（EpubFile.kt:242-264）走 BitmapFactory / FileOutputStream，
  // 属前端面，不在转写面内；只记调用次数。
  private upBookCover(): void {
    this.coverCalls += 1;
  }

  upBookInfo(): void {
    if (this.epubBook === null) {
      EpubFile.eFile = null;
      this.book.intro = "书籍导入异常";
    } else {
      this.upBookCover();
      const metadata: Metadata = this.epubBook.metadata;
      this.book.name = metadata.firstTitle;
      if (this.book.name.length === 0) {
        // Kotlin String.replace(CharSequence, CharSequence) 是**全部**替换；JS 的 replace(string) 只换首处，故用 replaceAll。
        this.book.name = this.book.originName.replaceAll(".epub", "");
      }
      if (metadata.authors.length > 0) {
        // Kotlin Regex("^, |, $") 全局替换：只吃行首或行尾那一个 ", "，中间的 ", " 不动。
        const author: string = metadata.authors[0].toString().replace(/^, |, $/g, "");
        this.book.author = author;
      }
      if (metadata.descriptions.length > 0) {
        const desc: string = metadata.descriptions[0];
        this.book.intro = isXml(desc) ? jsoupParseText(desc) : desc;
      }
    }
  }
}
