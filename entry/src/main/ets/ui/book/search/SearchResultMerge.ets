/**
 * 结果合并 / 排序 / 分组：上游 SearchViewModel 里三块私有逻辑的纯函数化。
 *
 * 上游对应点：
 *  - mergeSearchResults（SearchViewModel.kt:1040-1063）：按 (name, author) 合并同书多源，
 *    被合并项的 origin 收进 SearchBook.origins（LinkedHashSet，首项是主源）；bookUrl 相同的
 *    异名项只把 origin 并进已有项、不新增结果。
 *  - sortedWithSearchPriority（:1071-1095）：精确命中书名/作者 > 分类命中 > 书名/作者包含 > 其它；
 *    前三档按 origins.size 降序（多源命中优先），其它档保持插入顺序。
 *  - SearchScreen 的分组（:462-500）：按 book.origin 分组，标题用 book.originName。
 */
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import { SearchResultItemUi, ShelfState, SourceSectionUi } from './SearchContract';
import { MatchMode } from '../../../domain/model/MatchMode';

/** (name, author) 合并键：上游 SearchResultKey 是 data class，用字符串键等价表达 */
export function resultKeyOf(book: SearchBook): string {
  return book.name + '\u0000' + book.author;
}

/**
 * 上游 mergeSearchResults 的等价实现：把一批新命中的书并进结果表。
 * results 按插入顺序保存（对应上游 LinkedHashMap），value 是 SearchResultItemUi。
 */
export function mergeSearchResults(results: Map<string, SearchResultItemUi>,
  bookUrlIndex: Map<string, string>, books: SearchBook[], sourceNameOf: (url: string) => string): void {
  for (const book of books) {
    const key: string = resultKeyOf(book);
    const existingUrlKey: string | undefined = bookUrlIndex.get(book.bookUrl);
    if (existingUrlKey !== undefined && existingUrlKey !== key) {
      const existing: SearchResultItemUi | undefined = results.get(existingUrlKey);
      if (existing !== undefined) {
        addOrigin(existing, book.origin, sourceNameOf(book.origin));
        continue;
      }
    }
    const current: SearchResultItemUi | undefined = results.get(key);
    if (current === undefined) {
      const item = new SearchResultItemUi(book, [book.origin], [sourceNameOf(book.origin)]);
      results.set(key, item);
      bookUrlIndex.set(book.bookUrl, key);
      continue;
    }
    addOrigin(current, book.origin, sourceNameOf(book.origin));
  }
}

function addOrigin(item: SearchResultItemUi, origin: string, originName: string): void {
  if (origin.length === 0) {
    return;
  }
  if (item.origins.indexOf(origin) >= 0) {
    return;
  }
  item.origins.push(origin);
  item.originNames.push(originName);
}

/** 上游 removeSearchResults(bookUrls)：按 bookUrl 从结果表里删 */
export function removeSearchResults(results: Map<string, SearchResultItemUi>,
  bookUrlIndex: Map<string, string>, bookUrls: string[]): void {
  for (const bookUrl of bookUrls) {
    const key: string | undefined = bookUrlIndex.get(bookUrl);
    if (key === undefined) {
      continue;
    }
    results.delete(key);
    bookUrlIndex.delete(bookUrl);
  }
}

function containsIgnoreCase(text: string, keyword: string): boolean {
  return text.toLowerCase().indexOf(keyword.toLowerCase()) >= 0;
}

function equalsIgnoreCase(text: string, keyword: string): boolean {
  return text.toLowerCase() === keyword.toLowerCase();
}

/** 上游 sortedWithSearchPriority */
export function sortedWithSearchPriority(items: SearchResultItemUi[], keyword: string,
  matchMode: number): SearchResultItemUi[] {
  const equalBooks: SearchResultItemUi[] = [];
  const tagsBooks: SearchResultItemUi[] = [];
  const containsBooks: SearchResultItemUi[] = [];
  const otherBooks: SearchResultItemUi[] = [];
  for (const item of items) {
    const book: SearchBook = item.book;
    if (equalsIgnoreCase(book.name, keyword) || equalsIgnoreCase(book.author, keyword)) {
      equalBooks.push(item);
    } else if (book.kind.length > 0 && containsIgnoreCase(book.kind, keyword)) {
      tagsBooks.push(item);
    } else if (containsIgnoreCase(book.name, keyword) || containsIgnoreCase(book.author, keyword)) {
      containsBooks.push(item);
    } else if (matchMode === MatchMode.DEFAULT) {
      otherBooks.push(item);
    }
  }
  const byOriginCount = (left: SearchResultItemUi, right: SearchResultItemUi): number => {
    return right.origins.length - left.origins.length;
  };
  equalBooks.sort(byOriginCount);
  tagsBooks.sort(byOriginCount);
  containsBooks.sort(byOriginCount);
  const out: SearchResultItemUi[] = [];
  for (const item of equalBooks) {
    out.push(item);
  }
  for (const item of tagsBooks) {
    out.push(item);
  }
  for (const item of containsBooks) {
    out.push(item);
  }
  for (const item of otherBooks) {
    out.push(item);
  }
  return out;
}

/**
 * 上游 SearchScreen 的按源分组：按 book.origin 分桶（首现顺序），标题取 book.originName，
 * 空则退回 origin（书源地址），再空给占位。
 */
export function groupBySource(items: SearchResultItemUi[], fallbackName: string): SourceSectionUi[] {
  const sections: SourceSectionUi[] = [];
  const index: Map<string, number> = new Map<string, number>();
  for (const item of items) {
    const origin: string = item.book.origin;
    const existing: number | undefined = index.get(origin);
    if (existing !== undefined) {
      sections[existing].items.push(item);
      continue;
    }
    let sourceName: string = item.book.originName.trim();
    if (sourceName.length === 0) {
      sourceName = origin.trim();
    }
    if (sourceName.length === 0) {
      sourceName = fallbackName;
    }
    index.set(origin, sections.length);
    sections.push(new SourceSectionUi(origin, sourceName, [item]));
  }
  return sections;
}

/** 上游 resolveBookShelfStateUseCase 的本批子集：按 bookUrl / 书名+作者 判定书架态 */
export function resolveShelfState(book: SearchBook, shelfUrls: Map<string, boolean>,
  shelfNameAuthors: Map<string, boolean>): number {
  if (shelfUrls.has(book.bookUrl)) {
    return ShelfState.IN_SHELF;
  }
  const key: string = book.name.trim().toLowerCase() + '\u0000' + book.author.trim().toLowerCase();
  if (shelfNameAuthors.has(key)) {
    return ShelfState.SAME_NAME_AUTHOR;
  }
  return ShelfState.NOT_IN_SHELF;
}

/** 给整批结果重算书架态（上游 withShelfState / toSearchResultItems） */
export function withShelfState(results: SearchResultItemUi[], shelfUrls: Map<string, boolean>,
  shelfNameAuthors: Map<string, boolean>): SearchResultItemUi[] {
  for (const item of results) {
    item.shelfState = resolveShelfState(item.book, shelfUrls, shelfNameAuthors);
  }
  return results;
}
