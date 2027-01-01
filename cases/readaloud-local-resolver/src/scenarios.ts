// cases/readaloud-local-resolver/src/scenarios.ts —— stages[1]：15 场景重放（LocalCharacterSpeakerResolver）。
// 驱动逻辑与 cases/local-character-resolver/harness/Main.kt 逐场景同构；被测逻辑只在产品真身
// help/readaloud/resolve/LocalCharacterSpeakerResolver.ets。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
const ets = 'file://' + TREE + '/entry/src/main/ets';

const TYPES = await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts');
const RESOLVER_MOD = await import(ets + '/help/readaloud/resolve/LocalCharacterSpeakerResolver.ts');
const USE = await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts');

const CanonicalSpeechParagraph = TYPES.CanonicalSpeechParagraph;
const ChapterSpeechSegment = TYPES.ChapterSpeechSegment;
const SpeechRoleType = TYPES.SpeechRoleType;
const SpeechResolutionSource = TYPES.SpeechResolutionSource;
const LocalCharacterSpeakerResolver = RESOLVER_MOD.LocalCharacterSpeakerResolver;
const SpeakerCharacter = USE.SpeakerCharacter;

class ScenarioRows {
  readonly scenario: string;
  readonly pages: { text: string }[];

  constructor(scenario: string) {
    this.scenario = scenario;
    this.pages = [];
  }
}

const scenarios: ScenarioRows[] = [];

function rec(scenario: string, row: string): void {
  for (const item of scenarios) {
    if (item.scenario === scenario) {
      item.pages.push({ text: row });
      return;
    }
  }
  const created: ScenarioRows = new ScenarioRows(scenario);
  created.pages.push({ text: row });
  scenarios.push(created);
}

function hex4(value: number): string {
  const digits: string = '0123456789abcdef';
  return '' + digits[(value >> 12) & 0xf] + digits[(value >> 8) & 0xf] +
    digits[(value >> 4) & 0xf] + digits[value & 0xf];
}

function esc(s: string): string {
  let out: string = '';
  for (let i: number = 0; i < s.length; i = i + 1) {
    const code: number = s.charCodeAt(i);
    const c: string = s.charAt(i);
    if (c === '"') out = out + '\\"';
    else if (c === '\\') out = out + '\\\\';
    else if (code === 0x0a) out = out + '\\n';
    else if (code === 0x0d) out = out + '\\r';
    else if (code === 0x09) out = out + '\\t';
    else if (code < 0x20 || code === 0x7f) out = out + '\\u' + hex4(code);
    else out = out + c;
  }
  return out;
}

function pct(value: number): number {
  return Math.floor(value * 100 + 0.5);
}

function segment(id: string, paragraphIndex: number, start: number, end: number, chapterPosition: number,
  text: string, roleType: string, characterId: string | null, characterName: string, confidence: number,
  userLocked: boolean): any {
  const seg = new ChapterSpeechSegment();
  seg.id = id;
  seg.analysisId = 'analysis-1';
  seg.bookUrl = 'book://fixture';
  seg.chapterIndex = 0;
  seg.paragraphIndex = paragraphIndex;
  seg.start = start;
  seg.end = end;
  seg.chapterPosition = chapterPosition;
  seg.text = text;
  seg.roleType = roleType;
  seg.characterId = characterId;
  seg.characterName = characterName;
  seg.emotion = '';
  seg.voiceEffect = '';
  seg.confidence = confidence;
  seg.source = SpeechResolutionSource.Rule;
  seg.userLocked = userLocked;
  seg.createdAt = 0;
  seg.updatedAt = 0;
  return seg;
}

function character(id: string, name: string, aliases: string[]): any {
  return new SpeakerCharacter(id, name, aliases, '', 'unknown', 'unknown', 0);
}

function paragraph(index: number, text: string, chapterPosition: number): any {
  return new CanonicalSpeechParagraph(index, text, chapterPosition);
}

function run(scenario: string, label: string, paragraphs: any[], segments: any[], characters: any[]): void {
  const resolved: any[] = LocalCharacterSpeakerResolver.resolve(paragraphs, segments, characters);
  rec(scenario, 'case=' + label + ' in=' + segments.length + ' chars=' + characters.length + ' n=' + resolved.length);
  for (let i: number = 0; i < resolved.length; i = i + 1) {
    const item: any = resolved[i];
    rec(
      scenario,
      'i=' + i + ' id=' + item.id +
        ' p=' + item.paragraphIndex +
        ' s=' + item.start +
        ' e=' + item.end +
        ' role=' + item.roleType +
        ' chId=' + (item.characterId === null ? '<null>' : item.characterId) +
        ' chName=[' + esc(item.characterName) + ']' +
        ' conf=' + pct(item.confidence) +
        ' src=' + item.source +
        ' locked=' + (item.userLocked ? '1' : '0') +
        ' text=[' + esc(item.text) + ']',
    );
  }
}

function main(): void {
  const zhang: any = character('c1', '\u5f20\u4e09', []);
  const li: any = character('c2', '\u674e\u56db', ['\u201c\u56db\u54e5\u201d']);
  const p0: any = paragraph(0, '\u5f20\u4e09\uff1a\u201c\u4f60\u597d\u3002\u201d', 0);
  const characterRole = SpeechRoleType.Character;
  const thoughtRole = SpeechRoleType.Thought;
  const narratorRole = SpeechRoleType.Narrator;

  // s01 片段为空
  run('s01_empty_segments', 'empty_segments',
    [paragraph(0, '\u5f20\u4e09\uff1a\u201c\u4f60\u597d\u3002\u201d', 0)], [], [zhang]);
  // s02 角色表为空
  run('s02_empty_characters', 'empty_characters',
    [p0], [segment('s1', 0, 3, 8, 3, '\u201c\u4f60\u597d\u3002\u201d', characterRole, null, '', 0, false)], []);
  // s03 冒号提示语在前
  run('s03_before_colon', 'before_colon',
    [p0], [segment('s1', 0, 3, 8, 3, '\u201c\u4f60\u597d\u3002\u201d', characterRole, null, '', 0, false)], [zhang]);
  // s04 说话动词 + 逗号在前
  run('s04_before_verb', 'before_verb',
    [paragraph(0, '\u5f20\u4e09\u8bf4\u9053\uff0c\u8d70\u4e86\u3002', 0)],
    [segment('s1', 0, 5, 8, 5, '\u8d70\u4e86\u3002', characterRole, null, '', 0, false)], [zhang]);
  // s05 心声片段
  run('s05_thought', 'thought',
    [paragraph(0, '\u5f20\u4e09\u5fc3\u60f3\uff0c\u540e\u9762\u4ec0\u4e48\u90fd\u6ca1\u6709\u3002', 0)],
    [segment('s1', 0, 6, 11, 6, '\u540e\u9762\u4ec0\u4e48\u90fd\u6ca1', thoughtRole, null, '', 0, false)], [zhang]);
  // s06 后置提示语
  run('s06_after', 'after',
    [paragraph(0, '\u201c\u4f60\u597d\u3002\u201d\u5f20\u4e09\u8bf4\u9053', 0)],
    [segment('s1', 0, 0, 6, 0, '\u201c\u4f60\u597d\u3002\u201d', characterRole, null, '', 0, false)], [zhang]);
  // s07 同名候选人两人
  run('s07_ambiguous', 'ambiguous',
    [p0], [segment('s1', 0, 3, 8, 3, '\u201c\u4f60\u597d\u3002\u201d', characterRole, null, '', 0, false)],
    [zhang, character('c9', '\u5f20\u4e09', [])]);
  // s08 用户锁定
  run('s08_user_locked', 'user_locked',
    [p0], [segment('s1', 0, 3, 8, 3, '\u201c\u4f60\u597d\u3002\u201d', characterRole, null, '', 0, true)], [zhang]);
  // s09 已有角色
  run('s09_has_character', 'has_character',
    [p0], [segment('s1', 0, 3, 8, 3, '\u201c\u4f60\u597d\u3002\u201d', characterRole, 'c2', '\u674e\u56db', 0.8, false)],
    [zhang]);
  // s10 旁白片段
  run('s10_narrator', 'narrator',
    [p0], [segment('s1', 0, 3, 8, 3, '\u201c\u4f60\u597d\u3002\u201d', narratorRole, null, '', 0, false)], [zhang]);
  // s11 段落缺失
  run('s11_missing_paragraph', 'missing_paragraph',
    [p0], [segment('s1', 7, 3, 8, 3, '\u201c\u4f60\u597d\u3002\u201d', characterRole, null, '', 0, false)], [zhang]);
  // s12 别名归一化
  run('s12_alias_normalized', 'alias_normalized',
    [paragraph(0, '\u56db\u54e5\uff1a\u6765\u4e86\u3002', 0)],
    [segment('s1', 0, 3, 6, 3, '\u6765\u4e86\u3002', characterRole, null, '', 0, false)], [li, zhang]);
  // s13 别名前有字母
  run('s13_negative_prefix', 'negative_prefix',
    [paragraph(0, '\u8001\u5f20\u4e09\uff1a\u6765\u4e86\u3002', 0)],
    [segment('s1', 0, 4, 7, 4, '\u6765\u4e86\u3002', characterRole, null, '', 0, false)], [zhang]);
  // s14 原置信度更高
  run('s14_confidence_keep', 'confidence_keep',
    [p0], [segment('s1', 0, 3, 8, 3, '\u201c\u4f60\u597d\u3002\u201d', characterRole, null, '', 0.98, false)], [zhang]);
  // s15 名字命中
  run('s15_name_only', 'name_only',
    [paragraph(0, '\u674e\u56db\uff1a\u201c\u55ef\u3002\u201d', 0)],
    [segment('s1', 0, 3, 6, 3, '\u201c\u55ef\u3002\u201d', characterRole, null, '', 0, false)], [li]);

  const target = join(REPO, 'out', 'case', 'readaloud-local-resolver', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-local-resolver'), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: ScenarioRows) => n + s.pages.length, 0), target }) + '\n');
}

main();
