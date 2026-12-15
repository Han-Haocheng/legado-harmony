import { BookInfoBookUi } from '../BookInfoContract';

/**
 * DetailBookText —— 详情信息区块的展示文案真源（`detail/**`）。
 *
 * 下沉口径：这些派生原先写在 detail/DetailHead.ets 的私有方法里；底栏「书籍信息」标签也要用
 * 同一套派生（作者/书源/进度/简介/备注），若各自再写一份就是第二份实现（AGENTS.md §5.1 禁止）。
 * 故抽成本文件纯函数，DetailHead 与 ui/common/BookSheet 共用同一份。
 */

/** 作者展示值：空 →「佚名」（真源：DetailHead 原 authorText） */
export function detailAuthorText(book: BookInfoBookUi | null): string {
  if (book === null || book.author.length === 0) {
    return '佚名';
  }
  return book.author;
}

/** 书源展示值：本地书 =「本地书籍」，在线书 = originName（真源：DetailHead 原 sourceText） */
export function detailSourceText(book: BookInfoBookUi | null): string {
  if (book === null) {
    return '';
  }
  if (book.isLocal) {
    return '本地书籍';
  }
  return book.originName;
}

/** 进度展示值：「读到：+ 章节名」，空 = 不显示（真源：DetailHead 原 progressText） */
export function detailProgressText(book: BookInfoBookUi | null): string {
  if (book === null || book.durChapterTitle === null || book.durChapterTitle.length === 0) {
    return '';
  }
  return '读到：' + book.durChapterTitle;
}

/** 简介展示值：null → 空串（空串由 DetailInfoRow 回退 "--"） */
export function detailIntroText(book: BookInfoBookUi | null): string {
  if (book === null || book.intro === null) {
    return '';
  }
  return book.intro;
}

/** 备注展示值：null → 空串（空串由 DetailInfoRow 回退 "--"） */
export function detailRemarkText(book: BookInfoBookUi | null): string {
  if (book === null || book.remark === null) {
    return '';
  }
  return book.remark;
}
