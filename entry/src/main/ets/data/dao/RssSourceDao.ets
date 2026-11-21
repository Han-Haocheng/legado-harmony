import { RssSource } from '../entities/RssSource';

/**
 * RssSourceDao 存储契约 —— 上游 data/dao/RssSourceDao.kt（22 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface RssSourceDao {
  /** 上游 Query：select * from rssSources where sourceUrl = :key；返回 RssSource? */
  getByKey(key: string): Promise<RssSource | null>;
  /** 上游 Query：select * from rssSources where sourceUrl in (:sourceUrls)；返回 List<RssSource> */
  getRssSources(sourceUrls: string[]): Promise<RssSource[]>;
  /** 上游 Query：SELECT * FROM rssSources order by customOrder；返回 Flow<List<RssSource>> */
  flowAll(): Promise<RssSource[]>;
  /** 上游 Query：SELECT * FROM rssSources where sourceName like '%' || :key || '%' or sourceUrl like '%' || :key || '%' or sourceGroup like '%' || :key || '%' or sourceComment like '%' || :key || '%' order by customOrder；返回 Flow<List<RssSource>> */
  flowSearch(key: string): Promise<RssSource[]>;
  /** 上游 Query：SELECT * FROM rssSources where (sourceGroup = :key or sourceGroup like :key || ',%' or sourceGroup like '%,' || :key or sourceGroup like '%,' || :key || ',%') order by customOrder；返回 Flow<List<RssSource>> */
  flowGroupSearch(key: string): Promise<RssSource[]>;
  /** 上游 Query：SELECT * FROM rssSources where enabled = 1 order by customOrder；返回 Flow<List<RssSource>> */
  flowEnabled(): Promise<RssSource[]>;
  /** 上游 Query：SELECT * FROM rssSources where enabled = 0 order by customOrder；返回 Flow<List<RssSource>> */
  flowDisabled(): Promise<RssSource[]>;
  /** 上游 Query：select * from rssSources where loginUrl is not null and loginUrl != ''；返回 Flow<List<RssSource>> */
  flowLogin(): Promise<RssSource[]>;
  /** 上游 Query：select * from rssSources where sourceGroup is null or sourceGroup = '' or sourceGroup like '%未分组%'；返回 Flow<List<RssSource>> */
  flowNoGroup(): Promise<RssSource[]>;
  /** 上游 Query：SELECT * FROM rssSources where enabled = 1 and (sourceName like '%' || :searchKey || '%' or sourceGroup like '%' || :searchKey || '%' or sourceUrl like '%' || :searchKey || '%' or sourceComment like '%' || :searchKey || '%') order by customOrder；返回 Flow<List<RssSource>> */
  flowEnabledSearch(searchKey: string): Promise<RssSource[]>;
  /** 上游 Query：SELECT * FROM rssSources where enabled = 1 and (sourceGroup = :searchKey or sourceGroup like :searchKey || ',%' or sourceGroup like '%,' || :searchKey or sourceGroup like '%,' || :searchKey || ',%') order by customOrder；返回 Flow<List<RssSource>> */
  flowEnabledByGroup(searchKey: string): Promise<RssSource[]>;
  /** 上游 Query：select distinct sourceGroup from rssSources where trim(sourceGroup) <> ''；返回 Flow<List<String>> */
  flowGroupsUnProcessed(): Promise<string[]>;
  /** 上游 Query：select distinct sourceGroup from rssSources where trim(sourceGroup) <> '' and enabled = 1；返回 Flow<List<String>> */
  flowEnabledGroupsUnProcessed(): Promise<string[]>;
  /** 上游 Insert；返回 Unit */
  insert(rssSource: RssSource): Promise<void>;
  /** 上游 Update；返回 Unit */
  update(rssSource: RssSource): Promise<void>;
  /** 上游 Delete；返回 Unit */
  delete(rssSource: RssSource): Promise<void>;
  /** 上游 Query：delete from rssSources where sourceUrl = :sourceUrl；返回 Unit */
  deleteByUrl(sourceUrl: string): Promise<void>;
  /** 上游 Query：delete from rssSources where sourceGroup like 'legado'；返回 Unit */
  deleteDefault(): Promise<void>;
  /** 上游 Query：select * from rssSources where sourceGroup like '%' || :group || '%'；返回 List<RssSource> */
  getByGroup(group: string): Promise<RssSource[]>;
  /** 上游 Query：select exists(select 1 from rssSources where sourceUrl = :key)；返回 Boolean */
  has(key: string): Promise<boolean>;
  /** 上游 Query：update rssSources set enabled = :enable where sourceUrl = :sourceUrl；返回 Unit */
  enable(sourceUrl: string, enable: boolean): Promise<void>;
  /** 上游 Query：UPDATE rssSources SET redirectPolicy = :redirectPolicy WHERE sourceUrl = :sourceUrl；返回 Unit */
  updateRedirectPolicy(sourceUrl: string, redirectPolicy: string): Promise<void>;
}
