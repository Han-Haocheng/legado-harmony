// cases/data-d2-rule/src/scenarios.ts —— data 层批 D2（rule 实体 7 件）重放：
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品 .ets 真身（转 .ts）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const RULE = join(TREE, 'entry/src/main/ets/data/entities/rule');

async function loadRule(name: string): Promise<any> {
  return await import(pathToFileURL(join(RULE, name + '.ts')).href);
}

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) if (item.scenario === name) box = item;
  if (box === undefined) {
    box = { scenario: name, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: text });
}

function t(v: any): string {
  return v === null || v === undefined ? 'null' : '[' + String(v) + ']';
}

function dSearchRule(r: any): string {
  if (r === null || r === undefined) return 'null';
  return "rule|checkKeyWord=" + t(r.checkKeyWord) + "|bookList=" + t(r.bookList) + "|name=" + t(r.name) + "|author=" + t(r.author) + "|intro=" + t(r.intro) + "|kind=" + t(r.kind) + "|lastChapter=" + t(r.lastChapter) + "|updateTime=" + t(r.updateTime) + "|bookUrl=" + t(r.bookUrl) + "|coverUrl=" + t(r.coverUrl) + "|wordCount=" + t(r.wordCount) + "|".slice(0, -1);
}

const SEARCH_FULL = "{\"checkKeyWord\":\"kw\",\"bookList\":\"@css:list\",\"name\":\"@css:name\",\"author\":\"@css:author\",\"intro\":\"@css:intro\",\"kind\":\"@css:kind\",\"lastChapter\":\"@css:last\",\"updateTime\":\"@css:ut\",\"bookUrl\":\"@css:bu\",\"coverUrl\":\"@css:cu\",\"wordCount\":\"@css:wc\"}";
const SEARCH_PARTIAL = "{\"name\":\"@css:name\",\"unknownField\":\"ignored\"}";
const SEARCH_COERCE = "{\"checkKeyWord\":123,\"bookList\":true,\"name\":{\"a\":1,\"b\":[2]},\"author\":[\"x\",\"y\"],\"intro\":\"\",\"kind\":null}";

function dExploreRule(r: any): string {
  if (r === null || r === undefined) return 'null';
  return "rule|bookList=" + t(r.bookList) + "|name=" + t(r.name) + "|author=" + t(r.author) + "|intro=" + t(r.intro) + "|kind=" + t(r.kind) + "|lastChapter=" + t(r.lastChapter) + "|updateTime=" + t(r.updateTime) + "|bookUrl=" + t(r.bookUrl) + "|coverUrl=" + t(r.coverUrl) + "|wordCount=" + t(r.wordCount) + "|pageParam=" + t(r.pageParam) + "|".slice(0, -1);
}

const EXPLORE_FULL = "{\"bookList\":\"@css:list\",\"name\":\"@css:name\",\"author\":\"@css:author\",\"intro\":\"@css:intro\",\"kind\":\"@css:kind\",\"lastChapter\":\"@css:last\",\"updateTime\":\"@css:ut\",\"bookUrl\":\"@css:bu\",\"coverUrl\":\"@css:cu\",\"wordCount\":\"@css:wc\",\"pageParam\":\"pageNo\"}";
const EXPLORE_PARTIAL = "{\"pageParam\":\"p\",\"unknownField\":\"ignored\"}";
const EXPLORE_COERCE = "{\"bookList\":42,\"name\":false,\"author\":{\"x\":\"y\"},\"intro\":[1,2],\"kind\":\"\",\"lastChapter\":null}";

function dBookInfoRule(r: any): string {
  if (r === null || r === undefined) return 'null';
  return "rule|init=" + t(r.init) + "|name=" + t(r.name) + "|author=" + t(r.author) + "|intro=" + t(r.intro) + "|kind=" + t(r.kind) + "|lastChapter=" + t(r.lastChapter) + "|updateTime=" + t(r.updateTime) + "|coverUrl=" + t(r.coverUrl) + "|tocUrl=" + t(r.tocUrl) + "|wordCount=" + t(r.wordCount) + "|canReName=" + t(r.canReName) + "|downloadUrls=" + t(r.downloadUrls) + "|relatedBooks=" + t(r.relatedBooks) + "|".slice(0, -1);
}

const BOOKINFO_FULL = "{\"init\":\"@js:init\",\"name\":\"@css:name\",\"author\":\"@css:author\",\"intro\":\"@css:intro\",\"kind\":\"@css:kind\",\"lastChapter\":\"@css:last\",\"updateTime\":\"@css:ut\",\"coverUrl\":\"@css:cu\",\"tocUrl\":\"@css:toc\",\"wordCount\":\"@css:wc\",\"canReName\":\"true\",\"downloadUrls\":\"@css:dl\",\"relatedBooks\":\"@css:rb\"}";
const BOOKINFO_PARTIAL = "{\"tocUrl\":\"@css:toc\",\"unknownField\":\"ignored\"}";
const BOOKINFO_COERCE = "{\"init\":7,\"name\":true,\"author\":{\"z\":null},\"intro\":[\"a\"],\"kind\":\"\",\"lastChapter\":null}";

function dTocRule(r: any): string {
  if (r === null || r === undefined) return 'null';
  return "rule|preUpdateJs=" + t(r.preUpdateJs) + "|chapterList=" + t(r.chapterList) + "|chapterName=" + t(r.chapterName) + "|chapterUrl=" + t(r.chapterUrl) + "|formatJs=" + t(r.formatJs) + "|isVolume=" + t(r.isVolume) + "|isVip=" + t(r.isVip) + "|isPay=" + t(r.isPay) + "|updateTime=" + t(r.updateTime) + "|nextTocUrl=" + t(r.nextTocUrl) + "|".slice(0, -1);
}

const TOC_FULL = "{\"preUpdateJs\":\"@js:pre\",\"chapterList\":\"@css:list\",\"chapterName\":\"@css:name\",\"chapterUrl\":\"@css:url\",\"formatJs\":\"@js:fmt\",\"isVolume\":\"@css:vol\",\"isVip\":\"@css:vip\",\"isPay\":\"@css:pay\",\"updateTime\":\"@css:ut\",\"nextTocUrl\":\"@css:next\"}";
const TOC_PARTIAL = "{\"chapterName\":\"@css:name\",\"unknownField\":\"ignored\"}";
const TOC_COERCE = "{\"preUpdateJs\":1,\"chapterList\":false,\"chapterName\":{\"k\":\"v\"},\"chapterUrl\":[\"c\"],\"formatJs\":\"\",\"isVolume\":null}";

function dContentRule(r: any): string {
  if (r === null || r === undefined) return 'null';
  return "rule|content=" + t(r.content) + "|subContent=" + t(r.subContent) + "|title=" + t(r.title) + "|nextContentUrl=" + t(r.nextContentUrl) + "|webJs=" + t(r.webJs) + "|sourceRegex=" + t(r.sourceRegex) + "|replaceRegex=" + t(r.replaceRegex) + "|imageStyle=" + t(r.imageStyle) + "|imageDecode=" + t(r.imageDecode) + "|payAction=" + t(r.payAction) + "|callBackJs=" + t(r.callBackJs) + "|".slice(0, -1);
}

const CONTENT_FULL = "{\"content\":\"@css:content\",\"subContent\":\"@css:sub\",\"title\":\"@css:title\",\"nextContentUrl\":\"@css:next\",\"webJs\":\"@js:web\",\"sourceRegex\":\"src\",\"replaceRegex\":\"rep\",\"imageStyle\":\"FULL\",\"imageDecode\":\"@js:dec\",\"payAction\":\"act\",\"callBackJs\":\"@js:cb\"}";
const CONTENT_PARTIAL = "{\"content\":\"@css:c\",\"unknownField\":\"ignored\"}";
const CONTENT_COERCE = "{\"content\":5,\"subContent\":true,\"title\":{\"t\":1},\"nextContentUrl\":[\"n\"],\"webJs\":\"\",\"sourceRegex\":null}";

function dReviewRule(r: any): string {
  if (r === null || r === undefined) return 'null';
  return "rule|reviewUrl=" + t(r.reviewUrl) + "|avatarRule=" + t(r.avatarRule) + "|contentRule=" + t(r.contentRule) + "|postTimeRule=" + t(r.postTimeRule) + "|reviewQuoteUrl=" + t(r.reviewQuoteUrl) + "|voteUpUrl=" + t(r.voteUpUrl) + "|voteDownUrl=" + t(r.voteDownUrl) + "|postReviewUrl=" + t(r.postReviewUrl) + "|postQuoteUrl=" + t(r.postQuoteUrl) + "|deleteUrl=" + t(r.deleteUrl) + "|".slice(0, -1);
}

const REVIEW_FULL = "{\"reviewUrl\":\"u1\",\"avatarRule\":\"a1\",\"contentRule\":\"c1\",\"postTimeRule\":\"p1\",\"reviewQuoteUrl\":\"q1\",\"voteUpUrl\":\"v1\",\"voteDownUrl\":\"v2\",\"postReviewUrl\":\"p2\",\"postQuoteUrl\":\"q2\",\"deleteUrl\":\"d1\"}";
const REVIEW_PARTIAL = "{\"reviewUrl\":\"u1\",\"unknownField\":\"ignored\"}";
const REVIEW_COERCE = "{\"reviewUrl\":9,\"avatarRule\":false,\"contentRule\":{\"r\":1},\"postTimeRule\":[\"p\"],\"reviewQuoteUrl\":\"\",\"voteUpUrl\":null}";

async function main(): Promise<void> {
  // s01_search_rule: SearchRule
  {
    const M = await loadRule('SearchRule');
    const C = M.SearchRule;
    const s = 's01_search_rule';
    rec(s, 'defaults|' + dSearchRule(new C()));
    rec(s, 'bindFull|' + dSearchRule(C.fromJson(JSON.parse(SEARCH_FULL))));
    rec(s, 'fromJsonObject|' + dSearchRule(C.fromJson(JSON.parse(SEARCH_FULL))));
    rec(s, 'partialUnknown|' + dSearchRule(C.fromJson(JSON.parse(SEARCH_PARTIAL))));
    rec(s, 'primitiveString|' + dSearchRule(C.parse(JSON.stringify(SEARCH_FULL))));
    rec(s, 'nullLiteral|' + dSearchRule(C.parse('null')));
    rec(s, 'arrayLiteral|' + dSearchRule(C.parse('[]')));
    rec(s, 'fieldCoercion|' + dSearchRule(C.parse(SEARCH_COERCE)));
    rec(s, 'serialize|' + C.toJson(C.parse(SEARCH_FULL)));
    rec(s, 'serializePartial|' + C.toJson(C.parse(SEARCH_PARTIAL)));
    rec(s, 'parseObject|' + dSearchRule(C.parse(SEARCH_FULL)));
    rec(s, 'parseJsonString|' + dSearchRule(C.parse(JSON.stringify(SEARCH_FULL))));
    rec(s, 'parseEmptyObject|' + dSearchRule(C.parse('{}')));
    rec(s, 'parseNullLiteral|' + dSearchRule(C.parse('null')));
    rec(s, 'parseArray|' + dSearchRule(C.parse('[]')));
    rec(s, 'parseNumber|' + dSearchRule(C.parse('123')));
    rec(s, 'parseBool|' + dSearchRule(C.parse('true')));
    rec(s, 'parseEmpty|' + dSearchRule(C.parse('')));
    rec(s, 'parseBad|' + dSearchRule(C.parse('{')));
    rec(s, 'parseNullInput|' + dSearchRule(C.parse(null)));
    rec(s, 'parseStringNonObject|' + dSearchRule(C.parse(JSON.stringify('abc'))));
    rec(s, 'parseStringArray|' + dSearchRule(C.parse(JSON.stringify('[]'))));
    rec(s, 'parseDoubleEncoded|' + dSearchRule(C.parse(JSON.stringify(JSON.stringify(SEARCH_FULL)))));
  }

  // s02_explore_rule: ExploreRule
  {
    const M = await loadRule('ExploreRule');
    const C = M.ExploreRule;
    const s = 's02_explore_rule';
    rec(s, 'defaults|' + dExploreRule(new C()));
    rec(s, 'bindFull|' + dExploreRule(C.fromJson(JSON.parse(EXPLORE_FULL))));
    rec(s, 'fromJsonObject|' + dExploreRule(C.fromJson(JSON.parse(EXPLORE_FULL))));
    rec(s, 'partialUnknown|' + dExploreRule(C.fromJson(JSON.parse(EXPLORE_PARTIAL))));
    rec(s, 'primitiveString|' + dExploreRule(C.parse(JSON.stringify(EXPLORE_FULL))));
    rec(s, 'nullLiteral|' + dExploreRule(C.parse('null')));
    rec(s, 'arrayLiteral|' + dExploreRule(C.parse('[]')));
    rec(s, 'fieldCoercion|' + dExploreRule(C.parse(EXPLORE_COERCE)));
    rec(s, 'serialize|' + C.toJson(C.parse(EXPLORE_FULL)));
    rec(s, 'serializePartial|' + C.toJson(C.parse(EXPLORE_PARTIAL)));
    rec(s, 'parseObject|' + dExploreRule(C.parse(EXPLORE_FULL)));
    rec(s, 'parseJsonString|' + dExploreRule(C.parse(JSON.stringify(EXPLORE_FULL))));
    rec(s, 'parseEmptyObject|' + dExploreRule(C.parse('{}')));
    rec(s, 'parseNullLiteral|' + dExploreRule(C.parse('null')));
    rec(s, 'parseArray|' + dExploreRule(C.parse('[]')));
    rec(s, 'parseNumber|' + dExploreRule(C.parse('123')));
    rec(s, 'parseBool|' + dExploreRule(C.parse('true')));
    rec(s, 'parseEmpty|' + dExploreRule(C.parse('')));
    rec(s, 'parseBad|' + dExploreRule(C.parse('{')));
    rec(s, 'parseNullInput|' + dExploreRule(C.parse(null)));
    rec(s, 'parseStringNonObject|' + dExploreRule(C.parse(JSON.stringify('abc'))));
    rec(s, 'parseStringArray|' + dExploreRule(C.parse(JSON.stringify('[]'))));
    rec(s, 'parseDoubleEncoded|' + dExploreRule(C.parse(JSON.stringify(JSON.stringify(EXPLORE_FULL)))));
  }

  // s03_book_info_rule: BookInfoRule
  {
    const M = await loadRule('BookInfoRule');
    const C = M.BookInfoRule;
    const s = 's03_book_info_rule';
    rec(s, 'defaults|' + dBookInfoRule(new C()));
    rec(s, 'bindFull|' + dBookInfoRule(C.fromJson(JSON.parse(BOOKINFO_FULL))));
    rec(s, 'fromJsonObject|' + dBookInfoRule(C.fromJson(JSON.parse(BOOKINFO_FULL))));
    rec(s, 'partialUnknown|' + dBookInfoRule(C.fromJson(JSON.parse(BOOKINFO_PARTIAL))));
    rec(s, 'primitiveString|' + dBookInfoRule(C.parse(JSON.stringify(BOOKINFO_FULL))));
    rec(s, 'nullLiteral|' + dBookInfoRule(C.parse('null')));
    rec(s, 'arrayLiteral|' + dBookInfoRule(C.parse('[]')));
    rec(s, 'fieldCoercion|' + dBookInfoRule(C.parse(BOOKINFO_COERCE)));
    rec(s, 'serialize|' + C.toJson(C.parse(BOOKINFO_FULL)));
    rec(s, 'serializePartial|' + C.toJson(C.parse(BOOKINFO_PARTIAL)));
    rec(s, 'parseObject|' + dBookInfoRule(C.parse(BOOKINFO_FULL)));
    rec(s, 'parseJsonString|' + dBookInfoRule(C.parse(JSON.stringify(BOOKINFO_FULL))));
    rec(s, 'parseEmptyObject|' + dBookInfoRule(C.parse('{}')));
    rec(s, 'parseNullLiteral|' + dBookInfoRule(C.parse('null')));
    rec(s, 'parseArray|' + dBookInfoRule(C.parse('[]')));
    rec(s, 'parseNumber|' + dBookInfoRule(C.parse('123')));
    rec(s, 'parseBool|' + dBookInfoRule(C.parse('true')));
    rec(s, 'parseEmpty|' + dBookInfoRule(C.parse('')));
    rec(s, 'parseBad|' + dBookInfoRule(C.parse('{')));
    rec(s, 'parseNullInput|' + dBookInfoRule(C.parse(null)));
    rec(s, 'parseStringNonObject|' + dBookInfoRule(C.parse(JSON.stringify('abc'))));
    rec(s, 'parseStringArray|' + dBookInfoRule(C.parse(JSON.stringify('[]'))));
    rec(s, 'parseDoubleEncoded|' + dBookInfoRule(C.parse(JSON.stringify(JSON.stringify(BOOKINFO_FULL)))));
  }

  // s04_toc_rule: TocRule
  {
    const M = await loadRule('TocRule');
    const C = M.TocRule;
    const s = 's04_toc_rule';
    rec(s, 'defaults|' + dTocRule(new C()));
    rec(s, 'bindFull|' + dTocRule(C.fromJson(JSON.parse(TOC_FULL))));
    rec(s, 'fromJsonObject|' + dTocRule(C.fromJson(JSON.parse(TOC_FULL))));
    rec(s, 'partialUnknown|' + dTocRule(C.fromJson(JSON.parse(TOC_PARTIAL))));
    rec(s, 'primitiveString|' + dTocRule(C.parse(JSON.stringify(TOC_FULL))));
    rec(s, 'nullLiteral|' + dTocRule(C.parse('null')));
    rec(s, 'arrayLiteral|' + dTocRule(C.parse('[]')));
    rec(s, 'fieldCoercion|' + dTocRule(C.parse(TOC_COERCE)));
    rec(s, 'serialize|' + C.toJson(C.parse(TOC_FULL)));
    rec(s, 'serializePartial|' + C.toJson(C.parse(TOC_PARTIAL)));
    rec(s, 'parseObject|' + dTocRule(C.parse(TOC_FULL)));
    rec(s, 'parseJsonString|' + dTocRule(C.parse(JSON.stringify(TOC_FULL))));
    rec(s, 'parseEmptyObject|' + dTocRule(C.parse('{}')));
    rec(s, 'parseNullLiteral|' + dTocRule(C.parse('null')));
    rec(s, 'parseArray|' + dTocRule(C.parse('[]')));
    rec(s, 'parseNumber|' + dTocRule(C.parse('123')));
    rec(s, 'parseBool|' + dTocRule(C.parse('true')));
    rec(s, 'parseEmpty|' + dTocRule(C.parse('')));
    rec(s, 'parseBad|' + dTocRule(C.parse('{')));
    rec(s, 'parseNullInput|' + dTocRule(C.parse(null)));
    rec(s, 'parseStringNonObject|' + dTocRule(C.parse(JSON.stringify('abc'))));
    rec(s, 'parseStringArray|' + dTocRule(C.parse(JSON.stringify('[]'))));
    rec(s, 'parseDoubleEncoded|' + dTocRule(C.parse(JSON.stringify(JSON.stringify(TOC_FULL)))));
  }

  // s05_content_rule: ContentRule
  {
    const M = await loadRule('ContentRule');
    const C = M.ContentRule;
    const s = 's05_content_rule';
    rec(s, 'defaults|' + dContentRule(new C()));
    rec(s, 'bindFull|' + dContentRule(C.fromJson(JSON.parse(CONTENT_FULL))));
    rec(s, 'fromJsonObject|' + dContentRule(C.fromJson(JSON.parse(CONTENT_FULL))));
    rec(s, 'partialUnknown|' + dContentRule(C.fromJson(JSON.parse(CONTENT_PARTIAL))));
    rec(s, 'primitiveString|' + dContentRule(C.parse(JSON.stringify(CONTENT_FULL))));
    rec(s, 'nullLiteral|' + dContentRule(C.parse('null')));
    rec(s, 'arrayLiteral|' + dContentRule(C.parse('[]')));
    rec(s, 'fieldCoercion|' + dContentRule(C.parse(CONTENT_COERCE)));
    rec(s, 'serialize|' + C.toJson(C.parse(CONTENT_FULL)));
    rec(s, 'serializePartial|' + C.toJson(C.parse(CONTENT_PARTIAL)));
    rec(s, 'parseObject|' + dContentRule(C.parse(CONTENT_FULL)));
    rec(s, 'parseJsonString|' + dContentRule(C.parse(JSON.stringify(CONTENT_FULL))));
    rec(s, 'parseEmptyObject|' + dContentRule(C.parse('{}')));
    rec(s, 'parseNullLiteral|' + dContentRule(C.parse('null')));
    rec(s, 'parseArray|' + dContentRule(C.parse('[]')));
    rec(s, 'parseNumber|' + dContentRule(C.parse('123')));
    rec(s, 'parseBool|' + dContentRule(C.parse('true')));
    rec(s, 'parseEmpty|' + dContentRule(C.parse('')));
    rec(s, 'parseBad|' + dContentRule(C.parse('{')));
    rec(s, 'parseNullInput|' + dContentRule(C.parse(null)));
    rec(s, 'parseStringNonObject|' + dContentRule(C.parse(JSON.stringify('abc'))));
    rec(s, 'parseStringArray|' + dContentRule(C.parse(JSON.stringify('[]'))));
    rec(s, 'parseDoubleEncoded|' + dContentRule(C.parse(JSON.stringify(JSON.stringify(CONTENT_FULL)))));
  }

  // s06_review_rule: ReviewRule
  {
    const M = await loadRule('ReviewRule');
    const C = M.ReviewRule;
    const s = 's06_review_rule';
    rec(s, 'defaults|' + dReviewRule(new C()));
    rec(s, 'bindFull|' + dReviewRule(C.fromJson(JSON.parse(REVIEW_FULL))));
    rec(s, 'fromJsonObject|' + dReviewRule(C.fromJson(JSON.parse(REVIEW_FULL))));
    rec(s, 'partialUnknown|' + dReviewRule(C.fromJson(JSON.parse(REVIEW_PARTIAL))));
    rec(s, 'primitiveString|' + dReviewRule(C.parse(JSON.stringify(REVIEW_FULL))));
    rec(s, 'nullLiteral|' + dReviewRule(C.parse('null')));
    rec(s, 'arrayLiteral|' + dReviewRule(C.parse('[]')));
    rec(s, 'fieldCoercion|' + dReviewRule(C.parse(REVIEW_COERCE)));
    rec(s, 'serialize|' + C.toJson(C.parse(REVIEW_FULL)));
    rec(s, 'serializePartial|' + C.toJson(C.parse(REVIEW_PARTIAL)));
    rec(s, 'parseObject|' + dReviewRule(C.parse(REVIEW_FULL)));
    rec(s, 'parseJsonString|' + dReviewRule(C.parse(JSON.stringify(REVIEW_FULL))));
    rec(s, 'parseEmptyObject|' + dReviewRule(C.parse('{}')));
    rec(s, 'parseNullLiteral|' + dReviewRule(C.parse('null')));
    rec(s, 'parseArray|' + dReviewRule(C.parse('[]')));
    rec(s, 'parseNumber|' + dReviewRule(C.parse('123')));
    rec(s, 'parseBool|' + dReviewRule(C.parse('true')));
    rec(s, 'parseEmpty|' + dReviewRule(C.parse('')));
    rec(s, 'parseBad|' + dReviewRule(C.parse('{')));
    rec(s, 'parseNullInput|' + dReviewRule(C.parse(null)));
    rec(s, 'parseStringNonObject|' + dReviewRule(C.parse(JSON.stringify('abc'))));
    rec(s, 'parseStringArray|' + dReviewRule(C.parse(JSON.stringify('[]'))));
    rec(s, 'parseDoubleEncoded|' + dReviewRule(C.parse(JSON.stringify(JSON.stringify(REVIEW_FULL)))));
  }

  // s07_book_list_rule: BookListRule 接口的 10 个公共字段（经两个实现类投影）
  {
    const S = await loadRule('SearchRule');
    const E = await loadRule('ExploreRule');
    const projection = (r: any): string =>
      'bookList=' + t(r.bookList) + '|name=' + t(r.name) + '|author=' + t(r.author) + '|intro=' + t(r.intro) +
      '|kind=' + t(r.kind) + '|lastChapter=' + t(r.lastChapter) + '|updateTime=' + t(r.updateTime) +
      '|bookUrl=' + t(r.bookUrl) + '|coverUrl=' + t(r.coverUrl) + '|wordCount=' + t(r.wordCount);
    rec('s07_book_list_rule', 'search|' + projection(new S.SearchRule()));
    rec('s07_book_list_rule', 'explore|' + projection(new E.ExploreRule()));
  }

  const target = join(REPO, 'out', 'case', 'data-d2-rule', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: Scenario): number => n + s.pages.length, 0),
    target,
  }) + '\n');
}

main().catch((err: unknown): void => {
  process.stderr.write('scenarios(data-d2-rule): ' + String(err) + '\n');
  process.exit(1);
});
