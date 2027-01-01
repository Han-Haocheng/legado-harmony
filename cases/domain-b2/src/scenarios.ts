// cases/domain-b2/src/scenarios.ts —— stages[1]：6 场景重放（domain 批 2 的 6 个文件）。
// 驱动逻辑与 cases/domain-b2/harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/** 原样复制，只补 import .ts 后缀并展开枚举）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');
const MODEL = join(ETS, 'domain/model');
const MANGA = join(MODEL, 'manga');
const READ = join(MODEL, 'readaloud');
const ENT = join(ETS, 'data/entities');

async function load(abs: string): Promise<any> {
  return import(pathToFileURL(abs).href);
}

const MM = await load(join(MODEL, 'MatchMode.ts'));
const BC = await load(join(MODEL, 'BookshelfConflict.ts'));
const MG = await load(join(MANGA, 'MangaSettingsRelevance.ts'));
const MT = await load(join(MANGA, 'MangaTranslation.ts'));
const MOE = await load(join(MANGA, 'MangaOcrEngine.ts'));
const MCO = await load(join(MANGA, 'MangaCloudOcr.ts'));
const MOO = await load(join(MANGA, 'MangaOcrOptions.ts'));
const MIE = await load(join(MANGA, 'MangaInpaintEngine.ts'));
const HT = await load(join(READ, 'HttpTtsCatalogDraft.ts'));
const RA = await load(join(READ, 'ReadAloudSpeechModels.ts'));
const ENG = await load(join(MODEL, 'BookContentProcessEngine.ts'));
const BCM = await load(join(MODEL, 'BookContentProcessModels.ts'));
const BCP = await load(join(ENT, 'BookContentProcess.ts'));

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

function rec(scenario: string, row: string): void {
  let box = scenarios.find((s) => s.scenario === scenario);
  if (box === undefined) {
    box = { scenario, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: row });
}

function hex4(code: number): string {
  const digits = '0123456789abcdef';
  return digits[(code >> 12) & 0xf] + digits[(code >> 8) & 0xf]
    + digits[(code >> 4) & 0xf] + digits[code & 0xf];
}

function disp(s: string): string {
  let out = '';
  for (let i = 0; i < s.length; i++) {
    const code = s.charCodeAt(i);
    if (code === 0x5c) out += '\\\\';
    else if (code === 0x0a) out += '\\n';
    else if (code === 0x0d) out += '\\r';
    else if (code === 0x09) out += '\\t';
    else if (code >= 0x20 && code < 0x7f) out += s.charAt(i);
    else out += '\\u' + hex4(code);
  }
  return out;
}

function dispOrNull(s: string | null): string {
  return s === null ? 'null' : disp(s);
}

function enumName(obj: any, value: any): string {
  for (const key of Object.keys(obj)) {
    if (!/^\d+$/.test(key) && obj[key] === value) return key;
  }
  return String(value);
}

function enumValues(obj: any, names: string[]): string {
  return names.map((n) => n + ':' + obj[n]).join(',');
}

function pct(value: number): number {
  return Math.round(value * 100);
}

function summaryFields(s: any): string {
  return [disp(s.bookUrl), disp(s.name), disp(s.author), dispOrNull(s.coverUrl), dispOrNull(s.customCoverUrl),
    disp(s.origin), disp(s.sourceName), String(s.totalChapterNum), dispOrNull(s.latestChapterTitle),
    dispOrNull(s.displayCover)].join('|');
}

function voiceFields(v: any): string {
  return [v.id, v.engineType, v.engineId, v.speakerId, v.displayName, v.traitsJson, v.emotionCatalogJson,
    v.managedBy, String(v.enabled), String(v.available), String(v.excluded), String(v.revision)].join('|');
}

function segmentFields(g: any): string {
  return [disp(g.id), g.analysisId, g.bookUrl, String(g.chapterIndex), String(g.paragraphIndex),
    String(g.start), String(g.end), String(g.chapterPosition), disp(g.text), enumName(RA.SpeechRoleType, g.roleType),
    g.characterId === null ? 'null' : disp(g.characterId), disp(g.characterName), disp(g.emotion),
    disp(g.voiceEffect), String(pct(g.confidence)), enumName(RA.SpeechResolutionSource, g.source),
    String(g.userLocked), String(g.createdAt), String(g.updatedAt)].join('|');
}

// ---------- s03 MangaSettingsRelevance helpers ----------
const MF = MG.MangaSettingField;
const PROBE_FIELDS = [MF.LOCATOR, MF.OCR_MODEL, MF.LOCAL_OCR_ENGINE, MF.CLOUD_OCR, MF.OCR_OPTIONS,
  MF.TEXT_MODEL, MF.REASONING_LEVEL, MF.INPAINT_ENGINE, MF.BUBBLE_SOURCE, MF.IMAGE_MODEL, MF.FONT_SCALE];

function mkSettings(o: any = {}): any {
  const locator = o.locator !== undefined ? o.locator : MT.MangaLocator.AI;
  const composition = o.composition !== undefined ? o.composition : MT.MangaComposition.SMART;
  const textEngine = o.textEngine !== undefined ? o.textEngine : MT.MangaTranslateEngine.AI;
  const ocrModelId = o.ocrModelId !== undefined ? o.ocrModelId : '';
  const inpaintEngine = o.inpaintEngine !== undefined ? o.inpaintEngine : MIE.MangaInpaintEngine.BUILTIN;
  const bubbleSource = o.bubbleSource !== undefined ? o.bubbleSource : MT.MangaBubbleSource.DEVICE;
  return new MT.MangaTranslationSettings(false, 3, 'ja', 'zh-CN', locator, composition, textEngine,
    '', '', '/images/edits', 1, 'off', MOE.MangaLocalOcrEngine.ML_KIT, ocrModelId,
    MCO.MangaCloudOcrProvider.BAIDU, new MOO.MangaOcrOptions(), false, inpaintEngine, bubbleSource);
}

function mangaRows(label: string, relevance: any): void {
  const s = 's03_manga_settings_relevance';
  const ignored = Array.from(relevance.ignored.entries())
    .map(([k, v]: any) => [enumName(MF, k), enumName(MG.MangaSettingReason, v)])
    .sort((a: any, b: any) => (a[0] < b[0] ? -1 : (a[0] > b[0] ? 1 : 0)))
    .map((p: any) => p[0] + ':' + p[1]).join(',');
  const degraded = Array.from(relevance.degraded.entries())
    .map(([k, v]: any) => [enumName(MF, k), enumName(MG.MangaSettingReason, v)])
    .sort((a: any, b: any) => (a[0] < b[0] ? -1 : (a[0] > b[0] ? 1 : 0)))
    .map((p: any) => p[0] + ':' + p[1]).join(',');
  rec(s, label + '.ignored=' + ignored);
  rec(s, label + '.degraded=' + degraded);
  rec(s, label + '.isActive=' + PROBE_FIELDS.map((f: any) => enumName(MF, f) + ':' + String(relevance.isActive(f))).join(','));
  const inactive = Array.from(relevance.inactiveOf(PROBE_FIELDS).entries())
    .map(([r, fields]: any) => enumName(MG.MangaSettingReason, r) + ':'
      + fields.map((f: any) => enumName(MF, f)).join('+')).join(';');
  rec(s, label + '.inactiveOf=' + inactive);
  const degradedBuckets = Array.from(relevance.degradedOf(PROBE_FIELDS).entries())
    .map(([r, fields]: any) => enumName(MG.MangaSettingReason, r) + ':'
      + fields.map((f: any) => enumName(MF, f)).join('+')).join(';');
  rec(s, label + '.degradedOf=' + degradedBuckets);
}

// ---------- s06 BookContentProcessEngine helpers ----------
function buildAnchorJson(selectedText: string, chapterPosition: number | null = null, chapterIndex: number = 0,
  contextBefore: string = '', contextAfter: string = '', normalizedTextHash: string = ''): string {
  return JSON.stringify({ chapterIndex, chapterPosition, selectedText, contextBefore, contextAfter, normalizedTextHash });
}

function buildActionJson(type: string, replacement: string | null = null, text: string | null = null): string {
  return JSON.stringify({ type, replacement, text });
}

function proc(id: string, anchorJson: string, actionJson: string = '', kind: string = 'replace',
  enabled: boolean = true, status: number = 1, stage: string = 'content'): any {
  const p = new BCP.BookContentProcess();
  p.id = id;
  p.bookUrl = 'book-1';
  p.kind = kind;
  p.stage = stage;
  p.anchorJson = anchorJson;
  p.actionJson = actionJson;
  p.enabled = enabled;
  p.status = status;
  return p;
}

function applyRow(tag: string, content: string, processes: any[]): void {
  const calls: string[] = [];
  const result = ENG.BookContentProcessEngine.apply(content, processes,
    (start: number, end: number, repl: string) => { calls.push(start + ':' + end + ':' + disp(repl)); });
  rec('s06_book_content_process_engine', tag + '=text:' + disp(result.text)
    + '|effective:' + result.effectiveProcesses.map((p: any) => p.id).join('+')
    + '|calls:' + calls.join(','));
}

function anchorOf(chapterIndex: number, selectedText: string, chapterPosition: number | null = null): any {
  return new BCM.TextProcessAnchor(chapterIndex, selectedText, '', chapterPosition, '', '');
}

function rangeRow(tag: string, content: string, a: any): void {
  const r = ENG.BookContentProcessEngine.resolveRange(content, a);
  rec('s06_book_content_process_engine', tag + '=' + (r === null ? 'null' : r.start + '..' + r.endInclusive));
}

function normRow(tag: string, input: string): void {
  rec('s06_book_content_process_engine', 'normalize.' + tag + '=' + disp(ENG.BookContentProcessEngine.normalizeProcessText(input)));
}

function textOrNull(value: string | null): string {
  return value === null ? 'null' : disp(value);
}

function mkVoice(id: string, displayName: string): any {
  const v = new RA.ReadAloudVoice();
  v.id = id;
  v.engineType = 'http';
  v.engineId = 'e1';
  v.speakerId = 's1';
  v.displayName = displayName;
  return v;
}

async function main(): Promise<void> {
  // s01 MatchMode
  {
    rec('s01_match_mode', 'value.DEFAULT=' + MM.MatchMode.DEFAULT);
    rec('s01_match_mode', 'value.EXACT=' + MM.MatchMode.EXACT);
    for (const v of [-1, 0, 1, 2, 99]) {
      const got = MM.MatchMode.of(v);
      rec('s01_match_mode', 'of(' + v + ')=' + (got === MM.MatchMode.EXACT ? 'EXACT' : 'DEFAULT'));
    }
  }
  // s02 BookshelfConflict
  {
    const a = new BC.ConflictBookSummary('u1', '书一', '作者甲', 'coverA', 'customA', 'o1', '源一', 12, '第一章');
    const b = new BC.ConflictBookSummary('u2', '书二', '', 'coverB', '   ', 'o2', '源二');
    const c = new BC.ConflictBookSummary('u3', '书三', '', null, null, 'o3', '源三');
    const d = new BC.ConflictBookSummary('u4', '书四', '', '', null, 'o4', '源四');
    const e = new BC.ConflictBookSummary('u5', '书五', '', 'coverE', '', 'o5', '源五');
    rec('s02_bookshelf_conflict', 'a=' + summaryFields(a));
    rec('s02_bookshelf_conflict', 'b=' + summaryFields(b));
    rec('s02_bookshelf_conflict', 'c=' + summaryFields(c));
    rec('s02_bookshelf_conflict', 'd=' + summaryFields(d));
    rec('s02_bookshelf_conflict', 'e=' + summaryFields(e));
    const conflict = new BC.BookshelfConflict(a, [b, c]);
    rec('s02_bookshelf_conflict', 'conflict.incoming=' + summaryFields(conflict.incoming));
    rec('s02_bookshelf_conflict', 'conflict.candidates=' + conflict.candidates.length + ':'
      + conflict.candidates.map((x: any) => summaryFields(x)).join(';'));
  }
  // s03 MangaSettingsRelevance
  {
    mangaRows('default', MG.MangaSettingsRelevance.of(mkSettings(), new MG.MangaProductCapabilities(true)));
    mangaRows('aiPage', MG.MangaSettingsRelevance.of(mkSettings({ composition: MT.MangaComposition.AI_PAGE }), new MG.MangaProductCapabilities(true)));
    mangaRows('localPatchGoogle', MG.MangaSettingsRelevance.of(mkSettings({ locator: MT.MangaLocator.LOCAL, composition: MT.MangaComposition.PATCH, textEngine: MT.MangaTranslateEngine.GOOGLE, ocrModelId: 'm1' }), new MG.MangaProductCapabilities(true)));
    mangaRows('cloudAiRepairFollow', MG.MangaSettingsRelevance.of(mkSettings({ locator: MT.MangaLocator.CLOUD, composition: MT.MangaComposition.AI_REPAIR, textEngine: MT.MangaTranslateEngine.FOLLOW_SETTINGS, ocrModelId: 'm1' }), new MG.MangaProductCapabilities(true)));
    mangaRows('aiRegionFused', MG.MangaSettingsRelevance.of(mkSettings({ composition: MT.MangaComposition.AI_REGION }), new MG.MangaProductCapabilities(true)));
    mangaRows('aiPatchOcrExplicit', MG.MangaSettingsRelevance.of(mkSettings({ composition: MT.MangaComposition.PATCH, ocrModelId: 'm2' }), new MG.MangaProductCapabilities(true)));
    mangaRows('localSmartFollow', MG.MangaSettingsRelevance.of(mkSettings({ locator: MT.MangaLocator.LOCAL, composition: MT.MangaComposition.SMART, textEngine: MT.MangaTranslateEngine.FOLLOW_SETTINGS }), new MG.MangaProductCapabilities(true)));
    const storedLocal = mkSettings({ locator: MT.MangaLocator.LOCAL, inpaintEngine: MIE.MangaInpaintEngine.LAMA, bubbleSource: MT.MangaBubbleSource.DEVICE });
    mangaRows('noLocalEngineDegraded', MG.MangaSettingsRelevance.of(mkSettings(), new MG.MangaProductCapabilities(false), storedLocal));
    const storedClean = mkSettings({ inpaintEngine: MIE.MangaInpaintEngine.BUILTIN, bubbleSource: MT.MangaBubbleSource.AI });
    mangaRows('noLocalEngineClean', MG.MangaSettingsRelevance.of(mkSettings(), new MG.MangaProductCapabilities(false), storedClean));
    mangaRows('noLocalEngineDefaultStored', MG.MangaSettingsRelevance.of(mkSettings(), new MG.MangaProductCapabilities(false)));
    mangaRows('aiPageNoLocal', MG.MangaSettingsRelevance.of(mkSettings({ composition: MT.MangaComposition.AI_PAGE }), new MG.MangaProductCapabilities(false), storedLocal));
    mangaRows('aiRegionNoLocal', MG.MangaSettingsRelevance.of(mkSettings({ composition: MT.MangaComposition.AI_REGION }), new MG.MangaProductCapabilities(false), storedLocal));
  }
  // s04 HttpTtsCatalogDraft
  {
    const empty = new HT.HttpTtsCatalogDraft();
    rec('s04_http_tts_catalog_draft', 'empty=' + String(empty.isEmpty));
    const sp1 = new HT.HttpTtsSpeakerDraft();
    sp1.speakerName = 'speakerA';
    sp1.toneID = 'tone1';
    rec('s04_http_tts_catalog_draft', 'speakerDefault=' + disp(sp1.speakerName) + '|' + disp(sp1.toneID) + '|' + sp1.tags.join('+'));
    const sp2 = new HT.HttpTtsSpeakerDraft();
    sp2.speakerName = 'speakerB';
    sp2.toneID = 'tone2';
    sp2.tags = ['t1', 't2'];
    rec('s04_http_tts_catalog_draft', 'speakerTags=' + disp(sp2.speakerName) + '|' + disp(sp2.toneID) + '|' + sp2.tags.join('+'));
    const em = new HT.HttpTtsEmotionDraft('开心', 'happy');
    rec('s04_http_tts_catalog_draft', 'emotion=' + disp(em.emotionName) + '|' + disp(em.emotionTag));
    const d1 = new HT.HttpTtsCatalogDraft();
    d1.speakers.push(sp1);
    rec('s04_http_tts_catalog_draft', 'draft1=' + String(d1.isEmpty) + '|' + d1.speakers.length + '|' + d1.emotions.length);
    const d2 = new HT.HttpTtsCatalogDraft();
    d2.emotions.push(em);
    rec('s04_http_tts_catalog_draft', 'draft2=' + String(d2.isEmpty) + '|' + d2.speakers.length + '|' + d2.emotions.length);
    const d3 = new HT.HttpTtsCatalogDraft();
    d3.speakers.push(sp1);
    d3.speakers.push(sp2);
    d3.emotions.push(em);
    d3.emotions.push(new HT.HttpTtsEmotionDraft('难过', 'sad'));
    rec('s04_http_tts_catalog_draft', 'draft3=' + String(d3.isEmpty) + '|' + d3.speakers.length + '|' + d3.emotions.length);
    rec('s04_http_tts_catalog_draft', 'draft3.emotion1=' + disp(d3.emotions[1].emotionName) + '|' + disp(d3.emotions[1].emotionTag));
  }
  // s05 ReadAloudSpeechModels
  {
    const s = 's05_readaloud_speech_models';
    rec(s, 'SpeechRoleType.values=' + enumValues(RA.SpeechRoleType, ['Narrator', 'Character', 'Thought', 'Unknown']));
    for (const v of ['narrator', 'character', 'thought', 'unknown', 'Narrator', 'bogus', '']) {
      rec(s, 'SpeechRoleType.fromStorage(' + disp(v) + ')=' + enumName(RA.SpeechRoleType, RA.speechRoleTypeFromStorage(v)));
    }
    rec(s, 'SpeechResolutionSource.values=' + enumValues(RA.SpeechResolutionSource, ['Rule', 'Local', 'Ai', 'User', 'Fallback']));
    for (const v of ['rule', 'local', 'ai', 'user', 'fallback', 'bogus', '', 'Rule']) {
      rec(s, 'SpeechResolutionSource.fromStorage(' + disp(v) + ')=' + enumName(RA.SpeechResolutionSource, RA.speechResolutionSourceFromStorage(v)));
    }
    rec(s, 'SpeechAnalysisStatus.values=' + enumValues(RA.SpeechAnalysisStatus, ['Pending', 'Running', 'Success', 'Partial', 'Failed']));
    for (const v of ['pending', 'running', 'success', 'partial', 'failed', 'bogus', '']) {
      rec(s, 'SpeechAnalysisStatus.fromStorage(' + disp(v) + ')=' + enumName(RA.SpeechAnalysisStatus, RA.speechAnalysisStatusFromStorage(v)));
    }
    rec(s, 'SpeechAnalysisMode.values=' + enumValues(RA.SpeechAnalysisMode, ['Rule', 'RuleWithAi', 'AiUnderstanding']));
    for (const v of ['rule', 'rule_with_ai', 'ai_understanding', 'bogus', '']) {
      rec(s, 'SpeechAnalysisMode.fromStorage(' + disp(v) + ')=' + enumName(RA.SpeechAnalysisMode, RA.speechAnalysisModeFromStorage(v)));
    }
    rec(s, 'ReadAloudVoice.constants=' + [RA.ReadAloudVoice.ENGINE_SYSTEM, RA.ReadAloudVoice.ENGINE_HTTP,
      RA.ReadAloudVoice.ENGINE_CLOUD, RA.ReadAloudVoice.MANAGED_BY_USER, RA.ReadAloudVoice.MANAGED_BY_CONFIGURED_TTS,
      RA.ReadAloudVoice.MANAGED_BY_HTTP_SOURCE_CATALOG].join('|'));
    const vDefault = new RA.ReadAloudVoice();
    vDefault.id = 'v1';
    vDefault.engineType = 'http';
    vDefault.engineId = 'e1';
    vDefault.speakerId = 's1';
    vDefault.displayName = 'V1';
    rec(s, 'voice.default=' + voiceFields(vDefault));
    const v2 = mkVoice('v2', 'V2');
    const v = v2.clone();
    v.traitsJson = '["a"]';
    v.emotionCatalogJson = '["e"]';
    v.managedBy = RA.ReadAloudVoice.MANAGED_BY_HTTP_SOURCE_CATALOG;
    v.enabled = false;
    v.available = false;
    v.excluded = true;
    v.revision = 5;
    v.createdAt = 100;
    v.updatedAt = 200;
    const copy = v.clone();
    const changed = v.clone();
    changed.displayName = 'V3';
    rec(s, 'voice.copy=' + voiceFields(copy));
    rec(s, 'voice.changedDisplayName=' + disp(changed.displayName));
    rec(s, 'voice.copyIndependent=' + String(copy.displayName === 'V2' && changed.displayName === 'V3' && copy.excluded));
    const sel = new RA.ReadAloudEngineSelection();
    sel.engineType = 'system';
    sel.engineId = 'e1';
    rec(s, 'engineSelection.default=' + [sel.engineType, sel.engineId, sel.speakerId, sel.displayName].join('|'));
    const ceDefault = new RA.VoiceCatalogEntry('http', 'e1', '', 'N1');
    rec(s, 'catalogEntry.default=' + [ceDefault.engineType, ceDefault.engineId, ceDefault.speakerId,
      ceDefault.displayName, ceDefault.traitsJson, ceDefault.emotionCatalogJson,
      String(ceDefault.sourceRevision), ceDefault.managedBy].join('|'));
    const ceExplicit = new RA.VoiceCatalogEntry('http', 'e2', 's2', 'N2', 'T', 'E', 9, RA.ReadAloudVoice.MANAGED_BY_HTTP_SOURCE_CATALOG);
    rec(s, 'catalogEntry.explicit=' + [ceExplicit.engineType, ceExplicit.engineId, ceExplicit.speakerId,
      ceExplicit.displayName, ceExplicit.traitsJson, ceExplicit.emotionCatalogJson,
      String(ceExplicit.sourceRevision), ceExplicit.managedBy].join('|'));
    rec(s, 'bookVoiceBinding.constants=' + [RA.BookVoiceBinding.SUBJECT_CHARACTER, RA.BookVoiceBinding.SUBJECT_NARRATOR,
      RA.BookVoiceBinding.SUBJECT_UNKNOWN_MALE, RA.BookVoiceBinding.SUBJECT_UNKNOWN_FEMALE,
      RA.BookVoiceBinding.SUBJECT_MALE_LEAD, RA.BookVoiceBinding.SUBJECT_FEMALE_LEAD,
      RA.BookVoiceBinding.SUBJECT_MALE_SUPPORTING, RA.BookVoiceBinding.SUBJECT_FEMALE_SUPPORTING,
      RA.BookVoiceBinding.SUBJECT_UNKNOWN, RA.BookVoiceBinding.SOURCE_USER, RA.BookVoiceBinding.SOURCE_AUTO,
      RA.BookVoiceBinding.SOURCE_IMPORT].join('|'));
    const bvb = new RA.BookVoiceBinding();
    bvb.bookUrl = 'u';
    bvb.subjectType = 'character';
    bvb.subjectId = 'c1';
    bvb.voiceId = 'v1';
    rec(s, 'bookVoiceBinding.default=' + [bvb.bookUrl, bvb.subjectType, bvb.subjectId, bvb.voiceId,
      String(bvb.locked), bvb.source, String(pct(bvb.confidence))].join('|'));
    const analysis = new RA.ChapterSpeechAnalysis();
    analysis.id = 'a1';
    analysis.bookUrl = 'u';
    analysis.chapterIndex = 3;
    analysis.contentHash = 'h';
    analysis.resolverVersion = 'r';
    analysis.characterRevision = 'c';
    analysis.status = RA.SpeechAnalysisStatus.Pending;
    rec(s, 'analysis.default=' + [analysis.id, analysis.bookUrl, String(analysis.chapterIndex),
      analysis.contentHash, analysis.resolverVersion, analysis.characterRevision,
      enumName(RA.SpeechAnalysisStatus, analysis.status), analysis.error].join('|'));
    const seg = new RA.ChapterSpeechSegment();
    seg.id = 'g1';
    seg.analysisId = 'a1';
    seg.bookUrl = 'u';
    seg.chapterIndex = 3;
    seg.paragraphIndex = 2;
    seg.start = 4;
    seg.end = 8;
    seg.chapterPosition = 10;
    seg.text = '正文';
    seg.roleType = RA.SpeechRoleType.Narrator;
    seg.source = RA.SpeechResolutionSource.Rule;
    seg.createdAt = 0;
    seg.updatedAt = 0;
    rec(s, 'segment.default=' + segmentFields(seg));
    const seg2 = new RA.ChapterSpeechSegment();
    seg2.id = 'g2';
    seg2.analysisId = 'a1';
    seg2.bookUrl = 'u';
    seg2.chapterIndex = 3;
    seg2.paragraphIndex = 2;
    seg2.start = 4;
    seg2.end = 9;
    seg2.chapterPosition = 10;
    seg2.text = '台词';
    seg2.roleType = RA.SpeechRoleType.Character;
    seg2.characterId = 'c1';
    seg2.characterName = '角色';
    seg2.emotion = 'happy';
    seg2.voiceEffect = 'fx';
    seg2.confidence = 0.75;
    seg2.source = RA.SpeechResolutionSource.Local;
    seg2.userLocked = true;
    seg2.createdAt = 0;
    seg2.updatedAt = 0;
    rec(s, 'segment.explicit=' + segmentFields(seg2));
    const para = new RA.CanonicalSpeechParagraph(2, '文本', 10);
    rec(s, 'paragraph=' + [String(para.index), disp(para.text), String(para.chapterPosition)].join('|'));
    const draft = new RA.SpeechSegmentDraft();
    draft.paragraphIndex = 1;
    draft.start = 2;
    draft.end = 5;
    draft.chapterPosition = 7;
    draft.text = 'abc';
    draft.roleType = RA.SpeechRoleType.Character;
    draft.confidence = 0.5;
    rec(s, 'segmentDraft.default=' + [String(draft.paragraphIndex), String(draft.start),
      String(draft.end), String(draft.chapterPosition), disp(draft.text), enumName(RA.SpeechRoleType, draft.roleType),
      String(pct(draft.confidence)), disp(draft.emotion), enumName(RA.SpeechResolutionSource, draft.source)].join('|'));
    const emptySel = new RA.SpeechVoiceSelection();
    rec(s, 'voiceSelection.default=' + textOrNull(emptySel.voice === null ? null : emptySel.voice.id) + '|' + emptySel.fallbackVoices.length);
    const selExplicit = new RA.SpeechVoiceSelection(v2, [v2]);
    rec(s, 'voiceSelection.explicit=' + textOrNull(selExplicit.voice === null ? null : selExplicit.voice.id) + '|'
      + selExplicit.fallbackVoices.length + '|' + selExplicit.fallbackVoices.map((x: any) => x.id).join('+'));
    const item = new RA.SpeechPlanItem();
    item.segment = seg;
    item.voice = v2;
    item.fallbackVoices = [v2];
    rec(s, 'planItem=' + [seg.id, textOrNull(v2.id), String(item.fallbackVoices.length),
      textOrNull(item.characterPerformance === null ? null : item.characterPerformance.characterId),
      disp(item.soundEffect)].join('|'));
    const profile = new RA.CharacterPerformanceProfile();
    profile.characterId = 'c1';
    rec(s, 'performanceProfile.default=' + [profile.characterId, disp(profile.role), profile.voiceGender,
      profile.voiceAgeBand, disp(profile.personality), String(profile.updatedAt)].join('|'));
    const speaker = new RA.SpeakerCharacter('c1', '甲乙');
    rec(s, 'speakerCharacter.default=' + [speaker.id, disp(speaker.name), String(speaker.aliases.length),
      disp(speaker.role), speaker.voiceGender, speaker.voiceAgeBand, String(speaker.updatedAt)].join('|'));
    const result = new RA.ChapterSpeechAnalysisResult(analysis, [seg], false, [profile]);
    rec(s, 'analysisResult=' + [result.analysis.id, String(result.segments.length), String(result.fromCache),
      String(result.characterPerformances.length),
      result.characterPerformances.map((p: any) => p.characterId).join('+')].join('|'));
  }
  // s06 BookContentProcessEngine
  {
    applyRow('emptyContent', '', [proc('p1', buildAnchorJson('a', 0), buildActionJson('replace', 'b'))]);
    applyRow('emptyProcesses', 'a', []);
    applyRow('replace', 'hello world', [proc('p1', buildAnchorJson('world', 6), buildActionJson('replace', 'there'))]);
    applyRow('delete', 'hello world', [proc('p1', buildAnchorJson('world', 6), buildActionJson('delete'))]);
    applyRow('insertBefore', 'hello world', [proc('p1', buildAnchorJson('world', 6), buildActionJson('insert_before', null, 'big '))]);
    applyRow('insertAfter', 'hello world', [proc('p1', buildAnchorJson('world', 6), buildActionJson('insert_after', null, '!'))]);
    applyRow('replaceNormalized', 'hello world', [proc('p1', buildAnchorJson('world', 6), buildActionJson('replace', '  new\n  line  '))]);
    applyRow('disabled', 'hello world', [proc('p1', buildAnchorJson('world', 6), buildActionJson('replace', 'X'), 'replace', false)]);
    applyRow('statusDisabled', 'hello world', [proc('p1', buildAnchorJson('world', 6), buildActionJson('replace', 'X'), 'replace', true, 2)]);
    applyRow('stageStyle', 'hello world', [proc('p1', buildAnchorJson('world', 6), buildActionJson('replace', 'X'), 'replace', true, 1, 'style')]);
    applyRow('noMatch', 'hello world', [proc('p1', buildAnchorJson('absent', 0), buildActionJson('replace', 'X'))]);
    applyRow('nearestOccurrence', 'cat dog cat bird cat', [proc('p1', buildAnchorJson('cat', 10), buildActionJson('replace', 'X'))]);
    applyRow('nullPosition', 'cat dog cat bird cat', [proc('p1', buildAnchorJson('cat', null), buildActionJson('replace', 'X'))]);
    applyRow('normalizedWhitespace', 'Hello   World  again', [proc('p1', buildAnchorJson('Hello World', 0), buildActionJson('replace', 'X'))]);
    applyRow('deleteMultiple', 'aXbXc', [proc('p1', buildAnchorJson('X', 0), buildActionJson('delete')), proc('p2', buildAnchorJson('X', 0), buildActionJson('delete'))]);
    applyRow('sequence', 'a b c', [proc('p1', buildAnchorJson('b', 2), buildActionJson('replace', 'B')), proc('p2', buildAnchorJson('B', 2), buildActionJson('insert_after', null, '!'))]);
    applyRow('underline', 'alpha beta', [proc('p1', buildAnchorJson('beta', 6), '', 'user_underline')]);
    applyRow('highlightBlank', 'alpha beta', [proc('p1', buildAnchorJson('   ', 0), '', 'user_highlight')]);
    applyRow('underlineUseHtml', 'x <usehtml> y', [proc('p1', buildAnchorJson('zzz', 0), '', 'user_underline')]);
    applyRow('highlightNoMatch', 'alpha beta', [proc('p1', buildAnchorJson('gamma', 5), '', 'user_highlight')]);
    applyRow('badAnchorJson', 'abc', [proc('p1', '{oops', buildActionJson('replace', 'X'))]);
    applyRow('badActionJson', 'abc', [proc('p1', buildAnchorJson('b', 1), '{oops')]);
    applyRow('unknownAction', 'abc', [proc('p1', buildAnchorJson('b', 1), buildActionJson('move', 'X'))]);
    applyRow('anchorWithSurroundingSpaces', 'abc target def', [proc('p1', buildAnchorJson('  target  ', 0), buildActionJson('replace', 'T'))]);
    applyRow('actionReplaceEmpty', 'abc', [proc('p1', buildAnchorJson('b', 0), buildActionJson('replace', ''))]);
    applyRow('deleteWhitespaceNormalized', 'a  b', [proc('p1', buildAnchorJson('a b', 0), buildActionJson('delete'))]);
    rangeRow('resolve.hit', 'foo bar foo baz foo', anchorOf(0, 'foo', 9));
    rangeRow('resolve.null', 'foo', anchorOf(0, 'bar', null));
    rangeRow('resolve.trim', 'abc target def', anchorOf(0, '  target  ', null));
    rangeRow('resolve.normalized', 'Hello   World  again', anchorOf(0, 'Hello World', 0));
    rangeRow('resolve.emptyText', 'abc', anchorOf(0, '   ', 0));
    normRow('basic', '  a  \n  b  ');
    normRow('fullwidth', '\t a \t\n\u3000b\u3000');
    normRow('nul', 'a\u0000b');
    normRow('nbsp', '\u00A0a\u00A0');
    normRow('emspace', '\u2003a\u2003');
    normRow('linesep', '\u2028a\u2028');
    normRow('trailingNewline', '\na\n');
    normRow('crlf', 'a\r\nb');
    normRow('empty', '');
    normRow('spaces', '   ');
    normRow('blankLine', 'a\n\nb');
    normRow('fullwidthBoth', '\u3000a\u3000');
    normRow('spaceThenNbsp', ' a\u00A0');
  }

  const target = join(REPO, 'out', 'case', 'domain-b2', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: { scenario: string; pages: { text: string }[] }) => n + s.pages.length, 0),
    target,
  }) + '\n');
}

await main();
