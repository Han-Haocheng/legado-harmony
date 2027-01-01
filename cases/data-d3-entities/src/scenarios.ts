// cases/data-d3-entities/src/scenarios.ts —— data 层批 D3（实体收口 5 件）重放：
// 与 harness/Main.kt 逐场景/逐项同构；被测逻辑 = .tmp/tree 下的产品 .ets 真身（转 .ts）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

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

function fmt(v: any): string {
  if (v === null || v === undefined) return 'null';
  if (Array.isArray(v)) return '[' + v.map(fmt).join(',') + ']';
  return String(v);
}

function dumpEntity(obj: any): string {
  const cls = obj.constructor;
  const keys = Object.keys(obj);
  const parts = keys.map((k: string) => {
    const v = obj[k];
    const text = (k === 'createdAt' || k === 'updatedAt') && typeof v === 'number' && v > 1000000000000 ? 'now' : fmt(v);
    return k + '=' + text;
  });
  return cls.name + '|' + parts.join('|');
}

function dumpCompanion(cls: any): string {
  const keys = Object.keys(cls).filter((k: string) => !k.startsWith('$'));
  return 'companion|' + cls.name + '|' + keys.map((k: string) => k + '=' + fmt(cls[k])).join('|');
}

function make(C: any, values: Record<string, any>): any {
  const o = new C();
  for (const k of Object.keys(values)) o[k] = values[k];
  return o;
}

async function loadEntity(name: string): Promise<any> {
  return await import(pathToFileURL(join(ETS, 'data/entities', name + '.ts')).href);
}

async function main(): Promise<void> {
  // s01_bgm_pool_entities
  {
    const s = 's01_bgm_pool_entities';
    const { BgmPoolGroupEntity } = await loadEntity('BgmPoolGroupEntity');
    const { BgmPoolEntity } = await loadEntity('BgmPoolEntity');
    const { BgmPoolMember } = await loadEntity('BgmPoolMember');
    const { BgmTrackEntity } = await loadEntity('BgmTrackEntity');
    rec(s, 'defaults|' + dumpEntity(new BgmPoolGroupEntity()));
    rec(s, 'full|' + dumpEntity(make(BgmPoolGroupEntity, { id: 'g1', name: 'Group1', parentId: 'p1', order: 3, enabled: false, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new BgmPoolEntity()));
    rec(s, 'full|' + dumpEntity(make(BgmPoolEntity, { id: 'b1', name: 'Pool1', groupId: 'g1', order: 2, enabled: false, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new BgmPoolMember()));
    rec(s, 'full|' + dumpEntity(make(BgmPoolMember, { poolId: 'b1', trackId: 't1', enabled: false })));
    rec(s, 'defaults|' + dumpEntity(new BgmTrackEntity()));
    rec(s, 'full|' + dumpEntity(make(BgmTrackEntity, { id: 't1', name: 'Track1', path: '/bgm/t1.mp3', durationMs: 123456, sizeBytes: 654321, order: 4, enabled: false, volume: 0.5, createdAt: 1001, updatedAt: 2002 })));
  }

  // s02_book_knowledge
  {
    const s = 's02_book_knowledge';
    const { BookCharacterProfile } = await loadEntity('BookCharacterProfile');
    const { BookCharacterEvent } = await loadEntity('BookCharacterEvent');
    const { BookCharacterRelation } = await loadEntity('BookCharacterRelation');
    const { BookKnowledgeEntry } = await loadEntity('BookKnowledgeEntry');
    const { BookOutlineNode } = await loadEntity('BookOutlineNode');
    rec(s, 'defaults|' + dumpEntity(new BookCharacterProfile()));
    rec(s, 'full|' + dumpEntity(make(BookCharacterProfile, { id: 'c1', bookUrl: 'u1', name: 'Alice', aliasesJson: 'aliases-a', avatarUri: '/a.png', tagsJson: 'tags-a', role: 'male_lead', voiceGender: 'male', voiceAgeBand: 'adult', personality: 'brave', summary: 'sum', status: 2, source: 'ai', confidence: 0.75, schemaVersion: 2, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new BookCharacterEvent()));
    rec(s, 'full|' + dumpEntity(make(BookCharacterEvent, { id: 'e1', bookUrl: 'u1', characterId: 'c1', chapterIndex: 7, chapterTitle: 'Ch7', eventTimeText: 'Morning', content: 'Event content', importance: 5, sourceTextHash: 'h1', evidenceJson: 'ev', source: 'import', confidence: 0.5, schemaVersion: 2, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new BookCharacterRelation()));
    rec(s, 'full|' + dumpEntity(make(BookCharacterRelation, { id: 'r1', bookUrl: 'u1', fromCharacterId: 'c1', toCharacterId: 'c2', relationType: 'friend', summary: 'summary', attitude: 'warm', evidenceJson: 'ev', chapterIndex: 3, status: 3, source: 'ai', confidence: 0.25, schemaVersion: 2, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new BookKnowledgeEntry()));
    rec(s, 'full|' + dumpEntity(make(BookKnowledgeEntry, { id: 'k1', bookUrl: 'u1', type: 'world_rule', title: 'Magic', keywordsJson: 'kw', content: 'content', scopeStartChapter: 2, scopeEndChapter: 9, priority: 4, source: 'import', confidence: 0.75, evidenceJson: 'ev', schemaVersion: 2, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new BookOutlineNode()));
    rec(s, 'full|' + dumpEntity(make(BookOutlineNode, { id: 'o1', bookUrl: 'u1', parentId: 'p1', nodeType: 'arc', title: 'Arc', summary: 'summary', startChapterIndex: 1, endChapterIndex: 10, order: 6, source: 'ai', confidence: 0.5, schemaVersion: 2, createdAt: 1001, updatedAt: 2002 })));
    rec(s, dumpCompanion(BookCharacterProfile));
    rec(s, dumpCompanion(BookKnowledgeEntry));
    rec(s, dumpCompanion(BookOutlineNode));
  }

  // s03_readaloud_speech
  {
    const s = 's03_readaloud_speech';
    const { ReadAloudVoiceEntity } = await loadEntity('ReadAloudVoiceEntity');
    const { BookVoiceBindingEntity } = await loadEntity('BookVoiceBindingEntity');
    const { ChapterSpeechAnalysisEntity } = await loadEntity('ChapterSpeechAnalysisEntity');
    const { ChapterSpeechSegmentEntity } = await loadEntity('ChapterSpeechSegmentEntity');
    rec(s, 'defaults|' + dumpEntity(new ReadAloudVoiceEntity()));
    rec(s, 'full|' + dumpEntity(make(ReadAloudVoiceEntity, { id: 'v1', engineType: 'cloud', engineId: 'eng', speakerId: 'spk', displayName: 'Voice', traitsJson: 'tr', emotionCatalogJson: 'em', managedBy: 'ai', enabled: false, available: false, excluded: true, revision: 9, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new BookVoiceBindingEntity()));
    rec(s, 'full|' + dumpEntity(make(BookVoiceBindingEntity, { bookUrl: 'u1', subjectType: 'role', subjectId: 's1', voiceId: 'v1', locked: true, source: 'import', confidence: 0.5, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new ChapterSpeechAnalysisEntity()));
    rec(s, 'full|' + dumpEntity(make(ChapterSpeechAnalysisEntity, { id: 'a1', bookUrl: 'u1', chapterIndex: 12, contentHash: 'hash', resolverVersion: 'rv2', characterRevision: 'cr3', status: 'done', error: 'err', createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new ChapterSpeechSegmentEntity()));
    rec(s, 'full|' + dumpEntity(make(ChapterSpeechSegmentEntity, { id: 'seg1', analysisId: 'a1', bookUrl: 'u1', chapterIndex: 12, paragraphIndex: 5, start: 10, end: 50, chapterPosition: 300, text: 'hello', roleType: 'dialogue', characterId: 'c1', characterName: 'Alice', emotion: 'happy', confidence: 0.75, source: 'ai', userLocked: true, createdAt: 1001, updatedAt: 2002 })));
  }

  // s04_voice_pool_entities
  {
    const s = 's04_voice_pool_entities';
    const { VoicePoolGroupEntity } = await loadEntity('VoicePoolGroupEntity');
    const { VoicePoolEntity } = await loadEntity('VoicePoolEntity');
    const { VoicePoolMember } = await loadEntity('VoicePoolMember');
    rec(s, 'defaults|' + dumpEntity(new VoicePoolGroupEntity()));
    rec(s, 'full|' + dumpEntity(make(VoicePoolGroupEntity, { id: 'vg1', name: 'Group', parentId: 'vp1', order: 5, enabled: false, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new VoicePoolEntity()));
    rec(s, 'full|' + dumpEntity(make(VoicePoolEntity, { id: 'v1', name: 'Pool', groupId: 'vg1', groupName: 'Group/Sub', order: 3, enabled: false, isDefault: true, createdAt: 1001, updatedAt: 2002 })));
    rec(s, 'defaults|' + dumpEntity(new VoicePoolMember()));
    rec(s, 'full|' + dumpEntity(make(VoicePoolMember, { poolId: 'v1', voiceId: 'voice1', enabled: false })));
  }

  // s05_local_preferences
  {
    const s = 's05_local_preferences';
    const { LocalPreferenceKeys } = await import(pathToFileURL(join(ETS, 'constant/LocalPreferenceKeys.ts')).href);
    const LP = await import(pathToFileURL(join(ETS, 'data/local/preferences/LocalPreferences.ts')).href);
    const { ConfigSnapshot } = await import(pathToFileURL(join(ETS, 'help/config/ConfigPrefs.ts')).href);
    const keys = Object.keys(LocalPreferenceKeys).filter((k: string) => !k.startsWith('$'));
    let idx = 0;
    for (const k of keys) {
      rec(s, 'key[' + String(idx).padStart(2, '0') + ']|' + k + '=' + LocalPreferenceKeys[k]);
      idx++;
    }
    const prefs = new ConfigSnapshot(new Map<string, any>([['demo_key', 'demo_value']]));
    const store = LP.localDataStore(prefs);
    if (store.name !== 'local_ui_status' || LP.LOCAL_UI_STATUS_DATASTORE_NAME !== 'local_ui_status') {
      throw new Error('LocalDataStore name mismatch: ' + store.name);
    }
    if (store.snapshot() !== prefs) throw new Error('LocalDataStore.snapshot did not return the bound ConfigPrefs');
    if (store.get('demo_key') !== 'demo_value' || store.get('missing_key') !== undefined) throw new Error('LocalDataStore.get mismatch');
    rec(s, 'localDataStore|name=' + store.name);
  }

  const target = join(REPO, 'out', 'case', 'data-d3-entities', 'actual.json');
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
  process.stderr.write('scenarios(data-d3-entities): ' + String(err) + '\n');
  process.exit(1);
});
