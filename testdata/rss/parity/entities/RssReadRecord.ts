/**
 * RssReadRecord — 上游 data/entities/RssReadRecord.kt（52 行）逐行复刻（字段名、顺序、默认值 + 全部方法体）。
 * Room 表 rssReadRecords；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 */
import { RssArticle } from './RssArticle.ts';
import { RssStar } from './RssStar.ts';

export class RssReadRecord {
  /** 主键：文章链接 */
  record: string = '';
  title: string | null = null;
  readTime: number | null = null;
  read: boolean = true;
  origin: string = '';
  sort: string = '';
  image: string | null = null;
  /** 类型 0 网页，1 图片，2 视频 */
  type: number = 0;
  /** 阅读进度 */
  durPos: number = 0;
  pubDate: string | null = null;

  /** 上游 toRssArticle()：把记录还原成列表文章（title 用空串兜底） */
  toRssArticle(): RssArticle {
    const article = new RssArticle();
    article.title = this.title === null ? '' : this.title;
    article.origin = this.origin;
    article.link = this.record;
    article.sort = this.sort;
    article.image = this.image;
    article.type = this.type;
    article.durPos = this.durPos;
    article.pubDate = this.pubDate;
    return article;
  }

  /** 上游 toStar()：把记录还原成收藏 */
  toStar(): RssStar {
    const star = new RssStar();
    star.title = this.title === null ? '' : this.title;
    star.origin = this.origin;
    star.link = this.record;
    star.sort = this.sort;
    star.image = this.image;
    star.type = this.type;
    star.durPos = this.durPos;
    star.pubDate = this.pubDate;
    return star;
  }
}
