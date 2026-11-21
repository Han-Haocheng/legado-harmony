import { relationalStore } from '@kit.ArkData';
import { RssSource } from './entities/RssSource';
import { RssSourceDao } from './dao/RssSourceDao';

/**
 * RssSourceDao 的 RDB 实现 —— 上游 data/dao/RssSourceDao.kt 的 22 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 *
 * 上游重载 → 本端改名（ArkTS 不支持同名重载）：
 *   flowEnabled(): Flow<List<RssSource>>              → flowEnabled()
 *   flowEnabled(searchKey: String)                    → flowEnabledSearch(searchKey)
 *   delete(vararg RssSource)                          → delete(rssSource)
 *   delete(sourceUrl: String)                         → deleteByUrl(sourceUrl)
 */
export class RssSourceDaoImpl implements RssSourceDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getByKey(key: string): Promise<RssSource | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from rssSources where sourceUrl = ?", [key]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return RssSourceDaoImpl.read("RssSource", rs) as RssSource;
    } finally {
      rs.close();
    }
  }

  async getRssSources(sourceUrls: string[]): Promise<RssSource[]> {
    if (sourceUrls.length === 0) {
      return [];
    }
    // Room 对集合参数按长度展开占位符：in (?, ?, …)；写成单个 ? 再配数组，运行时只匹配第一个值。
    const placeholders: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < sourceUrls.length; i++) {
      placeholders.push('?');
      args.push(sourceUrls[i]);
    }
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from rssSources where sourceUrl in (" + placeholders.join(', ') + ")", args);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowAll(): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM rssSources order by customOrder", []);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowSearch(key: string): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM rssSources where sourceName like '%' || ? || '%' or sourceUrl like '%' || ? || '%' or sourceGroup like '%' || ? || '%' or sourceComment like '%' || ? || '%' order by customOrder", [key]);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowGroupSearch(key: string): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM rssSources where (sourceGroup = ? or sourceGroup like ? || ',%' or sourceGroup like '%,' || ? or sourceGroup like '%,' || ? || ',%') order by customOrder", [key]);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowEnabled(): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM rssSources where enabled = 1 order by customOrder", []);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowDisabled(): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM rssSources where enabled = 0 order by customOrder", []);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowLogin(): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from rssSources where loginUrl is not null and loginUrl != ''", []);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowNoGroup(): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from rssSources where sourceGroup is null or sourceGroup = '' or sourceGroup like '%未分组%'", []);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowEnabledSearch(searchKey: string): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM rssSources where enabled = 1 and (sourceName like '%' || ? || '%' or sourceGroup like '%' || ? || '%' or sourceUrl like '%' || ? || '%' or sourceComment like '%' || ? || '%') order by customOrder", [searchKey]);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowEnabledByGroup(searchKey: string): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM rssSources where enabled = 1 and (sourceGroup = ? or sourceGroup like ? || ',%' or sourceGroup like '%,' || ? or sourceGroup like '%,' || ? || ',%') order by customOrder", [searchKey]);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowGroupsUnProcessed(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select distinct sourceGroup from rssSources where trim(sourceGroup) <> ''", []);
    try {
      if (!rs.goToNextRow()) {
        return [];
      }
      const list: string[] = [];
      do {
        list.push(rs.getString(0));
      } while (rs.goToNextRow());
      return list;
    } finally {
      rs.close();
    }
  }

  async flowEnabledGroupsUnProcessed(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select distinct sourceGroup from rssSources where trim(sourceGroup) <> '' and enabled = 1", []);
    try {
      if (!rs.goToNextRow()) {
        return [];
      }
      const list: string[] = [];
      do {
        list.push(rs.getString(0));
      } while (rs.goToNextRow());
      return list;
    } finally {
      rs.close();
    }
  }

  async insert(rssSource: RssSource): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO rssSources(sourceUrl, sourceName, sourceIcon, sourceGroup, sourceComment, enabled, variableComment, jsLib, enabledCookieJar, concurrentRate, header, loginUrl, loginUi, loginCheckJs, coverDecodeJs, sortUrl, singleUrl, articleStyle, ruleArticles, ruleNextPage, ruleTitle, rulePubDate, ruleDescription, ruleImage, ruleLink, ruleContent, contentWhitelist, contentBlacklist, shouldOverrideUrlLoading, style, enableJs, loadWithBaseUrl, injectJs, preloadJs, startHtml, startStyle, startJs, showWebLog, lastUpdateTime, customOrder, type, preload, cacheFirst, searchUrl, redirectPolicy) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", RssSourceDaoImpl.values(rssSource));
  }

  async update(rssSource: RssSource): Promise<void> {
    await this.store.executeSql("UPDATE rssSources SET sourceName = ?, sourceIcon = ?, sourceGroup = ?, sourceComment = ?, enabled = ?, variableComment = ?, jsLib = ?, enabledCookieJar = ?, concurrentRate = ?, header = ?, loginUrl = ?, loginUi = ?, loginCheckJs = ?, coverDecodeJs = ?, sortUrl = ?, singleUrl = ?, articleStyle = ?, ruleArticles = ?, ruleNextPage = ?, ruleTitle = ?, rulePubDate = ?, ruleDescription = ?, ruleImage = ?, ruleLink = ?, ruleContent = ?, contentWhitelist = ?, contentBlacklist = ?, shouldOverrideUrlLoading = ?, style = ?, enableJs = ?, loadWithBaseUrl = ?, injectJs = ?, preloadJs = ?, startHtml = ?, startStyle = ?, startJs = ?, showWebLog = ?, lastUpdateTime = ?, customOrder = ?, type = ?, preload = ?, cacheFirst = ?, searchUrl = ?, redirectPolicy = ? WHERE sourceUrl = ?", RssSourceDaoImpl.setValues(rssSource));
  }

  async delete(rssSource: RssSource): Promise<void> {
    await this.store.executeSql("DELETE FROM rssSources WHERE sourceUrl = ?", RssSourceDaoImpl.pkValues(rssSource));
  }

  async deleteByUrl(sourceUrl: string): Promise<void> {
    await this.store.executeSql("delete from rssSources where sourceUrl = ?", [sourceUrl]);
  }

  async deleteDefault(): Promise<void> {
    await this.store.executeSql("delete from rssSources where sourceGroup like 'legado'", []);
  }

  async getByGroup(group: string): Promise<RssSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from rssSources where sourceGroup like '%' || ? || '%'", [group]);
    try {
      const list: RssSource[] = [];
      while (rs.goToNextRow()) {
        list.push(RssSourceDaoImpl.read("RssSource", rs) as RssSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async has(key: string): Promise<boolean> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select exists(select 1 from rssSources where sourceUrl = ?)", [key]);
    try {
      if (!rs.goToNextRow()) {
        return false;
      }
      return rs.getLong(0) !== 0;
    } finally {
      rs.close();
    }
  }

  async enable(sourceUrl: string, enable: boolean): Promise<void> {
    await this.store.executeSql("update rssSources set enabled = ? where sourceUrl = ?", [enable, sourceUrl]);
  }

  async updateRedirectPolicy(sourceUrl: string, redirectPolicy: string): Promise<void> {
    await this.store.executeSql("UPDATE rssSources SET redirectPolicy = ? WHERE sourceUrl = ?", [redirectPolicy, sourceUrl]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): RssSource {
  const m: RssSource = new RssSource();
  const i0: number = RssSourceDaoImpl.idx(rs, "sourceUrl");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.sourceUrl = rs.getString(i0);
  }
  const i1: number = RssSourceDaoImpl.idx(rs, "sourceName");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.sourceName = rs.getString(i1);
  }
  const i2: number = RssSourceDaoImpl.idx(rs, "sourceIcon");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.sourceIcon = rs.getString(i2);
  }
  const i3: number = RssSourceDaoImpl.idx(rs, "sourceGroup");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.sourceGroup = rs.getString(i3);
  }
  const i4: number = RssSourceDaoImpl.idx(rs, "sourceComment");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.sourceComment = rs.getString(i4);
  }
  const i5: number = RssSourceDaoImpl.idx(rs, "enabled");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.enabled = rs.getLong(i5) !== 0;
  }
  const i6: number = RssSourceDaoImpl.idx(rs, "variableComment");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.variableComment = rs.getString(i6);
  }
  const i7: number = RssSourceDaoImpl.idx(rs, "jsLib");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.jsLib = rs.getString(i7);
  }
  const i8: number = RssSourceDaoImpl.idx(rs, "enabledCookieJar");
  if (i8 >= 0 && !rs.isColumnNull(i8)) {
    m.enabledCookieJar = rs.getLong(i8) !== 0;
  }
  const i9: number = RssSourceDaoImpl.idx(rs, "concurrentRate");
  if (i9 >= 0 && !rs.isColumnNull(i9)) {
    m.concurrentRate = rs.getString(i9);
  }
  const i10: number = RssSourceDaoImpl.idx(rs, "header");
  if (i10 >= 0 && !rs.isColumnNull(i10)) {
    m.header = rs.getString(i10);
  }
  const i11: number = RssSourceDaoImpl.idx(rs, "loginUrl");
  if (i11 >= 0 && !rs.isColumnNull(i11)) {
    m.loginUrl = rs.getString(i11);
  }
  const i12: number = RssSourceDaoImpl.idx(rs, "loginUi");
  if (i12 >= 0 && !rs.isColumnNull(i12)) {
    m.loginUi = rs.getString(i12);
  }
  const i13: number = RssSourceDaoImpl.idx(rs, "loginCheckJs");
  if (i13 >= 0 && !rs.isColumnNull(i13)) {
    m.loginCheckJs = rs.getString(i13);
  }
  const i14: number = RssSourceDaoImpl.idx(rs, "coverDecodeJs");
  if (i14 >= 0 && !rs.isColumnNull(i14)) {
    m.coverDecodeJs = rs.getString(i14);
  }
  const i15: number = RssSourceDaoImpl.idx(rs, "sortUrl");
  if (i15 >= 0 && !rs.isColumnNull(i15)) {
    m.sortUrl = rs.getString(i15);
  }
  const i16: number = RssSourceDaoImpl.idx(rs, "singleUrl");
  if (i16 >= 0 && !rs.isColumnNull(i16)) {
    m.singleUrl = rs.getLong(i16) !== 0;
  }
  const i17: number = RssSourceDaoImpl.idx(rs, "articleStyle");
  if (i17 >= 0 && !rs.isColumnNull(i17)) {
    m.articleStyle = rs.getLong(i17);
  }
  const i18: number = RssSourceDaoImpl.idx(rs, "ruleArticles");
  if (i18 >= 0 && !rs.isColumnNull(i18)) {
    m.ruleArticles = rs.getString(i18);
  }
  const i19: number = RssSourceDaoImpl.idx(rs, "ruleNextPage");
  if (i19 >= 0 && !rs.isColumnNull(i19)) {
    m.ruleNextPage = rs.getString(i19);
  }
  const i20: number = RssSourceDaoImpl.idx(rs, "ruleTitle");
  if (i20 >= 0 && !rs.isColumnNull(i20)) {
    m.ruleTitle = rs.getString(i20);
  }
  const i21: number = RssSourceDaoImpl.idx(rs, "rulePubDate");
  if (i21 >= 0 && !rs.isColumnNull(i21)) {
    m.rulePubDate = rs.getString(i21);
  }
  const i22: number = RssSourceDaoImpl.idx(rs, "ruleDescription");
  if (i22 >= 0 && !rs.isColumnNull(i22)) {
    m.ruleDescription = rs.getString(i22);
  }
  const i23: number = RssSourceDaoImpl.idx(rs, "ruleImage");
  if (i23 >= 0 && !rs.isColumnNull(i23)) {
    m.ruleImage = rs.getString(i23);
  }
  const i24: number = RssSourceDaoImpl.idx(rs, "ruleLink");
  if (i24 >= 0 && !rs.isColumnNull(i24)) {
    m.ruleLink = rs.getString(i24);
  }
  const i25: number = RssSourceDaoImpl.idx(rs, "ruleContent");
  if (i25 >= 0 && !rs.isColumnNull(i25)) {
    m.ruleContent = rs.getString(i25);
  }
  const i26: number = RssSourceDaoImpl.idx(rs, "contentWhitelist");
  if (i26 >= 0 && !rs.isColumnNull(i26)) {
    m.contentWhitelist = rs.getString(i26);
  }
  const i27: number = RssSourceDaoImpl.idx(rs, "contentBlacklist");
  if (i27 >= 0 && !rs.isColumnNull(i27)) {
    m.contentBlacklist = rs.getString(i27);
  }
  const i28: number = RssSourceDaoImpl.idx(rs, "shouldOverrideUrlLoading");
  if (i28 >= 0 && !rs.isColumnNull(i28)) {
    m.shouldOverrideUrlLoading = rs.getString(i28);
  }
  const i29: number = RssSourceDaoImpl.idx(rs, "style");
  if (i29 >= 0 && !rs.isColumnNull(i29)) {
    m.style = rs.getString(i29);
  }
  const i30: number = RssSourceDaoImpl.idx(rs, "enableJs");
  if (i30 >= 0 && !rs.isColumnNull(i30)) {
    m.enableJs = rs.getLong(i30) !== 0;
  }
  const i31: number = RssSourceDaoImpl.idx(rs, "loadWithBaseUrl");
  if (i31 >= 0 && !rs.isColumnNull(i31)) {
    m.loadWithBaseUrl = rs.getLong(i31) !== 0;
  }
  const i32: number = RssSourceDaoImpl.idx(rs, "injectJs");
  if (i32 >= 0 && !rs.isColumnNull(i32)) {
    m.injectJs = rs.getString(i32);
  }
  const i33: number = RssSourceDaoImpl.idx(rs, "preloadJs");
  if (i33 >= 0 && !rs.isColumnNull(i33)) {
    m.preloadJs = rs.getString(i33);
  }
  const i34: number = RssSourceDaoImpl.idx(rs, "startHtml");
  if (i34 >= 0 && !rs.isColumnNull(i34)) {
    m.startHtml = rs.getString(i34);
  }
  const i35: number = RssSourceDaoImpl.idx(rs, "startStyle");
  if (i35 >= 0 && !rs.isColumnNull(i35)) {
    m.startStyle = rs.getString(i35);
  }
  const i36: number = RssSourceDaoImpl.idx(rs, "startJs");
  if (i36 >= 0 && !rs.isColumnNull(i36)) {
    m.startJs = rs.getString(i36);
  }
  const i37: number = RssSourceDaoImpl.idx(rs, "showWebLog");
  if (i37 >= 0 && !rs.isColumnNull(i37)) {
    m.showWebLog = rs.getLong(i37) !== 0;
  }
  const i38: number = RssSourceDaoImpl.idx(rs, "lastUpdateTime");
  if (i38 >= 0 && !rs.isColumnNull(i38)) {
    m.lastUpdateTime = rs.getLong(i38);
  }
  const i39: number = RssSourceDaoImpl.idx(rs, "customOrder");
  if (i39 >= 0 && !rs.isColumnNull(i39)) {
    m.customOrder = rs.getLong(i39);
  }
  const i40: number = RssSourceDaoImpl.idx(rs, "type");
  if (i40 >= 0 && !rs.isColumnNull(i40)) {
    m.type = rs.getLong(i40);
  }
  const i41: number = RssSourceDaoImpl.idx(rs, "preload");
  if (i41 >= 0 && !rs.isColumnNull(i41)) {
    m.preload = rs.getLong(i41) !== 0;
  }
  const i42: number = RssSourceDaoImpl.idx(rs, "cacheFirst");
  if (i42 >= 0 && !rs.isColumnNull(i42)) {
    m.cacheFirst = rs.getLong(i42) !== 0;
  }
  const i43: number = RssSourceDaoImpl.idx(rs, "searchUrl");
  if (i43 >= 0 && !rs.isColumnNull(i43)) {
    m.searchUrl = rs.getString(i43);
  }
  const i44: number = RssSourceDaoImpl.idx(rs, "redirectPolicy");
  if (i44 >= 0 && !rs.isColumnNull(i44)) {
    m.redirectPolicy = rs.getString(i44);
  }
  return m;
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** RssSource → 全列绑定值（boolean 落 1/0） */
  private static values(m: RssSource): relationalStore.ValueType[] {
    return [m.sourceUrl, m.sourceName, m.sourceIcon, m.sourceGroup, m.sourceComment, m.enabled ? 1 : 0, m.variableComment, m.jsLib, m.enabledCookieJar, m.concurrentRate, m.header, m.loginUrl, m.loginUi, m.loginCheckJs, m.coverDecodeJs, m.sortUrl, m.singleUrl ? 1 : 0, m.articleStyle, m.ruleArticles, m.ruleNextPage, m.ruleTitle, m.rulePubDate, m.ruleDescription, m.ruleImage, m.ruleLink, m.ruleContent, m.contentWhitelist, m.contentBlacklist, m.shouldOverrideUrlLoading, m.style, m.enableJs ? 1 : 0, m.loadWithBaseUrl ? 1 : 0, m.injectJs, m.preloadJs, m.startHtml, m.startStyle, m.startJs, m.showWebLog ? 1 : 0, m.lastUpdateTime, m.customOrder, m.type, m.preload ? 1 : 0, m.cacheFirst ? 1 : 0, m.searchUrl, m.redirectPolicy];
  }

  /** RssSource → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: RssSource): relationalStore.ValueType[] {
    return [m.sourceName, m.sourceIcon, m.sourceGroup, m.sourceComment, m.enabled ? 1 : 0, m.variableComment, m.jsLib, m.enabledCookieJar, m.concurrentRate, m.header, m.loginUrl, m.loginUi, m.loginCheckJs, m.coverDecodeJs, m.sortUrl, m.singleUrl ? 1 : 0, m.articleStyle, m.ruleArticles, m.ruleNextPage, m.ruleTitle, m.rulePubDate, m.ruleDescription, m.ruleImage, m.ruleLink, m.ruleContent, m.contentWhitelist, m.contentBlacklist, m.shouldOverrideUrlLoading, m.style, m.enableJs ? 1 : 0, m.loadWithBaseUrl ? 1 : 0, m.injectJs, m.preloadJs, m.startHtml, m.startStyle, m.startJs, m.showWebLog ? 1 : 0, m.lastUpdateTime, m.customOrder, m.type, m.preload ? 1 : 0, m.cacheFirst ? 1 : 0, m.searchUrl, m.redirectPolicy, m.sourceUrl];
  }

  /** RssSource → DELETE 的主键绑定值 */
  private static pkValues(m: RssSource): relationalStore.ValueType[] {
    return [m.sourceUrl];
  }
}
