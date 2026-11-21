/**
 * RssArticle — 上游 data/entities/RssArticle.kt（77 行）逐行复刻（字段名、顺序、默认值 + 全部方法体）。
 * Room 表 rssArticles；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游继承 BaseRssArticle 的 origin/link/variable 三个字段与方法，本端由 data/entities/BaseRssArticle.ets
 * 基类承载（同一套 RuleData 变量语义）；@delegate:Ignore 的 variableMap 懒解析在基类 ensureVariableMap()。
 */
import { BaseRssArticle } from './BaseRssArticle.ts';
import { RssReadRecord } from './RssReadRecord.ts';
import { RssStar } from './RssStar.ts';

export class RssArticle extends BaseRssArticle {
  /** 排序名（分类/搜索页签的名字） */
  sort: string = '';
  title: string = '';
  /** 列表内排序号：上游刷新时从 System.currentTimeMillis() 递减写入（越大越新） */
  order: number = 0;
  pubDate: string | null = null;
  description: string | null = null;
  content: string | null = null;
  image: string | null = null;
  group: string = '默认分组';
  read: boolean = false;
  /** 类型 0 网页，1 图片，2 视频 */
  type: number = 0;
  /** 阅读进度 */
  durPos: number = 0;

  /** 上游 hashCode(): link.hashCode()（用于 Set/Map 去重口径） */
  hashCode(): number {
    let hash: number = 0;
    for (let i = 0; i < this.link.length; i++) {
      hash = (hash * 31 + this.link.charCodeAt(i)) | 0;
    }
    return hash;
  }

  /** 上游 equals(): 同源 + 同链接 + 同排序名 才相等 */
  equals(other: RssArticle | null): boolean {
    if (other === null || other === undefined) {
      return false;
    }
    return this.origin === other.origin && this.link === other.link && this.sort === other.sort;
  }

  /** 上游 toStar()：收藏一份快照，starTime 取当前时间 */
  toStar(): RssStar {
    const star = new RssStar();
    star.origin = this.origin;
    star.sort = this.sort;
    star.title = this.title;
    star.starTime = Date.now();
    star.link = this.link;
    star.pubDate = this.pubDate;
    star.description = this.description;
    star.content = this.content;
    star.image = this.image;
    star.group = this.group;
    star.variable = this.variable;
    star.type = this.type;
    star.durPos = this.durPos;
    return star;
  }

  /** 上游 toRecord()：阅读记录，readTime 取当前时间 */
  toRecord(): RssReadRecord {
    const record = new RssReadRecord();
    record.origin = this.origin;
    record.sort = this.sort;
    record.title = this.title;
    record.readTime = Date.now();
    record.record = this.link;
    record.image = this.image;
    record.type = this.type;
    record.durPos = this.durPos;
    record.pubDate = this.pubDate;
    return record;
  }
}
