// actual 侧：产品代码在 Node 里跑同一批 fixture（cases/_shared/runner.mjs 把 .ets 复制成 .ts）。
// 覆盖面：MultiTtsYaml / MultiTtsVoicePack / MultiTtsHttpSourceMapper 三个纯数据面文件。
// 无 golden 覆盖：MultiTtsVoicePackImporter（读仓储与平台 IO）、@ohos.zlib 解包 —— 见 README。
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { MultiTtsNamedText, MultiTtsVoicePack } from './MultiTtsModels.ts';
import { MultiTtsVoicePackParser } from './MultiTtsVoicePack.ts';
import { MultiTtsHttpSourceMapper } from './MultiTtsHttpSourceMapper.ts';
import { HttpTTS } from './HttpTTS.ts';

const FIX = resolve('out/case/multitts-voicepack/fixtures');   // prepare 物化后的 fixture（源头带 .fixture 后缀）
const ZIP_FIX = resolve('cases/multitts-voicepack/fixtures/zip');
const FILES = ['engines.yaml', 'config.yaml', 'voice_pool.yaml', 'roles.yaml'];

class Row {
  scenario: string;
  results: Item[] = [];
  constructor(scenario: string) { this.scenario = scenario; }
}
interface Item { case: string; value: string }

const rows: Row[] = [];
function rowFor(scenario: string): Row {
  for (const r of rows) { if (r.scenario === scenario) return r; }
  const created = new Row(scenario);
  rows.push(created);
  return created;
}
function put(scenario: string, key: string, value: string): void {
  rowFor(scenario).results.push({ case: key, value: value });
}
function str(value: unknown): string {
  if (value === null || value === undefined) return '<null>';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  const s = String(value);
  return s.length === 0 ? '<empty>' : s;
}
function flt(value: number): string { return value.toFixed(4); }

function load(dir: string): MultiTtsNamedText[] {
  const out: MultiTtsNamedText[] = [];
  for (const name of FILES) out.push(new MultiTtsNamedText(name, readFileSync(join(FIX, dir, name), 'utf8')));
  return out;
}
// 错误场景要能看见「缺件」本身：缺的文件不读，交给 parseFiles 报 E_MISSING_FILE。
function loadRoot(root: string): MultiTtsNamedText[] {
  const out: MultiTtsNamedText[] = [];
  for (const name of FILES) {
    try {
      out.push(new MultiTtsNamedText(name, readFileSync(join(root, name), 'utf8')));
    } catch (error) {
      // 缺件：跳过，parseFiles 负责报错
    }
  }
  return out;
}

function emitPack(scenario: string, pack: MultiTtsVoicePack): void {
  put(scenario, 'engines.count', str(pack.engines.length));
  for (let i = 0; i < pack.engines.length; i++) {
    const e = pack.engines[i];
    put(scenario, 'engines[' + i + '].code', str(e.code));
    put(scenario, 'engines[' + i + '].count', str(e.count));
    put(scenario, 'engines[' + i + '].header', str(e.header));
    put(scenario, 'engines[' + i + '].name', str(e.name));
    put(scenario, 'engines[' + i + '].note', str(e.note));
    put(scenario, 'engines[' + i + '].param', str(e.param));
    put(scenario, 'engines[' + i + '].type', str(e.type));
    put(scenario, 'engines[' + i + '].url', str(e.url));
  }
  const groupNames: string[] = [];
  for (const group of pack.speakerGroups) {
    groupNames.push(group.engineCode);
    put(scenario, 'config.' + group.engineCode + '.count', str(group.speakers.length));
    for (let i = 0; i < group.speakers.length; i++) {
      const s = group.speakers[i];
      const p = 'config.' + group.engineCode + '[' + i + '].';
      put(scenario, p + 'avatar', str(s.avatar));
      put(scenario, p + 'code', str(s.code));
      put(scenario, p + 'desc', str(s.desc));
      put(scenario, p + 'extendUI', str(s.extendUI));
      put(scenario, p + 'gender', str(s.gender));
      put(scenario, p + 'group', str(s.group));
      put(scenario, p + 'id', str(s.id));
      put(scenario, p + 'locale', str(s.locale));
      put(scenario, p + 'name', str(s.name));
      put(scenario, p + 'note', str(s.note));
      put(scenario, p + 'param', str(s.param));
      put(scenario, p + 'pitch', flt(s.pitch));
      put(scenario, p + 'sampleRate', str(s.sampleRate));
      put(scenario, p + 'speed', flt(s.speed));
      put(scenario, p + 'type', str(s.type));
      put(scenario, p + 'volume', flt(s.volume));
    }
  }
  put(scenario, 'config.groups', groupNames.join(','));
  const poolNames: string[] = [];
  for (const group of pack.voicePool) {
    poolNames.push(group.group);
    put(scenario, 'pool.' + group.group + '.count', str(group.items.length));
    for (let i = 0; i < group.items.length; i++) {
      const v = group.items[i];
      const p = 'pool.' + group.group + '[' + i + '].';
      put(scenario, p + 'activate', str(v.activate));
      put(scenario, p + 'group', str(v.group));
      put(scenario, p + 'id', str(v.id));
      put(scenario, p + 'name', str(v.name));
      put(scenario, p + 'value', str(v.value));
    }
  }
  put(scenario, 'pool.groups', poolNames.join(','));
  put(scenario, 'roles.count', str(pack.roles.length));
  for (let i = 0; i < pack.roles.length; i++) {
    const r = pack.roles[i];
    const p = 'roles[' + i + '].';
    put(scenario, p + 'activate', str(r.activate));
    put(scenario, p + 'group', str(r.group));
    put(scenario, p + 'isAbstract', str(r.isAbstract));
    put(scenario, p + 'matchAfter', str(r.matchAfter));
    put(scenario, p + 'matchBefore', str(r.matchBefore));
    put(scenario, p + 'message', str(r.message));
    put(scenario, p + 'mode', str(r.mode));
    put(scenario, p + 'name', str(r.name));
    put(scenario, p + 'regexLength', str(r.regex === null ? -1 : r.regex.length));
    put(scenario, p + 'speakerId', str(r.speakerId));
    put(scenario, p + 'speakerName', str(r.speakerName));
  }
}

function emitArchive(scenario: string, entriesPath: string): void {
  const names = readFileSync(entriesPath, 'utf8').split('\n').map((l) => l.trim()).filter((l) => l.length > 0);
  const resolution = MultiTtsVoicePackParser.resolveEntries(names);
  put(scenario, 'archive.engines', str(resolution.engines));
  put(scenario, 'archive.config', str(resolution.config));
  put(scenario, 'archive.voicePool', str(resolution.voicePool));
  put(scenario, 'archive.roles', str(resolution.roles));
  put(scenario, 'archive.missing', resolution.missing.length === 0 ? '' : resolution.missing.join(', '));
}

function emitError(scenario: string, root: string): void {
  try {
    MultiTtsVoicePackParser.parseFiles(loadRoot(root));
    put(scenario, 'code', '<none>');
    put(scenario, 'message', '<none>');
  } catch (error) {
    const e = error as { code?: string; message?: string };
    put(scenario, 'code', str(e.code ?? '<null>'));
    put(scenario, 'message', str(e.message ?? '<null>'));
  }
}

emitPack('dir-real-structure', MultiTtsVoicePackParser.parseFiles(load('real-structure')));
emitPack('dir-synthetic', MultiTtsVoicePackParser.parseFiles(load('synthetic')));
emitArchive('archive-nested', join(ZIP_FIX, 'nested.entries.txt'));
emitArchive('archive-missing-roles', join(ZIP_FIX, 'missing-roles.entries.txt'));
emitError('err-missing-engines', join(FIX, 'bad-missing-engines'));
emitError('err-unknown-tag', join(FIX, 'bad-unknown-tag'));
emitError('err-unknown-engine', join(FIX, 'bad-unknown-engine'));
emitError('err-empty-engines', join(FIX, 'bad-empty-engines'));

// ---- 第二份产物：转换器/去重（手写期望值在 convert-golden.json，见 README「转换器断言」）----
const convert: Item[] = [];
function cput(key: string, value: string): void { convert.push({ case: key, value: value }); }
const realPack = MultiTtsVoicePackParser.parseFiles(load('real-structure'));
const realConv = MultiTtsHttpSourceMapper.convert(realPack);
cput('real.fatalCodes', realConv.fatalCodes.join(','));
cput('real.sources.count', str(realConv.sources.length));
cput('real.unsupported', realConv.unsupported.map((u) => u.engineCode + ':' + u.reason).join(','));
const synthPack = MultiTtsVoicePackParser.parseFiles(load('synthetic'));
const synthConv = MultiTtsHttpSourceMapper.convert(synthPack);
cput('synthetic.fatalCodes', synthConv.fatalCodes.length === 0 ? '<empty>' : synthConv.fatalCodes.join(','));
cput('synthetic.sources.count', str(synthConv.sources.length));
cput('synthetic.unsupported', synthConv.unsupported.map((u) => u.engineCode + ':' + u.reason).join(','));
if (synthConv.sources.length > 0) {
  const s = synthConv.sources[0];
  cput('synthetic.source.engineCode', str(s.engineCode));
  cput('synthetic.source.name', str(s.name));
  cput('synthetic.source.url', str(s.url));
  cput('synthetic.source.header', str(s.header));
  cput('synthetic.source.unmappedVars', s.unmappedVars.length === 0 ? '<empty>' : s.unmappedVars.join(', '));
  cput('synthetic.source.unmappedSpeakerFields', s.unmappedSpeakerFields.join(','));
  cput('synthetic.source.speakers.count', str(s.speakers.length));
  for (let i = 0; i < s.speakers.length; i++) {
    cput('synthetic.source.speakers[' + i + '].toneID', str(s.speakers[i].toneID));
    cput('synthetic.source.speakers[' + i + '].speakerName', str(s.speakers[i].speakerName));
  }
  const existing: HttpTTS[] = [];
  const first = MultiTtsHttpSourceMapper.plan(existing, synthConv.sources);
  cput('dedupe.first.inserts', str(first.inserts.length));
  cput('dedupe.first.skipped', str(first.skipped));
  const inserted = new HttpTTS();
  inserted.name = s.name;
  inserted.url = s.url;
  const second = MultiTtsHttpSourceMapper.plan([inserted], synthConv.sources);
  cput('dedupe.second.inserts', str(second.inserts.length));
  cput('dedupe.second.skipped', str(second.skipped));
}

const outDir = resolve('out/multitts-voicepack');
mkdirSync(outDir, { recursive: true });
writeFileSync(join(outDir, 'convert-actual.json'), JSON.stringify(convert, null, 2));
process.stdout.write(JSON.stringify(rows) + '\n');
