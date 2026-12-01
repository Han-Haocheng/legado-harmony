/**
 * 上游 domain/usecase/ResolveBookShelfStateUseCase.kt（36 行）的 1:1 落地。
 *
 * TODO(接入): 上游 domain/model/BookShelfState.kt（enum）未移植，这里用同文件静态常量表示，
 * 数值按上游声明顺序（IN_SHELF=0 / SAME_NAME_AUTHOR=1 / NOT_IN_SHELF=2）。
 * 另注意产品 ui/book/search/SearchContract.ets 里已有一份 ShelfState，数值口径不同
 * （NOT_IN_SHELF=0 / IN_SHELF=1 / SAME_NAME_AUTHOR=2）；两者合并时必须先统一数值，否则 UI 的比较会错位。
 */

/** 上游 `enum class BookShelfState` */
export class BookShelfState {
  static readonly IN_SHELF: number = 0;
  static readonly SAME_NAME_AUTHOR: number = 1;
  static readonly NOT_IN_SHELF: number = 2;
}

/** 上游 `data class BookShelfKey` */
export class BookShelfKey {
  name: string;
  author: string;
  url: string | null;

  constructor(name: string, author: string, url: string | null = null) {
    this.name = name;
    this.author = author;
    this.url = url;
  }
}

export class ResolveBookShelfStateUseCase {

  execute(name: string, author: string, url: string | null, shelf: Set<BookShelfKey>): number {
    // 同源同地址即视为已在书架（书名可能在书架里被改过，不能作为唯一依据）
    if (url !== null) {
      for (const key of shelf) {
        if (key.url === url) {
          return BookShelfState.IN_SHELF;
        }
      }
    }

    let exactMatch: boolean = false;
    let sameNameAuthor: boolean = false;
    for (const key of shelf) {
      if (key.name !== name || key.author !== author) {
        continue;
      }
      if (key.url === url) {
        exactMatch = true;
      } else {
        sameNameAuthor = true;
      }
    }
    if (exactMatch) {
      return BookShelfState.IN_SHELF;
    }
    if (sameNameAuthor) {
      return BookShelfState.SAME_NAME_AUTHOR;
    }
    return BookShelfState.NOT_IN_SHELF;
  }
}
