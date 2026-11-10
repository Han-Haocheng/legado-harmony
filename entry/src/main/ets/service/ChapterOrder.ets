import { BookChapter } from '../data/entities/BookChapter';

/**
 * 章节序号口径：**可读章节序号**（卷不占号）。
 *
 * 上游 BookChapter.isVolume 语义：卷只是目录里的分组标题、本身没有正文，只有子章节可读。
 * 目录数组仍按真实下标排列（chapters[i].index === i），卷也占一行；但界面上的
 * 「第 N 章 / 共 M 章 / 进度 N/M / 目录行号」一律只数可读章节，否则同一本书在
 * 阅读页、书架、详情页、Web API 会显示不同的章号。
 *
 * 换算只在这里实现：消费方拿到整本目录后调 readableCount / readableIndexOf，
 * 不要各自扫 isVolume。书架这类只拿到书籍行、不想加载整本目录的场景，
 * 用 BookChapterDao.getChapterCacheInfoList 取「只含 index/isVolume 的目录骨架」再调本文件，
 * 口径与整本目录完全一致。
 */

/** 可读章节数（isVolume=false 的行数）；卷不计数，无卷目录等于目录长度 */
export function readableCount(chapters: BookChapter[]): number {
  let count: number = 0;
  for (let i: number = 0; i < chapters.length; i++) {
    if (!chapters[i].isVolume) {
      count++;
    }
  }
  return count;
}

/**
 * 真实目录下标 → 可读序号（0 基）。
 *
 * - 落在可读章节上：返回它前面可读章节的个数。无卷目录即它自己，展示时 +1 与旧行为逐字一致；
 * - 落在卷上（老数据的进度可能停在这里）：与阅读页打开书时的收敛同口径，先向卷内（向后）
 *   找第一个可读章节，遇上空卷再向前找；
 * - 下标超过末尾（脏数据）：按「读到末尾」收敛到最后一个可读章节；
 * - 下标为负、或整本目录没有可读章节：返回 -1，表示换算不出，展示方自行回退。
 */
export function readableIndexOf(chapters: BookChapter[], realIndex: number): number {
  if (chapters.length === 0 || realIndex < 0) {
    return -1;
  }
  const position: number = realIndex >= chapters.length ? chapters.length - 1 : realIndex;
  let target: number = -1;
  if (!chapters[position].isVolume) {
    target = position;
  } else {
    for (let i: number = position + 1; i < chapters.length; i++) {
      if (!chapters[i].isVolume) {
        target = i;
        break;
      }
    }
    if (target < 0) {
      for (let i: number = position - 1; i >= 0; i--) {
        if (!chapters[i].isVolume) {
          target = i;
          break;
        }
      }
    }
  }
  if (target < 0) {
    return -1;
  }
  let ordinal: number = 0;
  for (let i: number = 0; i < target; i++) {
    if (!chapters[i].isVolume) {
      ordinal++;
    }
  }
  return ordinal;
}
