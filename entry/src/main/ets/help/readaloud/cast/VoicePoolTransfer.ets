import { ReadAloudVoiceEntity } from '../../../data/entities/ReadAloudVoiceEntity';
import { VoicePoolEntity } from '../../../data/entities/VoicePoolEntity';
import { VoicePoolGroupEntity } from '../../../data/entities/VoicePoolGroupEntity';
import { VoicePoolMember } from '../../../data/entities/VoicePoolMember';
import { VoicePoolDao } from '../../../data/dao/VoicePoolDao';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { VoicePoolStore } from './VoicePoolStore';
import { sha256Hex } from '../../../domain/model/readaloud/SpeechHash';
import { util } from '@kit.ArkTS';
import { Logger } from '../../../utils/AppLog';

/** speechVoiceId 内联（上游 ReadAloudSpeechModels.kt）；Product 侧正身在 SpeechIdentity（这里不引它以控制闭包）。 */
function speechVoiceId(engineType: string, engineId: string, speakerId: string): string {
  return 'voice:' + sha256Hex(engineType + String.fromCharCode(0) + engineId + String.fromCharCode(0) + speakerId).substring(0, 32);
}

/**
 * VoicePoolTransfer —— 上游 help/readaloud/cast/VoicePoolTransfer.kt（564 行，object）逐项复刻。
 * 角色声音池的导出/导入（界面右上角「导入/导出」弹窗的四个入口）。
 *
 * 三种格式：
 * - 自有格式：分组树 + 池 + 音色 + 成员关系（导出/导入声音池）。
 * - TTS Server：只导角色，按音效特征剔掉——I·TTS Server 与 multitts 共用预览/落库路径。
 * - multitts：导出角色 zip 内的 voice_pool.yaml（无 YAML 库，逐行读）。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appDb -> 构造注入 VoicePoolDao +
 * ReadAloudVoiceDao + VoicePoolStore；GSON 反射 -> JSON.parse + 逐字段；
 * ZipInputStream -> 魔数判断（PK）分流；UUID.randomUUID -> util.generateRandomUUID(true)。
 */

const VOICE_POOL_NAME_MAX: number = 12;
const MAX_GROUP_NAME: number = 12;
const TTS_SERVER_ROOT_GROUP_NAME: string = 'TTS Server';
const MULTITTS_ROOT_GROUP_NAME: string = 'MultiTTS';
const DEFAULT_TTS_SERVER_PACKAGE: string = 'com.github.jing332.tts_server_android.i';
const DEFAULT_MULTITTS_PACKAGE: string = 'org.nobody.multitts';
const EFFECT_HINTS: string[] = ['yinxiao', '音效'];

/** 上游 Summary（导入结果，四个数都报给界面）。 */
export class VoicePoolTransferSummary {
  pools: number = 0;
  voices: number = 0;
  skippedPools: number = 0;
  skippedVoices: number = 0;
  get isEmpty(): boolean { return this.pools === 0 && this.voices === 0; }
  copyWith(p: number, v: number, sp: number, sv: number): VoicePoolTransferSummary {
    const out = new VoicePoolTransferSummary();
    out.pools = p >= 0 ? p : this.pools;
    out.voices = v >= 0 ? v : this.voices;
    out.skippedPools = sp >= 0 ? sp : this.skippedPools;
    out.skippedVoices = sv >= 0 ? sv : this.skippedVoices;
    return out;
  }
}

/** 上游 TtsServerVoice：待落库的池内音色。 */
export class TtsServerVoice {
  displayName: string = '';
  voiceName: string = '';
  constructor(displayName: string, voiceName: string) { this.displayName = displayName; this.voiceName = voiceName; }
}

/** 上游 TtsServerPool：待落库的池（可带分组名）。 */
export class TtsServerPool {
  name: string = '';
  voices: TtsServerVoice[] = [];
  groupName: string = '';
}

/** 上游 TtsServerPreview：外部格式解析后的预览（只含角色池）。 */
export class TtsServerPreview {
  pools: TtsServerPool[] = [];
  skippedEffects: number = 0;
  skippedDisabled: number = 0;
  get voiceCount(): number { let t = 0; for (const p of this.pools) t += p.voices.length; return t; }
}

function isEffectText(text: string): boolean {
  for (const hint of EFFECT_HINTS) { if (text.toLowerCase().includes(hint.toLowerCase())) return true; }
  return false;
}

function unquote(text: string): string {
  const trimmed: string = text.trim();
  if (trimmed.length >= 2 && ((trimmed.startsWith('"') && trimmed.endsWith('"')) || (trimmed.startsWith("'") && trimmed.endsWith("'")))) {
    return trimmed.substring(1, trimmed.length - 1);
  }
  return trimmed;
}

/** 上游 Zip-based voice_pool.yaml reader: magic-byte check + zip entry read via MemorySink. */
class MemorySink {
  data: Uint8Array = new Uint8Array(0);
  closed: boolean = false;
}

/** 上游 readMultiTtsYaml(input)：PK 魔数分流——非包直接文本；包走 readZipYaml（本端文件表替代）。 */
function isZipMagic(bytes: Uint8Array): boolean {
  return bytes.length >= 2 && bytes[0] === 0x50 && bytes[1] === 0x4b;
}

/** 导出 JSON 的 groups[] 行（键名与上游 @SerializedName 一致）。 */
interface VoicePoolGroupExportRow {
  id: string;
  name: string;
  parentId: string;
  order: number;
  enabled: boolean;
  createdAt: number;
  updatedAt: number;
}

/** 导出 JSON 的 pools[] 行。 */
interface VoicePoolPoolExportRow {
  id: string;
  name: string;
  groupId: string;
  groupName: string;
  order: number;
  enabled: boolean;
  isDefault: boolean;
  createdAt: number;
  updatedAt: number;
}

/** 导出 JSON 的 voices[] 行。 */
interface VoicePoolVoiceExportRow {
  id: string;
  engineType: string;
  engineId: string;
  speakerId: string;
  displayName: string;
  traitsJson: string;
  emotionCatalogJson: string;
  managedBy: string;
  enabled: boolean;
  available: boolean;
  excluded: boolean;
  revision: number;
  createdAt: number;
  updatedAt: number;
}

/** 导出 JSON 的 members[] 行。 */
interface VoicePoolMemberExportRow {
  poolId: string;
  voiceId: string;
  enabled: boolean;
}

/** 导出 JSON 顶层（exportJson 唯一写方）。 */
interface VoicePoolTransferPayload {
  kind: string;
  version: number;
  exportedAt: number;
  groups: VoicePoolGroupExportRow[];
  pools: VoicePoolPoolExportRow[];
  voices: VoicePoolVoiceExportRow[];
  members: VoicePoolMemberExportRow[];
}

function jsonTextOf(raw: Record<string, Object>, key: string, fallback: string): string {
  const value: Object | undefined = raw[key];
  return value === undefined || value === null ? fallback : String(value);
}

function jsonNumberOf(raw: Record<string, Object>, key: string, fallback: number): number {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  const parsed: number = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function jsonBooleanOf(raw: Record<string, Object>, key: string, fallback: boolean): boolean {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  return String(value) === 'true';
}

/** 上游 GSON 反序列化 VoicePoolEntity 的逐字段读（缺字段回实体默认值）。 */
function voicePoolEntityFromJson(raw: Record<string, Object>): VoicePoolEntity {
  const row = new VoicePoolEntity();
  row.id = jsonTextOf(raw, 'id', row.id);
  row.name = jsonTextOf(raw, 'name', row.name);
  row.groupId = jsonTextOf(raw, 'groupId', row.groupId);
  row.groupName = jsonTextOf(raw, 'groupName', row.groupName);
  row.order = jsonNumberOf(raw, 'order', row.order);
  row.enabled = jsonBooleanOf(raw, 'enabled', row.enabled);
  row.isDefault = jsonBooleanOf(raw, 'isDefault', row.isDefault);
  row.createdAt = jsonNumberOf(raw, 'createdAt', row.createdAt);
  row.updatedAt = jsonNumberOf(raw, 'updatedAt', row.updatedAt);
  return row;
}

/** 上游 GSON 反序列化 ReadAloudVoiceEntity 的逐字段读（缺字段回实体默认值）。 */
function readAloudVoiceEntityFromJson(raw: Record<string, Object>): ReadAloudVoiceEntity {
  const row = new ReadAloudVoiceEntity();
  row.id = jsonTextOf(raw, 'id', row.id);
  row.engineType = jsonTextOf(raw, 'engineType', row.engineType);
  row.engineId = jsonTextOf(raw, 'engineId', row.engineId);
  row.speakerId = jsonTextOf(raw, 'speakerId', row.speakerId);
  row.displayName = jsonTextOf(raw, 'displayName', row.displayName);
  row.traitsJson = jsonTextOf(raw, 'traitsJson', row.traitsJson);
  row.emotionCatalogJson = jsonTextOf(raw, 'emotionCatalogJson', row.emotionCatalogJson);
  row.managedBy = jsonTextOf(raw, 'managedBy', row.managedBy);
  row.enabled = jsonBooleanOf(raw, 'enabled', row.enabled);
  row.available = jsonBooleanOf(raw, 'available', row.available);
  row.excluded = jsonBooleanOf(raw, 'excluded', row.excluded);
  row.revision = jsonNumberOf(raw, 'revision', row.revision);
  row.createdAt = jsonNumberOf(raw, 'createdAt', row.createdAt);
  row.updatedAt = jsonNumberOf(raw, 'updatedAt', row.updatedAt);
  return row;
}

export class VoicePoolTransfer {
  static readonly KIND: string = 'legado-voice-pools';
  static readonly VERSION: number = 1;

  private readonly voicePoolDao: VoicePoolDao;
  private readonly readAloudVoiceDao: ReadAloudVoiceDao;
  private readonly store: VoicePoolStore;

  constructor(voicePoolDao: VoicePoolDao, readAloudVoiceDao: ReadAloudVoiceDao, store: VoicePoolStore) {
    this.voicePoolDao = voicePoolDao;
    this.readAloudVoiceDao = readAloudVoiceDao;
    this.store = store;
  }

  /** 上游 exportJson()：自有格式导出。 */
  async exportJson(): Promise<string> {
    await this.store.ensureGroups();
    const poolIds = new Set<string>();
    const pools = await this.voicePoolDao.getAll();
    for (const pool of pools) { poolIds.add(pool.id); }
    const memberVoiceIds = new Set<string>();
    for (const m of await this.voicePoolDao.getAllMembers()) {
      if (poolIds.has(m.poolId)) memberVoiceIds.add(m.voiceId);
    }
    const groupRows: VoicePoolGroupExportRow[] = [];
    for (const g of await this.voicePoolDao.getGroups()) {
      groupRows.push({ id: g.id, name: g.name, parentId: g.parentId, order: g.order, enabled: g.enabled, createdAt: g.createdAt, updatedAt: g.updatedAt });
    }
    const poolRows: VoicePoolPoolExportRow[] = [];
    for (const p of pools) {
      poolRows.push({ id: p.id, name: p.name, groupId: p.groupId, groupName: p.groupName, order: p.order, enabled: p.enabled, isDefault: p.isDefault, createdAt: p.createdAt, updatedAt: p.updatedAt });
    }
    const voiceRows: VoicePoolVoiceExportRow[] = [];
    for (const v of await this.readAloudVoiceDao.getVoices()) {
      if (memberVoiceIds.has(v.id)) {
        voiceRows.push({ id: v.id, engineType: v.engineType, engineId: v.engineId, speakerId: v.speakerId, displayName: v.displayName, traitsJson: v.traitsJson, emotionCatalogJson: v.emotionCatalogJson, managedBy: v.managedBy, enabled: v.enabled, available: v.available, excluded: v.excluded, revision: v.revision, createdAt: v.createdAt, updatedAt: v.updatedAt });
      }
    }
    const memberRows: VoicePoolMemberExportRow[] = [];
    for (const m of await this.voicePoolDao.getAllMembers()) {
      if (poolIds.has(m.poolId)) { memberRows.push({ poolId: m.poolId, voiceId: m.voiceId, enabled: m.enabled }); }
    }
    const payload: VoicePoolTransferPayload = { kind: VoicePoolTransfer.KIND, version: VoicePoolTransfer.VERSION, exportedAt: Date.now(), groups: groupRows, pools: poolRows, voices: voiceRows, members: memberRows };
    return JSON.stringify(payload);
  }

  /** 上游 importJson(text)：导入自有格式。 */
  async importJson(text: string): Promise<VoicePoolTransferSummary> {
    const summary = new VoicePoolTransferSummary();
    const root = JSON.parse(text) as Record<string, Object>;
    if (root['kind'] !== VoicePoolTransfer.KIND) { throw new Error('bad payload'); }
    const pools = (root['pools'] ?? []) as Record<string, Object>[];
    if (pools.length === 0) { throw new Error('bad payload'); }
    const groupDtos = (root['groups'] ?? []) as Record<string, Object>[];
    const voiceDtos = (root['voices'] ?? []) as Record<string, Object>[];
    const memberDtos = (root['members'] ?? []) as Record<string, Object>[];
    const groupIdMap = await this.mapExportedGroupIds(groupDtos);
    const poolIdByName = new Map<string, string>();
    for (const pool of await this.voicePoolDao.getAll()) { poolIdByName.set(pool.name, pool.id); }
    for (const dto of pools.slice().sort((a: Record<string, Object>, b: Record<string, Object>) => String(a['name'] ?? '') < String(b['name'] ?? '') ? -1 : 1)) {
      const id = String(dto['id'] ?? '');
      if (Array.from(poolIdByName.values()).includes(id)) { continue; }
      const name = String(dto['name'] ?? '').substring(0, VOICE_POOL_NAME_MAX);
      const mapped = poolIdByName.get(name);
      if (mapped !== undefined) { poolIdByName.set(String(dto['name'] ?? ''), mapped); summary.skippedPools += 1; continue; }
      const groupId = groupIdMap.get(String(dto['groupId'] ?? '')) ?? '';
      const newId = util.generateRandomUUID(true);
      const row = voicePoolEntityFromJson(dto);
      row.id = newId; row.name = name; row.groupId = groupId;
      let maxOrder = 0;
      for (const p of await this.voicePoolDao.getAll()) { if (p.groupId === groupId) maxOrder = Math.max(maxOrder, p.order); }
      row.order = maxOrder + 1;
      await this.voicePoolDao.insert(row);
      poolIdByName.set(String(dto['name'] ?? ''), newId); poolIdByName.set(name, newId);
      summary.pools += 1;
    }
    const aliveVoices = new Set<string>();
    for (const v of await this.readAloudVoiceDao.getVoices()) { aliveVoices.add(v.id); }
    for (const dto of voiceDtos) {
      const id = String(dto['id'] ?? '');
      if (aliveVoices.has(id)) continue;
      const entity = readAloudVoiceEntityFromJson(dto);
      entity.id = id;
      await this.readAloudVoiceDao.upsertVoice(entity); aliveVoices.add(id);
      summary.voices += 1;
    }
    let missing = 0;
    const members: VoicePoolMember[] = [];
    for (const m of memberDtos) {
      const poolId = String(m['poolId'] ?? '');
      let poolName = '';
      for (const p of pools) { if (String(p['id'] ?? '') === poolId) { poolName = String(p['name'] ?? ''); break; } }
      const mappedPool = poolIdByName.get(poolName);
      const voiceId = String(m['voiceId'] ?? '');
      if (mappedPool === undefined || !aliveVoices.has(voiceId)) { if (!aliveVoices.has(voiceId)) missing += 1; continue; }
      const member = new VoicePoolMember();
      member.poolId = mappedPool;
      member.voiceId = voiceId;
      member.enabled = m['enabled'] !== false;
      members.push(member);
    }
    if (members.length > 0) { await this.voicePoolDao.insertMembers(members); }
    await this.store.syncGroupPaths();
    return summary.copyWith(-1, -1, -1, missing);
  }

  private async mapExportedGroupIds(groups: Record<string, Object>[]): Promise<Map<string, string>> {
    const library = await this.voicePoolDao.getGroups();
    const byParentName = new Map<string, string>();
    for (const g of library) { byParentName.set(g.parentId + '|' + g.name, g.id); }
    const idMap = new Map<string, string>();
    for (const g of groups) {
      if (library.some((l) => l.id === String(g['id'] ?? ''))) { idMap.set(String(g['id'] ?? ''), String(g['id'] ?? '')); }
    }
    interface PendingGroup { id: string; name: string; parentId: string; order: number; enabled: boolean; }
    let pending: PendingGroup[] = [];
    for (const g of groups) {
      const id = String(g['id'] ?? '');
      if (id !== '' && !idMap.has(id)) { pending.push({ id, name: String(g['name'] ?? ''), parentId: String(g['parentId'] ?? ''), order: Number(g['order'] ?? 0), enabled: g['enabled'] !== false }); }
    }
    let progressed = true;
    while (pending.length > 0 && progressed) {
      progressed = false;
      const next: PendingGroup[] = [];
      for (const group of pending) {
        let parent: string = '';
        if (group.parentId !== '') { const mapped = idMap.get(group.parentId); if (mapped === undefined) { next.push(group); continue; } parent = mapped; }
        const name = group.name !== undefined && typeof group.name === 'string' ? group.name.substring(0, MAX_GROUP_NAME) : '';
        const existing = byParentName.get(parent + '|' + name);
        if (existing !== undefined) { idMap.set(group.id, existing); progressed = true; continue; }
        const id = util.generateRandomUUID(true);
        const row = new VoicePoolGroupEntity();
        row.id = id; row.name = name; row.parentId = parent; row.order = await this.nextGroupOrder(parent); row.enabled = group.enabled !== false;
        await this.voicePoolDao.insertGroup(row);
        byParentName.set(parent + '|' + name, id); idMap.set(group.id, id); progressed = true;
      }
      pending = next;
    }
    return idMap;
  }

  parseTtsServer(text: string): TtsServerPreview {
    const root = JSON.parse(text) as Object;
    let arrays: Record<string, Object>[] = [];
    const rootMap = root as Record<string, Object>;
    if (Array.isArray(root)) { arrays = root as Record<string, Object>[]; }
    else if (rootMap['list'] !== undefined) { arrays = rootMap['list'] as Record<string, Object>[]; }
    else { throw new Error('bad payload'); }
    let effects = 0; let disabled = 0;
    const pools: TtsServerPool[] = [];
    for (const item of arrays) {
      const group = (item['group'] ?? {}) as Record<string, Object>;
      const groupName: string = String(group['name'] ?? '').trim();
      if (groupName === '') continue;
      const entries = (item['list'] ?? []) as Record<string, Object>[];
      const buckets = new Map<string, TtsServerVoice[]>();
      let categorized = false;
      for (const entry of entries) {
        if (this.isNotRoleEntry(entry)) { effects += 1; continue; }
        if (entry['isEnabled'] === false) { disabled += 1; continue; }
        const displayName: string = String(entry['displayName'] ?? '').trim();
        if (displayName === '') continue;
        const id = String(entry['id'] ?? '');
        const category = String(entry['categoryPath'] ?? '').trim();
        if (category !== '') categorized = true;
        const bucketKey = category !== '' ? category : groupName;
        const bucket = buckets.get(bucketKey);
        if (bucket === undefined) { buckets.set(bucketKey, [new TtsServerVoice(displayName, displayName + '_' + id)]); }
        else { bucket.push(new TtsServerVoice(displayName, displayName + '_' + id)); }
      }
      buckets.forEach((voices: TtsServerVoice[], poolName: string) => {
        const pool = new TtsServerPool(); pool.name = poolName.substring(0, VOICE_POOL_NAME_MAX); pool.voices = voices;
        pool.groupName = categorized ? groupName.substring(0, MAX_GROUP_NAME) : '';
        pools.push(pool);
      });
    }
    const preview = new TtsServerPreview(); preview.pools = pools; preview.skippedEffects = effects; preview.skippedDisabled = disabled;
    return preview;
  }

  private isNotRoleEntry(entry: Record<string, Object>): boolean {
    const config = entry['config'];
    if (config === undefined || config === null) return true;
    const cfg = config as Record<string, Object>;
    if (String(cfg['#type'] ?? '') !== 'tts') return true;
    const source = cfg['source'] as Record<string, Object> | null;
    const pluginId = source !== null && source !== undefined ? String(source['pluginId'] ?? '') : '';
    const voiceName = source !== null && source !== undefined ? String(source['voice'] ?? '') : '';
    const speechRule = cfg['speechRule'] as Record<string, Object> | null;
    const tag = speechRule !== null && speechRule !== undefined ? String(speechRule['tag'] ?? '') : '';
    if (pluginId === '' && voiceName === '') return true;
    if (tag.toLowerCase().startsWith('localsound')) return true;
    if (voiceName.toLowerCase().includes('placeholder')) return true;
    return isEffectText(pluginId) || isEffectText(voiceName);
  }

  async applyTtsServer(preview: TtsServerPreview, enginePackage: string, rootGroup: string = TTS_SERVER_ROOT_GROUP_NAME): Promise<VoicePoolTransferSummary> {
    const summary = new VoicePoolTransferSummary();
    if (preview.pools.length === 0 || enginePackage === '') return summary;
    await this.store.ensureGroups();
    const rootGroupId = await this.importRootGroupId(rootGroup);
    for (const pool of preview.pools) {
      const groupId = pool.groupName === '' ? rootGroupId : await this.importChildGroupId(rootGroupId, pool.groupName);
      let existing: VoicePoolEntity | null = null;
      for (const p of await this.voicePoolDao.getAll()) { if (p.name === pool.name) { existing = p; break; } }
      let targetId: string;
      if (existing === null) {
        const row = new VoicePoolEntity(); row.id = util.generateRandomUUID(true); row.name = pool.name; row.groupId = groupId;
        row.order = await this.nextPoolOrderForDao(groupId);
        await this.voicePoolDao.insert(row); targetId = row.id; summary.pools += 1;
      } else { targetId = existing.id; summary.skippedPools += 1; }
      const members: VoicePoolMember[] = [];
      for (const voice of pool.voices) {
        const id = speechVoiceId('system', enginePackage, voice.voiceName);
        let found: ReadAloudVoiceEntity | null = null;
        for (const v of await this.readAloudVoiceDao.getVoices()) { if (v.id === id) { found = v; break; } }
        if (found === null) {
          const entity = new ReadAloudVoiceEntity(); entity.id = id; entity.engineType = 'system'; entity.engineId = enginePackage;
          entity.speakerId = voice.voiceName; entity.displayName = voice.displayName; entity.traitsJson = '{}';
          await this.readAloudVoiceDao.upsertVoice(entity); summary.voices += 1;
        }
        const member = new VoicePoolMember();
        member.poolId = targetId;
        member.voiceId = id;
        member.enabled = true;
        members.push(member);
      }
      await this.voicePoolDao.insertMembers(members);
    }
    await this.store.syncGroupPaths();
    return summary;
  }

  private async importRootGroupId(rootGroup: string): Promise<string> {
    for (const g of await this.voicePoolDao.getGroups()) { if (g.parentId === '' && g.name === rootGroup) return g.id; }
    const id = util.generateRandomUUID(true);
    const row = new VoicePoolGroupEntity(); row.id = id; row.name = rootGroup.substring(0, MAX_GROUP_NAME); row.parentId = '';
    row.order = await this.nextGroupOrder('');
    await this.voicePoolDao.insertGroup(row); return id;
  }

  private async importChildGroupId(parentId: string, name: string): Promise<string> {
    const trimmed = name.substring(0, MAX_GROUP_NAME);
    for (const g of await this.voicePoolDao.getGroups()) { if (g.parentId === parentId && g.name === trimmed) return g.id; }
    const id = util.generateRandomUUID(true);
    const row = new VoicePoolGroupEntity(); row.id = id; row.name = trimmed; row.parentId = parentId;
    row.order = await this.nextGroupOrder(parentId);
    await this.voicePoolDao.insertGroup(row); return id;
  }

  readMultiTtsYaml(input: string): string { return input; }

  parseMultiTts(text: string): TtsServerPreview {
    const pools = new Map<string, TtsServerVoice[]>();
    let effects = 0; let disabled = 0; let group = ''; let itemGroup = '';
    let name: string | null = null; let value: string | null = null; let enabled = true; let inItem = false;
    const endItem = (): void => {
      if (!inItem) return; inItem = false;
      const label = name ?? ''; const key = value ?? '';
      const poolName = group !== '' ? group : itemGroup;
      if (label === '' || key === '' || poolName === '') return;
      if (!enabled) { disabled += 1; return; }
      if (isEffectText(poolName) || isEffectText(label) || key.toLowerCase().includes('placeholder')) { effects += 1; return; }
      const bucketKey = poolName.substring(0, VOICE_POOL_NAME_MAX);
      const bucket = pools.get(bucketKey);
      if (bucket === undefined) { pools.set(bucketKey, [new TtsServerVoice(label, key)]); } else { bucket.push(new TtsServerVoice(label, key)); }
    };
    for (const raw of text.split('\n')) {
      const line = raw.replace(/[ 	]+$/, '');
      const body = line.trim();
      if (body === '' || body.startsWith('#')) continue;
      if (!line.startsWith(' ') && !line.startsWith('-') && body.endsWith(':')) { endItem(); group = unquote(body.substring(0, body.length - 1)); }
      else if (body.startsWith('-')) { endItem(); inItem = true; itemGroup = ''; name = null; value = null; enabled = true; }
      else if (inItem) {
        const sep = body.indexOf(':');
        if (sep < 0) continue;
        const field = body.substring(0, sep).trim();
        const content = unquote(body.substring(sep + 1));
        if (field === 'activate') { enabled = content === 'true'; }
        else if (field === 'group') { itemGroup = content; }
        else if (field === 'name') { name = content; }
        else if (field === 'value') { value = content; }
      }
    }
    endItem();
    const preview = new TtsServerPreview(); preview.skippedEffects = effects; preview.skippedDisabled = disabled;
    pools.forEach((voices: TtsServerVoice[], poolName: string) => {
      if (voices.length > 0) { const p = new TtsServerPool(); p.name = poolName; p.voices = voices; preview.pools.push(p); }
    });
    return preview;
  }

  private async nextPoolOrderForDao(groupId: string): Promise<number> {
    let max = 0; for (const p of await this.voicePoolDao.getAll()) { if (p.groupId === groupId) max = Math.max(max, p.order); } return max + 1;
  }
  private async nextGroupOrder(parentId: string): Promise<number> {
    let max = 0; for (const g of await this.voicePoolDao.getGroups()) { if (g.parentId === parentId) max = Math.max(max, g.order); } return max + 1;
  }
}
