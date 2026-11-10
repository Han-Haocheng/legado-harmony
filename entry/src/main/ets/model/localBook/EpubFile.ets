// 上游 app/src/main/java/io/legado/app/model/localBook/EpubFile.kt 的目录算法切片（TS 逐行转写）：
//   getChapterList()   上游 294-343
//   parseFirstPage()   上游 345-391
//   parseMenu()        上游 393-427
//
// 语言层差异（都在 README §3 列过，语义不变）：
//   x.resource                 -> x.getResource()（TitledResourceReference 的 setTitle 副作用）
//   title!!                    -> must(title, "title")（null 时抛错，等价 NPE）
//   String(data, mCharset)     -> Charsets.decode(data, mCharset)（mCharset 恒 UTF-8）
//   lastOrNull()/firstOrNull{} -> 本类私有静态 helper（Kotlin stdlib 无 TS 等价物）
//   path.joinToString("/")     -> path.join("/")
//   children.orEmpty()         -> children === null ? new Array() : children
//   try/catch IOException      -> 去掉（shim 的 Resource.data 不抛 IO 异常）
//   epubBook?.let { }          -> 局部变量 + if (eBook !== null)
//   [i] 取 Elements            -> elements.get(i)

// 集成差异（相对 .refs/epub-toc-case/ets/EpubFile.ets，算法体逐行未改）：
//   Models.ets 的最小实体集换成鸿蒙端真实模型 data/entities/Book.ets、data/entities/BookChapter.ets；
//   BookChapter 没有位置参数构造器，改为按上游求值顺序逐字段赋值（getResource 的 setTitle 副作用顺序不变）。
import { Book } from "../../data/entities/Book";
import { BookChapter } from "../../data/entities/BookChapter";
import { EpubBook, Resource, TOCReference } from "../../lib/epublib/Epublib";
import { SpineReference } from "../../lib/epublib/Epublib";
import { Elements, Jsoup } from "../../lib/jsoup/JsoupShim";
import { Charsets, must, Strings, TextUtils } from "../../lib/jsoup/Utils";

export class EpubFile {
  book: Book;
  private epubBook: EpubBook | null;
  private mCharset: string;
  private durIndex: number;

  constructor(book: Book, epubBook: EpubBook | null) {
    this.book = book;
    this.epubBook = epubBook;
    this.mCharset = "utf-8";
    this.durIndex = 0;
  }

  getChapterList(): Array<BookChapter> {
    const chapterList: Array<BookChapter> = new Array<BookChapter>();
    const eBook: EpubBook | null = this.epubBook;
    if (eBook !== null) {
      const refs: Array<TOCReference> | null = eBook.getTableOfContents().getTocReferences();
      if (refs === null || refs.length === 0) {
        const spineReferences: Array<SpineReference> = eBook.getSpine().getSpineReferences();
        let i: number = 0;
        const size: number = spineReferences.length;
        while (i < size) {
          const resource: Resource = must(spineReferences[i].getResource(), "spine resource");
          let title: string | null = resource.title;
          if (TextUtils.isEmpty(title)) {
            const doc = Jsoup.parse(Charsets.decode(resource.data, this.mCharset));
            const elements: Elements = doc.getElementsByTag("title");
            if (elements.isNotEmpty()) {
              title = elements.get(0).text();
            }
          }
          const chapter: BookChapter = new BookChapter();
          chapter.index = i;
          chapter.bookUrl = this.book.bookUrl;
          chapter.url = resource.href;
          if (i === 0 && must(title, "title").length === 0) {
            chapter.title = "封面";
          } else {
            chapter.title = must(title, "title");
          }
          const last: BookChapter | null = EpubFile.lastOrNull(chapterList);
          if (last !== null) {
            last.putVariable("nextUrl", chapter.url);
          }
          chapterList.push(chapter);
          i++;
        }
      } else {
        this.parseFirstPage(chapterList, refs);
        const emptyPath: Array<number> = new Array<number>();
        this.parseMenu(chapterList, refs, 0, emptyPath);
        for (let index: number = 0; index < chapterList.length; index++) {
          chapterList[index].index = index;
        }
      }
    }
    return chapterList;
  }

  /*获取书籍起始页内容。部分书籍第一章之前存在封面，引言，扉页等内容*/
  private parseFirstPage(chapterList: Array<BookChapter>, refs: Array<TOCReference> | null): void {
    const eBook: EpubBook | null = this.epubBook;
    const contents: Array<Resource> | null = eBook === null ? null : eBook.getContents();
    if (eBook === null || contents === null || refs === null) {
      return;
    }
    const firstRef: TOCReference | null = EpubFile.firstRefWithResource(refs);
    if (firstRef === null) {
      return;
    }
    let i: number = 0;
    this.durIndex = 0;
    while (i < contents.length) {
      const content: Resource = contents[i];
      if (must(content.mediaType, "mediaType").toString().indexOf("htm") < 0) {
        i++;
        continue;
      }
      // 检索到第一章 href 停止：completeHref 可能有 fragment(#id)，必须去除
      if (Strings.substringBeforeLast(firstRef.getCompleteHref(), "#") === content.href) {
        break;
      }
      const chapter: BookChapter = new BookChapter();
      let title: string | null = content.title;
      if (TextUtils.isEmpty(title)) {
        const resource: Resource = must(eBook.getResources().getByHref(content.href), "getByHref");
        const elements: Elements = Jsoup.parse(Charsets.decode(resource.data, this.mCharset))
          .getElementsByTag("title");
        if (elements.isNotEmpty() && Strings.isKotlinNotBlank(elements.get(0).text())) {
          title = elements.get(0).text();
        } else {
          title = "--卷首--";
        }
      }
      chapter.bookUrl = this.book.bookUrl;
      chapter.title = must(title, "title");
      chapter.url = content.href;
      chapter.startFragmentId =
        Strings.substringAfter(content.href, "#") === content.href
          ? null
          : Strings.substringAfter(content.href, "#");

      const lastForFragment: BookChapter | null = EpubFile.lastOrNull(chapterList);
      if (lastForFragment !== null) {
        lastForFragment.endFragmentId = chapter.startFragmentId;
      }
      const lastForNextUrl: BookChapter | null = EpubFile.lastOrNull(chapterList);
      if (lastForNextUrl !== null) {
        lastForNextUrl.putVariable("nextUrl", chapter.url);
      }
      chapterList.push(chapter);
      this.durIndex++;
      i++;
    }
  }

  private parseMenu(
    chapterList: Array<BookChapter>,
    refs: Array<TOCReference> | null,
    level: number,
    parentPath: Array<number>,
  ): void {
    let list: Array<TOCReference> = new Array<TOCReference>();
    if (refs !== null) {
      list = refs;
    }
    for (let refIndex: number = 0; refIndex < list.length; refIndex++) {
      const ref: TOCReference = list[refIndex];
      const children: Array<TOCReference> = TOCReference.childrenOrEmpty(ref);
      const path: Array<number> = parentPath.concat([refIndex]);
      // 上游 new BookChapter(bookUrl, title, isVolume, tocLevel, url, startFragmentId)：
      // 逐字段赋值的求值顺序与位置参数一致（isVolume 先于 url 触发 getResource() 的 setTitle 副作用）。
      const chapter: BookChapter = new BookChapter();
      chapter.bookUrl = this.book.bookUrl;
      chapter.title = must(ref.title, "ref.title");
      chapter.isVolume = children.length > 0 || ref.getResource() === null;
      chapter.tocLevel = level;
      chapter.url = ref.getResource() !== null ? ref.getCompleteHref() : "epub-toc://" + path.join("/");
      chapter.startFragmentId = ref.fragmentId;
      if (ref.getResource() === null) {
        chapter.putVariable("epubTocContainer", "true");
      } else {
        const last: BookChapter | null = EpubFile.lastRealChapter(chapterList);
        if (last !== null) {
          last.endFragmentId = chapter.startFragmentId;
          last.putVariable("nextUrl", chapter.url);
        }
      }
      chapterList.push(chapter);
      this.durIndex++;

      if (children.length > 0) {
        this.parseMenu(chapterList, children, level + 1, path);
      }
    }
  }

  /** Kotlin chapterList.lastOrNull() */
  private static lastOrNull(list: Array<BookChapter>): BookChapter | null {
    return list.length === 0 ? null : list[list.length - 1];
  }

  /** Kotlin chapterList.lastOrNull { !it.url.startsWith("epub-toc://") } */
  private static lastRealChapter(list: Array<BookChapter>): BookChapter | null {
    for (let i: number = list.length - 1; i >= 0; i--) {
      if (list[i].url.indexOf("epub-toc://") !== 0) {
        return list[i];
      }
    }
    return null;
  }

  /** Kotlin refs.firstOrNull { it.getResource() != null } */
  private static firstRefWithResource(refs: Array<TOCReference>): TOCReference | null {
    for (let i: number = 0; i < refs.length; i++) {
      if (refs[i].getResource() !== null) {
        return refs[i];
      }
    }
    return null;
  }
}
