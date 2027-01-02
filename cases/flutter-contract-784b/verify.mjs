#!/usr/bin/env node
'use strict';
// cases/flutter-contract-784b/verify.mjs -- #793（#784-b）阅读器数据点契约扩展：源级契约/接线/生成物/文档同步断言（无 golden）
// 只读源文件与生成物做结构比对，不执行产品 .ets，也不是 1:1 等价性证据（PIPELINE 硬性规则 8）；
// 等价性证据在 #792 的 cases/reader-highlight-style（6 场景 / 81 项 fidelity 100%）。
// 用法：node cases/flutter-contract-784b/verify.mjs [--json]  exit 0=全部通过；1=有断言失败。
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', '..');
const AS_JSON = process.argv.includes('--json');

function read(rel) { return fs.readFileSync(path.join(ROOT, rel), 'utf8'); }

function codeOnly(rel) {
  const out = [];
  let inBlock = false;
  for (const line of read(rel).split('\n')) {
    let s = line;
    if (!inBlock) {
      const open = s.indexOf('/*');
      if (open >= 0) {
        const close = s.indexOf('*/', open + 2);
        if (close >= 0) { out.push(s.slice(0, open) + s.slice(close + 2)); continue; }
        inBlock = true;
        s = s.slice(0, open);
      }
    }
    if (inBlock) {
      const close = s.indexOf('*/');
      if (close >= 0) { inBlock = false; s = s.slice(close + 2); } else { continue; }
    }
    const i = s.indexOf('//');
    if (i >= 0 && !s.includes('://')) s = s.slice(0, i);
    out.push(s);
  }
  return out.join('\n');
}

function functionBody(src, name) {
  const re = new RegExp('function\\s+' + name + '\\s*\\([^)]*\\)[^{]*\\{([\\s\\S]*?)\\n\\}', 'm');
  const m = re.exec(src);
  return m === null ? '' : m[1];
}

function rowSetFields(src, varName) {
  const re = new RegExp(varName + "\\.set\\('([^']+)'", 'g');
  return Array.from(src.matchAll(re), (m) => m[1]);
}

function specOf(src, name) {
  const escaped = name.replace(/\./g, '\\.');
  const re = new RegExp("name:\\s*'" + escaped + "'[^\\n]*?params:\\s*'([^']*)'[^\\n]*?returns:\\s*'([^']*)'");
  const m = re.exec(src);
  return m === null ? null : { params: m[1], returns: m[2] };
}

const RM = 'entry/src/main/ets/bridge/methods/ReaderMethods.ets';
const APP = 'entry/src/main/ets/di/AppModule.ets';
const CS = 'entry/src/main/ets/feature/reader/core/style/ReaderCharacterStyle.ets';
const DOC = 'docs/flutter-contract-requirements.md';
const DEV = 'docs/known-deviations.md';
const REG = 'flutter_module/lib/bus/bus_registry.g.dart';
const TYPED = 'flutter_module/lib/bus/bus_typed.g.dart';

const checks = [];
function ck(scenario, name, pass, detail) { checks.push({ scenario, name, pass: !!pass, detail: String(detail) }); }
function sameList(a, b) { return JSON.stringify(a) === JSON.stringify(b); }

const NEW_STYLE = ['underline', 'underlineHeight', 'underlinePadding', 'underlineExtend', 'underlineColor',
  'underlineColorNight', 'dottedLine', 'dottedBase', 'dottedRatio', 'bgAlpha'];
const OLD_WRITABLE = ['name', 'fontSize', 'lineHeight', 'pagePadding', 'showChapterTitle',
  'textColor', 'textColorNight', 'textFont', 'titleFont', 'textBold', 'textItalic', 'letterSpacing',
  'lineSpacingExtra', 'paragraphSpacing', 'headerFontSize', 'footerFontSize', 'titleMode', 'pageAnim',
  'pageAnimSpeed', 'theme'];
const RULE_FIELDS = ['id', 'name', 'pattern', 'sampleText', 'targetScope', 'enabled', 'position',
  'textColor', 'bgColor', 'underlineMode', 'underlineColor', 'underlineWidth', 'underlineOffset',
  'underlineSvgPath', 'bgImage', 'bgImageFit', 'bgImageScale', 'configName', 'fontPath', 'fontWeight',
  'isItalic', 'fontSizeOffset', 'npLeft', 'npRight', 'npTop', 'npBottom', 'manualNineSlice',
  'letterSpacingBefore', 'letterSpacingAfter', 'lineSpacingTop', 'lineSpacingBottom',
  'bgLengthOffsetLeft', 'bgLengthOffsetRight', 'borderColor', 'borderWidth', 'borderRadius'];
const STYLE_FIELDS = ['colorArgb', 'backgroundArgb', 'borderColorArgb', 'borderWidthPx', 'borderRadiusPx',
  'underline', 'fontPath', 'fontWeight', 'italic', 'fontSizeOffsetPx', 'markingId', 'backgroundImage',
  'matchSpacingBeforePx', 'matchSpacingAfterPx', 'linePadTopPx', 'linePadBottomPx'];
const UNDERLINE_FIELDS = ['mode', 'colorArgb', 'widthPx', 'offsetPx', 'svgPath', 'dashOnPx', 'dashOffPx',
  'waveAmplitudePx', 'waveLengthPx', 'doubleLineGapPx'];
const IMAGE_FIELDS = ['source', 'fit', 'scale', 'ninePatchLeft', 'ninePatchRight', 'ninePatchTop',
  'ninePatchBottom', 'lengthOffsetLeftPx', 'lengthOffsetRightPx', 'contentInsetLeftPx',
  'contentInsetRightPx', 'contentInsetTopPx', 'contentInsetBottomPx', 'contentBandHeightPx'];
const READER_METHODS = ['reader.chapters.list', 'reader.chapter.content', 'reader.progress.get',
  'reader.style.get', 'reader.style.set', 'reader.progress.up', 'reader.highlightRules.list',
  'reader.chapter.styles'];

const rm = codeOnly(RM);
const app = codeOnly(APP);
const cs = codeOnly(CS);
const doc = read(DOC);
const dev = read(DEV);
const regDart = read(REG);
const typedDart = read(TYPED);

// ---- s1 reader.style.get/set 扩 10 字段 ----
const stylePayloadBody = functionBody(rm, 'stylePayload');
const stylePayloadKeys = rowSetFields(stylePayloadBody, 'payload');
const styleNewDirect = NEW_STYLE.every((f) => new RegExp("payload\\.set\\('" + f + "',\\s*config\\." + f + "\\)").test(stylePayloadBody));
ck('s1-style-fields', 'stylePayload 10 个新字段均直取 config.<同名>', styleNewDirect, NEW_STYLE.join(','));
const writableMatch = /const STYLE_WRITABLE: string\[\] = \[([\s\S]*?)\];/.exec(rm);
const styleWritable = writableMatch === null ? [] : Array.from(writableMatch[1].matchAll(/'([^']+)'/g), (m) => m[1]);
ck('s1-style-fields', 'STYLE_WRITABLE 含 10 个新字段', NEW_STYLE.every((f) => styleWritable.includes(f)), 'new=' + NEW_STYLE.filter((f) => styleWritable.includes(f)).length);
ck('s1-style-fields', 'STYLE_WRITABLE 保留原 20 字段且总数 30', OLD_WRITABLE.every((f) => styleWritable.includes(f)) && styleWritable.length === 30, 'count=' + styleWritable.length);
const applyBody = functionBody(rm, 'applyStylePatch');
const boolNew = ['underline', 'underlineExtend', 'dottedLine'];
const numNew = ['underlineHeight', 'underlinePadding', 'dottedBase', 'dottedRatio', 'bgAlpha'];
const strNew = ['underlineColor', 'underlineColorNight'];
const patchBranches = boolNew.every((f) => new RegExp("takeBool\\(params, '" + f + "', invalid\\)").test(applyBody) && new RegExp("config\\." + f + " = " + f).test(applyBody) && new RegExp("applied\\.push\\('" + f + "'\\)").test(applyBody))
  && numNew.every((f) => new RegExp("takeDouble\\(params, '" + f + "', invalid\\)").test(applyBody) && new RegExp("config\\." + f + " = " + f).test(applyBody) && new RegExp("applied\\.push\\('" + f + "'\\)").test(applyBody))
  && strNew.every((f) => new RegExp("takeString\\(params, '" + f + "', invalid\\)").test(applyBody) && new RegExp("config\\." + f + " = " + f).test(applyBody) && new RegExp("applied\\.push\\('" + f + "'\\)").test(applyBody));
ck('s1-style-fields', 'applyStylePatch 10 新字段类型分支与写回齐全', patchBranches, 'bool=3 num=5 string=2');
ck('s1-style-fields', '别名冲突守卫保留（lineHeight/lineSpacingExtra、showChapterTitle/titleMode）',
  /params\.has\('lineHeight'\) && params\.has\('lineSpacingExtra'\)/.test(applyBody) && /params\.has\('showChapterTitle'\) && params\.has\('titleMode'\)/.test(applyBody), 'guards');
const styleGetSpec = specOf(rm, 'reader.style.get');
const styleSetSpec = specOf(rm, 'reader.style.set');
const styleReturnsOk = styleGetSpec !== null && styleSetSpec !== null
  && NEW_STYLE.every((f) => styleGetSpec.returns.includes(f) && styleSetSpec.returns.includes(f))
  && styleGetSpec.returns === styleSetSpec.returns;
ck('s1-style-fields', 'reader.style.get/set 注册表 returns 同步 10 字段且同形', styleReturnsOk, styleGetSpec === null ? 'missing' : styleGetSpec.returns);
ck('s1-style-fields', 'stylePayload 字段总数 32（原 22 + 新 10）', stylePayloadKeys.length === 32 && NEW_STYLE.every((f) => stylePayloadKeys.includes(f)), 'count=' + stylePayloadKeys.length);

// ---- s2 reader.highlightRules.list ----
const ruleRowBody = functionBody(rm, 'highlightRuleRow');
const ruleRowFields = rowSetFields(ruleRowBody, 'row');
ck('s2-highlight-rules', 'highlightRuleRow 36 字段同名同序', sameList(ruleRowFields, RULE_FIELDS), 'count=' + ruleRowFields.length);
ck('s2-highlight-rules', '36 字段直取 rule 同名字段（null 原样，不补默认值）', RULE_FIELDS.every((f) => new RegExp("row\\.set\\('" + f + "',\\s*rule\\." + f + "\\)").test(ruleRowBody)) && !/\?\?/.test(ruleRowBody), 'direct');
const hrBody = functionBody(rm, 'runHighlightRulesList');
ck('s2-highlight-rules', 'handler 走 AppModule.highlightRuleRepository.loadEnabled(configName)', /AppModule\.highlightRuleRepository\.loadEnabled\(configName\)/.test(hrBody), 'loadEnabled');
ck('s2-highlight-rules', 'configName 缺省回退 ReadBookConfig.durConfig().name', /requested !== null \? requested : ReadBookConfig\.durConfig\(\)\.name/.test(hrBody), 'default');
ck('s2-highlight-rules', 'payload 写 configName/count=rules.length/rules', /payload\.set\('configName', configName\)/.test(hrBody) && /payload\.set\('count', rules\.length\)/.test(hrBody) && /payload\.set\('rules', rows\)/.test(hrBody), 'payload');
ck('s2-highlight-rules', '不碰 HighlightTagRule（ReaderMethods 代码面零命中）', !/highlightTagRule|HighlightTagRule/.test(rm), 'zero-hit');
ck('s2-highlight-rules', 'AppModule 懒建 HighlightRuleRepository 单例 getter',
  /import \{ HighlightRuleRepository \} from '\.\.\/data\/repository\/HighlightRuleRepository';/.test(app)
  && /static get highlightRuleRepository\(\): HighlightRuleRepository \{[\s\S]*?highlightRuleRepositoryInstance === null[\s\S]*?new HighlightRuleRepository\(\s*AppModule\.highlightRule, AppModule\.castCharacters, AppModule\.context\)/.test(app), 'getter');
const hrSpec = specOf(rm, 'reader.highlightRules.list');
ck('s2-highlight-rules', 'registry 单行 params=configName?:string / returns=object(configName,count,rules:HighlightRuleRow[])',
  hrSpec !== null && hrSpec.params === 'configName?:string' && hrSpec.returns === 'object(configName,count,rules:HighlightRuleRow[])', hrSpec === null ? 'missing' : JSON.stringify(hrSpec));

// ---- s3 reader.chapter.styles：共享 processed 链 + 无 run ----
const stylesBody = functionBody(rm, 'runChapterStyles');
const loadBody = functionBody(rm, 'loadProcessedChapter');
const procBody = functionBody(rm, 'loadProcessedContent');
ck('s3-chapter-styles', '共享 processed helper：loadProcessedChapter 走 createContentProcessor + getContent(raw,false)，两方法共用',
  /createContentProcessor\(/.test(loadBody) && /getContent\(raw, false\)/.test(loadBody)
  && /loadProcessedChapter\(book, chapter, raw\)/.test(procBody) && /loadProcessedChapter\(book, chapter, raw\)/.test(stylesBody), 'shared helper');
ck('s3-chapter-styles', 'parseChapterSource 传 processed.bookContent/index/false/htmlToReaderText',
  /processed\.processor\.parseChapterSource\(\s*processed\.bookContent, index, false, htmlToReaderText\s*\)/.test(stylesBody), 'parseChapterSource');
ck('s3-chapter-styles', 'ReaderTitleSegmentation 四字段取自 config.titleSeg*',
  /new ReaderTitleSegmentation\(\{/.test(stylesBody) && ['type: config.titleSegType', 'distance: config.titleSegDistance', 'delimiter: config.titleSegFlag', 'subtitleScale: config.titleSegScaling'].every((s) => stylesBody.includes(s)), '4 fields');
ck('s3-chapter-styles', 'withTitleVisibility 条件同上游 + 坐标取 semanticTitle/semanticContent',
  /config\.titleMode !== 2 \|\| chapter\.isVolume\s*\|\| processed\.bookContent\.contents\.length === 0/.test(stylesBody)
  && /withTitleVisibility\(titlesVisible, segmentation\)/.test(stylesBody)
  && /titleText: string = layoutSource\.semanticTitle/.test(stylesBody) && /bodyText: string = layoutSource\.semanticContent/.test(stylesBody), 'title visibility');
ck('s3-chapter-styles', 'metricsFromConfig + ReadStyleHighlightProducer.produce(titleText, bodyText, config.name, metrics, null)',
  /ReadStyleHighlightProducer\.metricsFromConfig\(\s*config, densityPx, scaledDensityPx, ReadBookConfig\.isEInkMode\(\), ReadBookConfig\.isNightTheme\(\)\)/.test(stylesBody)
  && /new ReadStyleHighlightProducer\(AppModule\.highlightRuleRepository\)/.test(stylesBody)
  && /producer\.produce\(\s*titleText, bodyText, config\.name, metrics, null\)/.test(stylesBody), 'produce');
ck('s3-chapter-styles', '参数/卷章 fail-closed 校验',
  /bookUrl === '' \|\| index < 0/.test(stylesBody) && /book === null/.test(stylesBody) && /chapter === null/.test(stylesBody) && /chapter\.isVolume/.test(stylesBody), 'fail-closed');
ck('s3-chapter-styles', 'densityPx/scaledDensityPx 正数校验 + 缺省取 ReaderParagraphStyleFactory.densityPx()',
  /takeDouble\(params, 'densityPx', invalid\)/.test(stylesBody) && /takeDouble\(params, 'scaledDensityPx', invalid\)/.test(stylesBody)
  && /densityRaw > 0/.test(stylesBody) && /scaledRaw > 0/.test(stylesBody)
  && /ReaderParagraphStyleFactory\.densityPx\(\)/.test(stylesBody)
  && /scaledRaw !== null \? scaledRaw : densityPx/.test(stylesBody), 'density');
const forbiddenRun = ['textBackgroundRuns', 'mergeBackgroundBounds', 'underlineRuns', 'buildRuns',
  'mapRules', 'matchRanges', 'new RegExp', 'ReaderPaginator', 'page.elements'];
const runHits = forbiddenRun.filter((t) => rm.includes(t));
ck('s3-chapter-styles', '不暴露页面 run / 不复制正则匹配与优先级（禁止 token 零命中）', runHits.length === 0, runHits.length === 0 ? 'zero-hit' : runHits.join(','));
const stylesSpec = specOf(rm, 'reader.chapter.styles');
ck('s3-chapter-styles', 'registry 单行 params/returns 与契约一致',
  stylesSpec !== null && stylesSpec.params === 'bookUrl:string, index:int, densityPx?:number, scaledDensityPx?:number'
  && stylesSpec.returns === 'object(bookUrl,index,configName,titleText,bodyText,intervals:[{target,start,endExclusive,style}])', stylesSpec === null ? 'missing' : JSON.stringify(stylesSpec));

// ---- s4 intervals / style 投影字段 ----
const styleProjBody = functionBody(rm, 'characterStyleToBus');
const styleProjFields = rowSetFields(styleProjBody, 'row');
ck('s4-interval-style', 'ReaderCharacterStyle 投影 16 字段同名同序', sameList(styleProjFields, STYLE_FIELDS), 'count=' + styleProjFields.length);
const underlineBody = functionBody(rm, 'underlineToBus');
ck('s4-interval-style', 'underline 投影 10 子字段同名同序', sameList(rowSetFields(underlineBody, 'row'), UNDERLINE_FIELDS), 'count=' + rowSetFields(underlineBody, 'row').length);
const imageBody = functionBody(rm, 'backgroundImageToBus');
ck('s4-interval-style', 'backgroundImage 投影 14 子字段同名同序', sameList(rowSetFields(imageBody, 'row'), IMAGE_FIELDS), 'count=' + rowSetFields(imageBody, 'row').length);
ck('s4-interval-style', 'null 原样保留（underline/backgroundImage 非空才嵌套投影，无 ?? 默认值）',
  /underline !== null \? underlineToBus\(underline\) : null/.test(styleProjBody)
  && /backgroundImage !== null \? backgroundImageToBus\(backgroundImage\) : null/.test(styleProjBody)
  && !/\?\?/.test(styleProjBody), 'null-none');
const intervalsBody = functionBody(rm, 'compiledIntervalsToBus');
const titleAt = intervalsBody.indexOf("titleRow.set('target', 'TITLE')");
const bodyAt = intervalsBody.indexOf("bodyRow.set('target', 'BODY')");
const titleKeys = ['target', 'start', 'endExclusive', 'style'];
const titleBranchOk = titleAt >= 0 && bodyAt > titleAt
  && /if \(titleStyle !== null\)/.test(intervalsBody) && /if \(bodyStyle !== null\)/.test(intervalsBody)
  && titleKeys.every((k) => new RegExp("titleRow\\.set\\('" + k + "',").test(intervalsBody))
  && titleKeys.every((k) => new RegExp("bodyRow\\.set\\('" + k + "',").test(intervalsBody))
  && /titleRow\.set\('style', characterStyleToBus\(titleStyle\)\)/.test(intervalsBody)
  && /bodyRow\.set\('style', characterStyleToBus\(bodyStyle\)\)/.test(intervalsBody);
ck('s4-interval-style', 'intervals 只输出非 null 项、TITLE 在 BODY 前、每行 4 字段', titleBranchOk, 'title@' + titleAt + ' body@' + bodyAt);
ck('s4-interval-style', 'ReaderCompiledStyleRanges.intervals() 只读访问器（不碰 cursor、由 compile 产物派生）',
  /intervals\(\): ReaderCompiledStyleInterval\[\]/.test(cs)
  && /new ReaderCompiledStyleInterval\(\s*this\.boundaries\[index\],\s*this\.boundaries\[index \+ 1\],\s*this\.bodyStyles\[index\],\s*this\.titleStyles\[index\],?\s*\)/.test(cs)
  && /export class ReaderCompiledStyleInterval \{/.test(cs)
  && (function () {
    const m = /intervals\(\): ReaderCompiledStyleInterval\[\] \{([\s\S]*?)\n  \}/.exec(cs);
    return m !== null && !/cursor/.test(m[1]);
  })(), 'accessor');
const stylesPayloadKeys = rowSetFields(stylesBody, 'payload');
ck('s4-interval-style', 'reader.chapter.styles 返回 6 字段（bookUrl,index,configName,titleText,bodyText,intervals）',
  sameList(stylesPayloadKeys, ['bookUrl', 'index', 'configName', 'titleText', 'bodyText', 'intervals']), 'count=' + stylesPayloadKeys.length);

// ---- s5 registry 144 / 生成物 / 文档同步 ----
const methodDir = path.join(ROOT, 'entry/src/main/ets/bridge/methods');
const allSpecs = [];
for (const file of fs.readdirSync(methodDir).filter((f) => f.endsWith('.ets'))) {
  const text = read('entry/src/main/ets/bridge/methods/' + file);
  const re = /\{\s*name:\s*'([^']+)'\s*,\s*params:\s*'([^']*)'\s*,\s*returns:\s*'([^']*)'\s*,\s*handler:/g;
  let m;
  while ((m = re.exec(text)) !== null) allSpecs.push({ name: m[1], params: m[2], returns: m[3] });
}
const specNames = allSpecs.map((s) => s.name);
ck('s5-registry-doc-sync', '注册表方法总数 144 且方法名唯一', allSpecs.length === 144 && new Set(specNames).size === 144, 'count=' + allSpecs.length + ' unique=' + new Set(specNames).size);
const regRows = (regDart.match(/BusMethodSpec\(/g) ?? []).length;
const regOk = regRows === 144
  && regDart.includes("BusMethodSpec('reader.highlightRules.list', 'configName?:string', 'object(configName,count,rules:HighlightRuleRow[])')")
  && regDart.includes("BusMethodSpec('reader.chapter.styles', 'bookUrl:string, index:int, densityPx?:number, scaledDensityPx?:number', 'object(bookUrl,index,configName,titleText,bodyText,intervals:[{target,start,endExclusive,style}])')")
  && regDart.includes("'object(styleSelect,shareLayout,underline,underlineHeight,underlinePadding,underlineExtend,underlineColor,underlineColorNight,dottedLine,dottedBase,dottedRatio,bgAlpha,...typography)'");
ck('s5-registry-doc-sync', 'bus_registry.g.dart 144 行，两新方法 + style get/set returns 已同步', regOk, 'rows=' + regRows);
const typedOk = typedDart.includes('Future<Map<String, Object?>> readerHighlightRulesList({String? configName}) =>')
  && typedDart.includes('Future<Map<String, Object?>> readerChapterStyles({String? bookUrl, int? index, num? densityPx, num? scaledDensityPx}) =>')
  && typedDart.includes('returns=object(styleSelect,shareLayout,underline,underlineHeight,underlinePadding,underlineExtend,underlineColor,underlineColorNight,dottedLine,dottedBase,dottedRatio,bgAlpha,...typography)');
ck('s5-registry-doc-sync', 'bus_typed.g.dart 生成两新方法签名 + style get/set 注释同步', typedOk, 'typed');
const docOk = doc.includes('## 阅读器契约扩展（#784 / #793）')
  && doc.includes('reader.highlightRules.list') && doc.includes('reader.chapter.styles')
  && doc.includes('（#793 新增，表外）')
  && doc.includes('registry **144** 点') && doc.includes('当前 registry 144')
  && doc.includes('34 条表外方法') && doc.includes('116 方法清单口径不变');
ck('s5-registry-doc-sync', '契约文档新增 #784/#793 节 + registry 144 + 表外 34 条同步', docOk, 'doc');
ck('s5-registry-doc-sync', 'known-deviations 登记 #793 C 类差异节', dev.includes('## 阅读器数据点契约扩展（#793 / 784-b，2027-01-03）') && /平台替身（C 类登记）/.test(dev), 'deviations');
const gen = spawnSync(process.execPath, [path.join(ROOT, 'scripts/gen-flutter-bus.mjs'), '--check'], { cwd: ROOT, encoding: 'utf8' });
ck('s5-registry-doc-sync', 'gen-flutter-bus --check rc=0 且 registry=144', gen.status === 0 && String(gen.stdout).includes('registry=144'), 'rc=' + gen.status + ' ' + String(gen.stdout).split('\n')[0]);

// ---- s6 边界/负向 ----
const contentSpec = specOf(rm, 'reader.chapter.content');
ck('s6-boundaries', 'reader.chapter.content 注册表 params/returns 未变',
  contentSpec !== null && contentSpec.params === 'bookUrl:string, index:int, processed?:boolean'
  && contentSpec.returns === 'object(bookUrl,index,title,content,chapterCount,processed)', contentSpec === null ? 'missing' : JSON.stringify(contentSpec));
const contentBody = functionBody(rm, 'runChapterContent');
const contentKeys = rowSetFields(contentBody, 'payload');
ck('s6-boundaries', 'reader.chapter.content 负载仍 6 字段，不含 styles/intervals',
  sameList(contentKeys, ['bookUrl', 'index', 'title', 'content', 'chapterCount', 'processed'])
  && !/styles|intervals/.test(contentBody), 'count=' + contentKeys.length);
const topicTokens = Array.from(new Set(rm.match(/READER_PROGRESS_TOPIC|[A-Z][A-Z0-9_]*_TOPIC/g) ?? []));
ck('s6-boundaries', '无新 event topic（仅 READER_PROGRESS_TOPIC，publishTopic 仍 1 处）',
  sameList(topicTokens, ['READER_PROGRESS_TOPIC']) && (rm.match(/publishTopic\(/g) ?? []).length === 1, 'tokens=' + topicTokens.join(','));
ck('s6-boundaries', 'STYLE_WRITABLE 是 stylePayload 字段集的子集（可变 ⊆ 出参）',
  styleWritable.every((f) => stylePayloadKeys.includes(f)), 'subset');
const readerSpecs = allSpecs.map((s) => s.name).filter((n) => n.startsWith('reader.'));
ck('s6-boundaries', 'reader.* 注册表恰 8 个方法（只加两条，无多余新增）', sameList([...readerSpecs].sort(), [...READER_METHODS].sort()), readerSpecs.join(','));

const failed = checks.filter((c) => !c.pass);
const passed = checks.length - failed.length;
const scenarios = Array.from(new Set(checks.map((c) => c.scenario)));
const report = { case: 'flutter-contract-784b', total: checks.length, passed, failed: failed.length, scenarios: scenarios.length, checks: AS_JSON ? checks : undefined };
if (AS_JSON) {
  process.stdout.write(JSON.stringify(report, null, 2) + '\n');
} else {
  for (const c of checks) console.log((c.pass ? 'PASS' : 'FAIL') + ' [' + c.scenario + '] ' + c.name + ' -- ' + c.detail);
  console.log('total=' + checks.length + ' passed=' + passed + ' failed=' + failed.length + ' scenarios=' + scenarios.length);
}
process.exit(failed.length === 0 ? 0 : 1);
