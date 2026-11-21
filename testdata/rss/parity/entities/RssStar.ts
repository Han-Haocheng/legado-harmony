/**
 * RssStar — 上游 data/entities/RssStar.kt（69 行）逐行复刻（字段名、顺序、默认值 + 全部方法体）。
 * Room 表 rssStars；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游继承 BaseRssArticle 的 origin/link/variable 三个字段与方法，本端由同一基类承载。
 */
import { BaseRssArticle } from './BaseRssArticle.ts';
import { RssArticle } from './RssArticle.ts';
import { RssReadRecord } from './RssReadRecord.ts';

export class RssStar extends BaseRssArticle {
  sort: string = '';
  title: string = '';
  /** 收藏时间（毫秒） */
  starTime: number = 0;
  pubDate: string | null = null;
  description: string | null = null;
  content: string | null = null;
  image: string | null = null;
  group: string = '默认分组';
  /** 类型 0 网页，1 图片，2 视频 */
  type: number = 0;
  /** 阅读进度 */
  durPos: number = 0;

  /** 上游 toRssArticle()：取消收藏时还原成列表文章（不带 starTime） */
  toRssArticle(): RssArticle {
    const article = new RssArticle();
    article.origin = this.origin;
    article.sort = this.sort;
    article.title = this.title;
    article.link = this.link;
    article.pubDate = this.pubDate;
    article.description = this.description;
    article.content = this.content;
    article.image = this.image;
    article.group = this.group;
    article.variable = this.variable;
    article.type = this.type;
    article.durPos = this.durPos;
    return article;
  }

  /** 上游 toRecord()：打开收藏时写阅读记录，readTime 取当前时间 */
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
