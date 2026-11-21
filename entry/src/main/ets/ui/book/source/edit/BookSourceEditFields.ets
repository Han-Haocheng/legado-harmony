/**
 * 书源编辑页的字段表与草稿读写 —— 上游 ui/book/source/edit/BookSourceEditViewModel.kt:323-408 的
 * FIELD_SPECS（6 Tab / 69 字段）逐项搬运，读写方式对齐上游的「draftJson + JsonObject.stringAt/setPath」。
 *
 * 上游用 Gson JsonObject 做草稿：字段路径（如 ruleSearch.name）set/get，空串表示删除该键。
 * 本端没有 Gson，草稿是 JSON.parse(BookSource.toJson(source)) 得到的 Record<string, Object | null>；
 * get/set 按 "." 分段走，语义与上游一致：
 *  - get：路径不存在 / 中间不是对象 / 值为 null → 返回空串；
 *  - set：空串 → 写 null（等价上游 remove，落库后是 null 而不是 ""）；
 *  - set 时中间节点不存在 → 新建对象（等价上游 JsonObject().also{ current.add(part,it) }）。
 *
 * 字段清单与顺序照抄上游；上游不回填的字段（exploreScreen / ruleReview / customOrder / weight /
 * respondTime / lastUpdateTime）不在本表里，草稿里原样保留、保存时随实体写回。
 */
import { BookSource } from '../../../../data/entities/BookSource';
import type { BookSourceJson } from '../../../../data/entities/BookSource';

/** 一个可编辑字段：path 是实体 JSON 路径，label 是上游文案（已本地化） */
export class BookSourceFieldSpec {
  path: string;
  label: string;

  constructor(path: string, label: string) {
    this.path = path;
    this.label = label;
  }
}

/** 一个 Tab = 一组字段（顺序即上游 LazyColumn 顺序） */
export class BookSourceFieldGroup {
  title: string;
  fields: BookSourceFieldSpec[];

  constructor(title: string, fields: BookSourceFieldSpec[]) {
    this.title = title;
    this.fields = fields;
  }
}

/** 上游 BookSourceEditTab 的 6 个页签（没有「首页」Tab，homepageModules 在「发现」里） */
export const EDIT_TAB_TITLES: string[] = ['基本信息', '搜索', '发现', '详情', '目录', '正文'];

function spec(path: string, label: string): BookSourceFieldSpec {
  return new BookSourceFieldSpec(path, label);
}

/** 上游 FIELD_SPECS（69 项，顺序照抄） */
export function buildFieldGroups(): BookSourceFieldGroup[] {
  const groups: BookSourceFieldGroup[] = [];
  groups.push(new BookSourceFieldGroup('基本信息', [
    spec('bookSourceUrl', '书源 URL'),
    spec('bookSourceName', '书源名称'),
    spec('bookSourceGroup', '分组'),
    spec('bookSourceComment', '注释'),
    spec('loginUrl', '登录地址'),
    spec('loginUi', '登录 UI'),
    spec('loginCheckJs', '登录检测 JS'),
    spec('coverDecodeJs', '封面解密 JS'),
    spec('bookUrlPattern', '详情页 URL 正则'),
    spec('header', '请求头'),
    spec('variableComment', '变量说明'),
    spec('concurrentRate', '并发率'),
    spec('jsLib', 'jsLib')
  ]));
  groups.push(new BookSourceFieldGroup('搜索', [
    spec('searchUrl', '搜索 URL'),
    spec('ruleSearch.checkKeyWord', '校验关键字'),
    spec('ruleSearch.bookList', '书籍列表'),
    spec('ruleSearch.name', '书名'),
    spec('ruleSearch.author', '作者'),
    spec('ruleSearch.kind', '分类'),
    spec('ruleSearch.wordCount', '字数'),
    spec('ruleSearch.lastChapter', '最新章节'),
    spec('ruleSearch.intro', '简介'),
    spec('ruleSearch.coverUrl', '封面 URL'),
    spec('ruleSearch.bookUrl', '详情页 URL')
  ]));
  groups.push(new BookSourceFieldGroup('发现', [
    spec('exploreUrl', '发现 URL'),
    spec('ruleExplore.bookList', '书籍列表'),
    spec('ruleExplore.name', '书名'),
    spec('ruleExplore.author', '作者'),
    spec('ruleExplore.kind', '分类'),
    spec('ruleExplore.wordCount', '字数'),
    spec('ruleExplore.lastChapter', '最新章节'),
    spec('ruleExplore.intro', '简介'),
    spec('ruleExplore.coverUrl', '封面 URL'),
    spec('ruleExplore.bookUrl', '详情页 URL'),
    spec('ruleExplore.pageParam', '翻页参数名'),
    spec('homepageModules', '首页模块（JSON）')
  ]));
  groups.push(new BookSourceFieldGroup('详情', [
    spec('ruleBookInfo.init', '详情页初始化'),
    spec('ruleBookInfo.name', '书名'),
    spec('ruleBookInfo.author', '作者'),
    spec('ruleBookInfo.kind', '分类'),
    spec('ruleBookInfo.wordCount', '字数'),
    spec('ruleBookInfo.lastChapter', '最新章节'),
    spec('ruleBookInfo.intro', '简介'),
    spec('ruleBookInfo.coverUrl', '封面 URL'),
    spec('ruleBookInfo.tocUrl', '目录页 URL'),
    spec('ruleBookInfo.canReName', '可重命名'),
    spec('ruleBookInfo.downloadUrls', '下载地址规则'),
    spec('ruleBookInfo.relatedBooks', '相关书籍')
  ]));
  groups.push(new BookSourceFieldGroup('目录', [
    spec('ruleToc.preUpdateJs', '更新前置 JS'),
    spec('ruleToc.chapterList', '目录列表'),
    spec('ruleToc.chapterName', '章节名称'),
    spec('ruleToc.chapterUrl', '章节 URL'),
    spec('ruleToc.formatJs', '格式化 JS'),
    spec('ruleToc.isVolume', '是否卷'),
    spec('ruleToc.updateTime', '章节信息'),
    spec('ruleToc.isVip', '是否 VIP'),
    spec('ruleToc.isPay', '是否购买'),
    spec('ruleToc.nextTocUrl', '下一页目录 URL')
  ]));
  groups.push(new BookSourceFieldGroup('正文', [
    spec('ruleContent.content', '正文'),
    spec('ruleContent.subContent', '副文内容'),
    spec('ruleContent.title', '章节名称（正文内取）'),
    spec('ruleContent.nextContentUrl', '下一页正文'),
    spec('ruleContent.webJs', '网页 JS'),
    spec('ruleContent.sourceRegex', '源码正则'),
    spec('ruleContent.replaceRegex', '替换正则'),
    spec('ruleContent.imageStyle', '图片样式'),
    spec('ruleContent.imageDecode', '图片解密 JS'),
    spec('ruleContent.payAction', '购买操作'),
    spec('ruleContent.callBackJs', 'callBackJs')
  ]));
  return groups;
}

/** 实体 -> 草稿（等价上游 GSON.toJson(source) 再 parse 成 JsonObject） */
export function sourceToDraft(source: BookSource): Record<string, Object | null> {
  return JSON.parse(BookSource.toJson(source)) as Record<string, Object | null>;
}

/** 草稿 -> 实体（等价上游 GSON.fromJson(draftJson, BookSource::class.java)） */
export function draftToSource(draft: Record<string, Object | null>): BookSource {
  // JSON 往返一次：草稿里的 null 会变成 JSON null，BookSource.fromJson 的 nullableTextOf 再折回 null；
  // 同时避开 ArkTS 对 Record -> interface 的直接断言。
  const json: string = JSON.stringify(draft);
  return BookSource.fromJson(JSON.parse(json) as BookSourceJson);
}

/** 上游 JsonObject.stringAt(path)：路径不存在 / 中间不是对象 / 值为 null 都返回空串 */
export function draftValue(draft: Record<string, Object | null>, path: string): string {
  const parts: string[] = path.split('.');
  let current: Record<string, Object | null> = draft;
  for (let i = 0; i < parts.length - 1; i++) {
    const child: Object | null | undefined = current[parts[i]];
    if (child === undefined || child === null || typeof child !== 'object') {
      return '';
    }
    current = child as Record<string, Object | null>;
  }
  const value: Object | null | undefined = current[parts[parts.length - 1]];
  if (value === undefined || value === null) {
    return '';
  }
  return String(value);
}

/** 上游 JsonObject.setPath(path, value)：空串写 null（等价 remove），中间缺失则新建对象 */
export function draftSet(draft: Record<string, Object | null>, path: string, value: string): void {
  const parts: string[] = path.split('.');
  let current: Record<string, Object | null> = draft;
  for (let i = 0; i < parts.length - 1; i++) {
    const child: Object | null | undefined = current[parts[i]];
    if (child === undefined || child === null || typeof child !== 'object' || Array.isArray(child)) {
      const created: Record<string, Object | null> = {};
      current[parts[i]] = created;
      current = created;
    } else {
      current = child as Record<string, Object | null>;
    }
  }
  const last: string = parts[parts.length - 1];
  if (value.length === 0) {
    current[last] = null;
  } else {
    current[last] = value;
  }
}

/** 草稿里的布尔开关（enabled / enabledExplore / enabledCookieJar / eventListener / customButton） */
export function draftBool(draft: Record<string, Object | null>, key: string, fallback: boolean): boolean {
  const value: Object | null | undefined = draft[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  return String(value) === 'true';
}

export function draftSetBool(draft: Record<string, Object | null>, key: string, value: boolean): void {
  draft[key] = value;
}

/** 草稿里的数字（bookSourceType） */
export function draftNumber(draft: Record<string, Object | null>, key: string, fallback: number): number {
  const value: Object | null | undefined = draft[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  const parsed: number = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

export function draftSetNumber(draft: Record<string, Object | null>, key: string, value: number): void {
  draft[key] = value;
}

/** 书源类型文案（上游 arrays.xml book_type：文本/音频/图片/文件/视频） */
export function bookSourceTypeText(type: number): string {
  if (type === 1) {
    return '音频';
  }
  if (type === 2) {
    return '图片';
  }
  if (type === 3) {
    return '文件';
  }
  if (type === 4) {
    return '视频';
  }
  return '文本';
}