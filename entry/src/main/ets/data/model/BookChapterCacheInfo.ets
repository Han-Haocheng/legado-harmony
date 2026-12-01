/**
 * BookChapterCacheInfo —— 上游 data/model/BookChapterCacheInfo.kt（8 行）逐项复刻。
 *
 *   data class BookChapterCacheInfo(
 *       val url: String, val title: String, val isVolume: Boolean, val index: Int)
 *
 * 形状差异：ArkTS 没有 data class，字段以可变字段声明 + clone() 提供等价拷贝
 * （与产品其它 entity/model 的写法一致；上游四个字段全是 val，本端不改写它们）。
 * 来源 SQL 同上游 data/dao/BookChapterDao.kt:25 的
 * "select url, title, isVolume, `index` from chapters where bookUrl = :bookUrl order by `index`"。
 */
export class BookChapterCacheInfo {
  /** 上游 val url: String */
  url: string = '';
  /** 上游 val title: String */
  title: string = '';
  /** 上游 val isVolume: Boolean —— 该条目是卷（分卷标题）还是章 */
  isVolume: boolean = false;
  /** 上游 val index: Int —— 在目录里的下标 */
  index: number = 0;

  constructor(url: string = '', title: string = '', isVolume: boolean = false, index: number = 0) {
    this.url = url;
    this.title = title;
    this.isVolume = isVolume;
    this.index = index;
  }

  /** 上游 data class copy() */
  clone(): BookChapterCacheInfo {
    return new BookChapterCacheInfo(this.url, this.title, this.isVolume, this.index);
  }
}
