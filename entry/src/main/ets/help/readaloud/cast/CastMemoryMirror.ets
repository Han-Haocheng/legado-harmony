import { BookCharacterProfile } from '../../../data/entities/BookCharacterProfile';
import { BookVoiceBindingEntity } from '../../../data/entities/BookVoiceBindingEntity';
import { BookKnowledgeDao } from '../../../data/dao/BookKnowledgeDao';
import { BookCastMemoryDao } from '../../../data/dao/BookCastMemoryDao';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { ChapterRoleAssignmentDao } from '../../../data/dao/ChapterRoleAssignmentDao';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { BookCastMemory } from '../../../data/entities/BookCastMemory';
import { CastMarkers } from '../../../feature/reader/core/cast/CastMarkers';
import { VoicePoolStore } from './VoicePoolStore';
import { BookCastStore } from './BookCastStore';
import { AiCastPresetStore } from './AiCastPresetStore';
import { Logger } from '../../../utils/AppLog';

/**
 * CastMemoryMirror —— 上游 help/readaloud/cast/CastMemoryMirror.kt（529 行，object）逐项复刻。
 * 本书角色记忆 ↔ 官方人物档案 的两个方向：AI 归并的别名进人物页，用户补的别名回给 AI。
 *
 * 方向一（记忆 → 档案）只动 AI 自己写过的那部分（凭 IdentityOwnership 认来源）；
 * 方向二（档案 → 记忆）整行替换（用户在人物页改的就是最终口径）。
 *
 * 形态差异（本仓数据层约定）：Kotlin object + appDb -> 构造注入五 DAO + VoicePoolStore +
 * BookCastStore + AiCastPresetStore（非 AI 面）；GSON.fromJsonArray -> JSON.parse + 类型守卫；
 * Pair -> [from, to] 数组；BookCastStore/AiCastPresetStore 为同卡新落文件。
 */

/** 上游 STATUS_ACTIVE/STATUS_DISABLED（BookKnowledge.kt:39-40；产品实体无常量，字面量 + 锚）。 */
const STATUS_ACTIVE: number = 1;
const STATUS_DISABLED: number = 2;

/** 上游 MAX_ALIAS_COUNT（记忆里别名栏条数封顶）。 */
const MAX_ALIAS_COUNT: number = 4;

/** 上游 IdentityOwnership：AI 所有权凭据（字段名是 prefs 持久化格式，Release 混淆后必须稳定）。 */
export class IdentityOwnership {
  profileId: string;
  aliases: string[] = [];
  summary: string = '';
  userEdited: boolean = false;
  aiCreated: boolean = false;

  constructor(profileId: string, aliases: string[] = [], summary: string = '', userEdited: boolean = false, aiCreated: boolean = false) {
    this.profileId = profileId;
    this.aliases = aliases;
    this.summary = summary;
    this.userEdited = userEdited;
    this.aiCreated = aiCreated;
  }
}

/** 上游 Line：记忆里的一行（aliases 是「别名/身份」栏拆出来的名单）。 */
export class MemoryLine {
  name: string = '';
  aliases: string[] = [];
  relation: string = '';
  pool: string = '';
}

/** 上游 MergedIdentity：并出来的别名栏与简介栏。 */
export class MergedIdentity {
  aliases: string[] = [];
  summary: string = '';
  aiAliases: string[] = [];
  aiSummary: string = '';
}

/** 上游 UserEdits：用户在记忆编辑器里改出来的差异。 */
export class UserEdits {
  /** [from, to] 对。 */
  renames: string[][] = [];
  /** [name, pool] 对。 */
  poolChanges: string[][] = [];
  get isEmpty(): boolean { return this.renames.length === 0 && this.poolChanges.length === 0; }
}

/** 上游 HEAVENLY_STEMS：编号路人的写法（甲/乙/丙/丁…）。 */
const HEAVENLY_STEMS: string[] = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];

/** 上游 EXTRA_TITLES：只认明确的群杂称谓。 */
const EXTRA_TITLES: Set<string> = new Set([
  '路人', '新生', '学生', '同学', '考生', '考官', '工作人员', '工作员', '职员',
  '员工', '服务员', '侍者', '侍女', '守卫', '卫兵', '士兵', '军官', '警察',
  '村民', '居民', '群众', '观众', '客人', '旅客', '乘客', '商人', '伙计',
  '男人', '女人', '老板', '掌柜', '司机', '门卫', '保安', '医生', '护士',
]);

/** 拆别名的分隔符拆平后逐字去重（上游 splitAliases）。 */
function splitAliases(raw: string[]): string[] {
  const out: string[] = [];
  for (const item of raw) {
    for (const part of item.split(/[、，,/；;]/)) {
      const trimmed = part.trim();
      if (trimmed !== '' && !out.includes(trimmed)) { out.push(trimmed); }
    }
  }
  return out;
}

/**
 * 上游 internal fun BookCharacterProfile.aliasNames()：档案里记的别名（JSON 字符串数组）；读坏了当没有。
 */
function aliasNamesOf(profile: BookCharacterProfile): string[] {
  try {
    const parsed = JSON.parse(profile.aliasesJson) as Object;
    if (!Array.isArray(parsed)) return [];
    const items = parsed as Object[];
    const out: string[] = [];
    for (const item of items) {
      if (typeof item === 'string') {
        out.push((item as string).trim());
      }
    }
    return out;
  } catch (error) {
    return [];
  }
}

/** 丢群杂行时的行投影（行原文 + 主名 + 别名栏）。 */
class MemoryRow {
  line: string = '';
  name: string = '';
  aliasField: string = '';
}

/** 上游 data class copy() 的投影：BookCharacterProfile 全字段浅拷贝。 */
function copyBookCharacterProfile(source: BookCharacterProfile): BookCharacterProfile {
  const copy = new BookCharacterProfile();
  copy.id = source.id;
  copy.bookUrl = source.bookUrl;
  copy.name = source.name;
  copy.aliasesJson = source.aliasesJson;
  copy.avatarUri = source.avatarUri;
  copy.tagsJson = source.tagsJson;
  copy.role = source.role;
  copy.voiceGender = source.voiceGender;
  copy.voiceAgeBand = source.voiceAgeBand;
  copy.personality = source.personality;
  copy.summary = source.summary;
  copy.status = source.status;
  copy.source = source.source;
  copy.confidence = source.confidence;
  copy.schemaVersion = source.schemaVersion;
  copy.createdAt = source.createdAt;
  copy.updatedAt = source.updatedAt;
  return copy;
}

export class CastMemoryMirror {
  private readonly bookKnowledgeDao: BookKnowledgeDao;
  private readonly bookCastMemoryDao: BookCastMemoryDao;
  private readonly castCharacterDao: CastCharacterDao;
  private readonly chapterRoleAssignmentDao: ChapterRoleAssignmentDao;
  private readonly readAloudVoiceDao: ReadAloudVoiceDao;
  private readonly voicePoolStore: VoicePoolStore;
  private readonly bookCastStore: BookCastStore;
  private readonly presetStore: AiCastPresetStore;

  constructor(bookKnowledgeDao: BookKnowledgeDao, bookCastMemoryDao: BookCastMemoryDao,
    castCharacterDao: CastCharacterDao, chapterRoleAssignmentDao: ChapterRoleAssignmentDao,
    readAloudVoiceDao: ReadAloudVoiceDao, voicePoolStore: VoicePoolStore,
    bookCastStore: BookCastStore, presetStore: AiCastPresetStore) {
    this.bookKnowledgeDao = bookKnowledgeDao;
    this.bookCastMemoryDao = bookCastMemoryDao;
    this.castCharacterDao = castCharacterDao;
    this.chapterRoleAssignmentDao = chapterRoleAssignmentDao;
    this.readAloudVoiceDao = readAloudVoiceDao;
    this.voicePoolStore = voicePoolStore;
    this.bookCastStore = bookCastStore;
    this.presetStore = presetStore;
  }

  /** 上游 parse(memory)：整表解析。 */
  parse(memory: string): MemoryLine[] {
    const out: MemoryLine[] = [];
    for (const raw of memory.split('\n')) {
      const line = raw.trim();
      if (line === '') continue;
      const parts = line.split(/[｜|]/).map((p: string) => p.trim());
      const row = new MemoryLine();
      row.name = parts.length > 0 ? parts[0] : '';
      row.aliases = (parts.length > 1 ? parts[1] : '').split(/[、，,]/)
        .map((p: string) => p.trim()).filter((p: string) => p !== '');
      row.relation = parts.length > 2 ? parts[2] : '';
      row.pool = parts.length > 3 ? parts[3] : '';
      if (row.name !== '') out.push(row);
    }
    return out;
  }

  /** 上游 render(line)：一行 → 文本。 */
  render(line: MemoryLine): string {
    let out = line.name + '｜' + line.aliases.join('、') + '｜' + line.relation;
    if (line.pool !== '') out += '｜' + line.pool;
    return out;
  }

  /** 上游 aliasWords(raw)：别名拆到「一个叫得出口的称呼」，四种非称呼丢掉。 */
  aliasWords(raw: string[]): string[] {
    return splitAliases(raw).filter((word: string) =>
      !word.includes('本章') && !word.includes('？') && !word.includes('?') &&
      word !== '已有角色' && !word.startsWith('别名'));
  }

  /** 上游 replaceLine(memory, line)：主名相同的那一行原地换，没有就追加。 */
  replaceLine(memory: string, line: MemoryLine): string {
    const rendered = this.render(line);
    const lines = memory.split('\n').map((l: string) => l.trim()).filter((l: string) => l !== '');
    const at = lines.findIndex((l: string) => l.split(/[｜|]/)[0].trim() === line.name);
    if (at >= 0) { lines[at] = rendered; } else { lines.push(rendered); }
    return lines.join('\n');
  }

  /** 上游 replaceLinePool(memory, name, pool)：只换池栏；null = 没有该行或池本来如此。 */
  replaceLinePool(memory: string, name: string, pool: string): string | null {
    const mainName = name.trim();
    if (memory.trim() === '' || mainName === '') return null;
    const lines = memory.split('\n').map((l: string) => l.trim()).filter((l: string) => l !== '');
    const at = lines.findIndex((l: string) => l.split(/[｜|]/)[0].trim() === mainName);
    if (at < 0) return null;
    const fields = lines[at].split(/[｜|]/).map((p: string) => p.trim());
    while (fields.length < 4) fields.push('');
    if (fields[3] === pool) return null;
    fields[3] = pool;
    if (pool.trim() === '' && fields.length === 4) fields.splice(3, 1);
    const rendered = fields.join('｜');
    if (rendered === lines[at]) return null;
    lines[at] = rendered;
    return lines.join('\n');
  }

  /** 上游 renameLinePool(memory, from, to, pool)：主名换新 + 别名摘新名 + 池换新。 */
  renameLinePool(memory: string, from: string, to: string, pool: string): string | null {
    const target = to.trim();
    if (memory.trim() === '' || target === '') return null;
    const lines = memory.split('\n').map((l: string) => l.trim()).filter((l: string) => l !== '');
    let at = lines.findIndex((l: string) => l.split(/[｜|]/)[0].trim() === target);
    const origin = from.trim();
    if (at < 0 && origin !== '' && origin !== target) {
      at = lines.findIndex((l: string) => l.split(/[｜|]/)[0].trim() === origin);
    }
    if (at < 0) return null;
    const fields = lines[at].split(/[｜|]/).map((p: string) => p.trim());
    while (fields.length < 4) fields.push('');
    fields[0] = target;
    fields[1] = fields[1].split(/[、，,]/).map((p: string) => p.trim())
      .filter((p: string) => p !== '' && p !== target).join('、');
    fields[3] = pool;
    if (pool.trim() === '' && fields.length === 4) fields.splice(3, 1);
    const rendered = fields.join('｜');
    if (rendered === lines[at]) return null;
    lines[at] = rendered;
    return lines.join('\n');
  }

  /** 上游 mergeIdentity(line, stored, storedSummary, ledger)：一趟记忆的某一行落到档案上时怎么并。 */
  mergeIdentity(line: MemoryLine, stored: string[], storedSummary: string, ledger: MemoryLine | null): MergedIdentity {
    const ledgerAliases = new Set<string>(this.aliasWords(ledger !== null ? ledger.aliases : []));
    const userAliases = splitAliases(stored).filter((a: string) => !ledgerAliases.has(a));
    const memoryAliases = this.aliasWords(line.aliases).slice(0, MAX_ALIAS_COUNT);
    const aliases: string[] = [];
    for (const a of memoryAliases) { if (!aliases.includes(a)) aliases.push(a); }
    for (const a of userAliases) { if (!aliases.includes(a)) aliases.push(a); }
    const ownsSummary = storedSummary === '' || storedSummary === (ledger !== null ? ledger.relation : '');
    const summary = ownsSummary ? (line.relation !== '' ? line.relation : storedSummary) : storedSummary;
    const out = new MergedIdentity();
    out.aliases = aliases;
    out.summary = summary;
    out.aiAliases = memoryAliases.filter((a: string) => !userAliases.includes(a));
    out.aiSummary = ownsSummary ? summary : '';
    return out;
  }

  /** 上游 diffUserEdits(before, after)：按身份指纹配对，不按行号。 */
  diffUserEdits(before: string, after: string): UserEdits {
    const old = this.parse(before);
    const next = this.parse(after);
    const fingerprint = (line: MemoryLine): string => line.aliases.join('、') + '::' + line.relation;
    const byFingerprint = new Map<string, MemoryLine[]>();
    for (const line of old) {
      const key = fingerprint(line);
      const bucket = byFingerprint.get(key);
      if (bucket === undefined) { byFingerprint.set(key, [line]); } else { bucket.push(line); }
    }
    const used = new Set<string>();
    const edits = new UserEdits();
    for (const to of next) {
      const matches = (byFingerprint.get(fingerprint(to)) ?? []).filter((m: MemoryLine) => !used.has(m.name));
      if (matches.length !== 1) continue;
      const from = matches[0];
      used.add(from.name);
      if (from.name !== to.name) edits.renames.push([from.name, to.name]);
      if (from.pool !== to.pool) edits.poolChanges.push([to.name, to.pool]);
    }
    return edits;
  }

  /** 上游 isThrowawayExtra(name)：编号路人/复数集体/方位称谓。 */
  isThrowawayExtra(name: string): boolean {
    const trimmed = name.trim();
    if (trimmed.length < 2 || trimmed.length > 6) return false;
    if (trimmed.endsWith('们')) return true;
    if (trimmed.startsWith('旁边') || trimmed.startsWith('其他') || trimmed.startsWith('周围')) return true;
    const last = trimmed.charAt(trimmed.length - 1);
    const head = trimmed.substring(0, trimmed.length - 1);
    return HEAVENLY_STEMS.includes(last) && EXTRA_TITLES.has(head);
  }

  /** 上游 dropThrowawayExtras(memory)：一次性群杂那几行去掉；主名被别人别名记着的行留。 */
  dropThrowawayExtras(memory: string): string {
    const rows: MemoryRow[] = [];
    for (const raw of memory.split('\n')) {
      const line = raw.trim();
      if (line === '') continue;
      const fields = line.split(/[｜|]/).map((p: string) => p.trim());
      const row = new MemoryRow();
      row.line = line;
      row.name = fields[0];
      row.aliasField = fields.length > 1 ? fields[1] : '';
      rows.push(row);
    }
    const keepers = rows.filter((row) => !this.isThrowawayExtra(row.name));
    return rows.filter((row) =>
      !this.isThrowawayExtra(row.name) || keepers.some((k) => k.aliasField.includes(row.name)))
      .map((row) => row.line).join('\n');
  }

  /** 上游 syncCharacterRow(bookUrl, previousName, name, pool)：角色行改了主名或池 → 记忆跟着改。 */
  async syncCharacterRow(bookUrl: string, previousName: string, name: string, pool: string): Promise<void> {
    await this.presetStore.memoryMutex.withLock(async () => {
      if (bookUrl === '') return;
      const profiles = await this.bookKnowledgeDao.getCharacterProfiles(bookUrl, 500);
      for (const profile of profiles) {
        if (profile.name === previousName || profile.name === name) {
          this.presetStore.markProfileEdited(bookUrl, profile.id, false);
        }
      }
      const row = await this.bookCastMemoryDao.get(bookUrl);
      if (row === null) return;
      const next = this.renameLinePool(row.memory, previousName, name, pool);
      if (next === null) return;
      const copy = new BookCastMemory();
      copy.bookUrl = row.bookUrl;
      copy.memory = next;
      copy.updatedAt = Date.now();
      await this.bookCastMemoryDao.upsert(copy);
    });
  }

  /** 上游 reconcilePoolsWithCast(bookUrl, memory)：池栏按配音行的当前值重刷。 */
  async reconcilePoolsWithCast(bookUrl: string, memory: string): Promise<string> {
    if (bookUrl === '' || memory === '') return memory;
    const poolByName = new Map<string, string>();
    for (const row of await this.castCharacterDao.getByBook(bookUrl)) {
      poolByName.set(row.name, row.poolLabel);
    }
    if (poolByName.size === 0) return memory;
    const lines = memory.split('\n').map((l: string) => l.trim()).filter((l: string) => l !== '');
    const out: string[] = [];
    for (const line of lines) {
      const name = line.split(/[｜|]/)[0].trim();
      const pool = poolByName.get(name);
      if (pool === undefined) { out.push(line); continue; }
      const replaced = this.replaceLinePool(line, name, pool);
      out.push(replaced !== null ? replaced : line);
    }
    return out.join('\n');
  }

  /**
   * 上游 applyMemoryToProfiles(bookUrl, memory, aiLedger, fromAi)（internal）：
   * 记忆 → 档案。返回实际写入的 AI 所有权。
   */
  async applyMemoryToProfiles(bookUrl: string, memory: string,
    aiLedger: Map<string, IdentityOwnership>, fromAi: boolean): Promise<Map<string, IdentityOwnership>> {
    if (bookUrl === '' || memory === '') return aiLedger;
    const ledger = new Map<string, IdentityOwnership>(aiLedger);
    const byName = new Map<string, BookCharacterProfile>();
    for (const profile of await this.bookKnowledgeDao.getCharacterProfiles(bookUrl, 500)) {
      if (profile.bookUrl === bookUrl) byName.set(profile.name, profile);
    }
    for (const line of this.parse(memory)) {
      const profile = byName.get(line.name);
      if (profile === undefined) continue;
      const owned = ledger.get(profile.id);
      let previous: MemoryLine | null = null;
      if (owned !== undefined && fromAi) {
        previous = new MemoryLine();
        previous.name = profile.name;
        previous.aliases = owned.aliases;
        previous.relation = owned.summary;
        previous.pool = '';
      }
      const merged = this.mergeIdentity(line, aliasNamesOf(profile), profile.summary, previous);
      const poolCandidate = this.voicePoolStore.poolNameOrEmpty(profile.voiceAgeBand);
      const copy = copyBookCharacterProfile(profile);
      copy.aliasesJson = JSON.stringify(merged.aliases);
      copy.summary = merged.summary;
      copy.voiceAgeBand = poolCandidate !== '' ? poolCandidate : profile.voiceAgeBand;
      copy.updatedAt = Date.now();
      if (JSON.stringify(copy) !== JSON.stringify(profile)) {
        await this.bookKnowledgeDao.upsertCharacterProfile(copy);
      }
      if (fromAi) {
        ledger.set(profile.id, new IdentityOwnership(
          profile.id, merged.aiAliases, merged.aiSummary,
          owned !== undefined && owned.userEdited,
          owned !== undefined && owned.aiCreated,
        ));
      } else {
        ledger.set(profile.id, new IdentityOwnership(
          profile.id, [], '', true,
          owned !== undefined && owned.aiCreated,
        ));
      }
    }
    return ledger;
  }

  /** 上游 untouchedProfile(profile, owned)（private）：缺来源/用户存过/AI 没写全 → 不自动停用。 */
  private untouchedProfile(profile: BookCharacterProfile, owned: IdentityOwnership | undefined): boolean {
    if (owned === undefined) return false;
    if (!owned.aiCreated || owned.userEdited) return false;
    if (profile.avatarUri !== null && profile.avatarUri !== '') return false;
    if (profile.role !== '' || profile.personality !== '') return false;
    if (profile.voiceGender !== 'unknown') return false;
    if (profile.tagsJson !== '' && profile.tagsJson !== '[]') return false;
    if (profile.summary !== '' && profile.summary !== owned.summary) return false;
    return splitAliases(aliasNamesOf(profile)).every((a: string) => owned.aliases.includes(a));
  }

  /** 上游 applyUserEdits(bookUrl, edits)：用户改的主名与池写回配音角色与官方档案。 */
  async applyUserEdits(bookUrl: string, edits: UserEdits): Promise<number> {
    if (bookUrl === '' || edits.isEmpty) return 0;
    let refused = 0;
    for (const pair of edits.renames) {
      const from = pair[0];
      const target = pair[1].trim();
      const rows = await this.castRowsNamed(bookUrl, from);
      const profile = await this.profileNamed(bookUrl, from);
      const targetTaken = target !== from &&
        ((await this.castRowsNamed(bookUrl, target)).length > 0 ||
          (await this.profileNamed(bookUrl, target)) !== null);
      if (target === '' || !CastMarkers.isValidName(target) || targetTaken) {
        refused += 1;
        continue;
      }
      if (rows.length === 0) {
        if (profile !== null && profile.name !== target) {
          const copy = copyBookCharacterProfile(profile);
          copy.name = target;
          copy.updatedAt = Date.now();
          await this.bookKnowledgeDao.upsertCharacterProfile(copy);
        }
        continue;
      }
      for (const row of rows) {
        await this.bookCastStore.updateCharacter(bookUrl, row.id, target, row.poolLabel, row.voiceId, row.voiceEffect);
      }
    }
    for (const pair of edits.poolChanges) {
      const name = pair[0];
      const pool = pair[1];
      const rows = await this.castRowsNamed(bookUrl, name);
      if (rows.length === 0) {
        const target = pool.trim().substring(0, 12);
        const profile = await this.profileNamed(bookUrl, name);
        if (profile !== null && this.voicePoolStore.poolNameOrEmpty(profile.voiceAgeBand) !== target) {
          const copy = copyBookCharacterProfile(profile);
          copy.voiceAgeBand = target;
          copy.updatedAt = Date.now();
          await this.bookKnowledgeDao.upsertCharacterProfile(copy);
        }
        continue;
      }
      for (const row of rows) {
        if (row.poolLabel !== pool.trim().substring(0, 12)) {
          await this.bookCastStore.updateCharacter(bookUrl, row.id, row.name, pool, row.voiceId, row.voiceEffect);
        }
      }
    }
    return refused;
  }

  /** 上游 castRowsNamed(bookUrl, name)（private）。 */
  private async castRowsNamed(bookUrl: string, name: string) {
    const rows = await this.castCharacterDao.getByBook(bookUrl);
    return rows.filter((r) => r.name === name);
  }

  /** 上游 profileNamed(bookUrl, name)（private）：只认名字完全相等。 */
  private async profileNamed(bookUrl: string, name: string): Promise<BookCharacterProfile | null> {
    const profiles = await this.bookKnowledgeDao.getCharacterProfiles(bookUrl, 500);
    for (const profile of profiles) {
      if (profile.bookUrl === bookUrl && profile.name === name) return profile;
    }
    return null;
  }

  /** 上游 applyProfileToMemory(bookUrl, profile)：档案 → 记忆，整行替换。 */
  async applyProfileToMemory(bookUrl: string, profile: BookCharacterProfile): Promise<void> {
    await this.presetStore.memoryMutex.withLock(async () => {
      if (bookUrl === '' || profile.name === '') return;
      this.presetStore.markProfileEdited(bookUrl, profile.id, true);
      const row = await this.bookCastMemoryDao.get(bookUrl);
      if (row === null) return;
      const line = new MemoryLine();
      line.name = profile.name;
      line.aliases = aliasNamesOf(profile);
      line.relation = profile.summary;
      line.pool = this.voicePoolStore.poolNameOrEmpty(profile.voiceAgeBand);
      const next = this.replaceLine(row.memory, line);
      if (next === row.memory) return;
      const copy = new BookCastMemory();
      copy.bookUrl = row.bookUrl;
      copy.memory = next;
      copy.updatedAt = Date.now();
      await this.bookCastMemoryDao.upsert(copy);
    });
  }

  /**
   * 上游 pruneStaleProfiles(bookUrl, memory)：一趟跑完把人物列表收回「记忆里有 + 真分配过」。
   * 动一条要三条同时成立；停用而不是删档案；cast_characters 行一起删。
   */
  async pruneStaleProfiles(bookUrl: string, memory: string): Promise<number> {
    return this.presetStore.memoryMutex.withLock(async (): Promise<number> => {
      if (bookUrl === '' || memory === '') return 0;
      const known = new Set<string>();
      for (const line of this.parse(memory)) {
        known.add(line.name);
        for (const alias of this.aliasWords(line.aliases)) known.add(alias);
      }
      const refs = await this.chapterRoleAssignmentDao.getCastRefsForBook(bookUrl);
      const spokenIds = new Set<string>(refs.map((r) => r.characterId));
      const spokenNames = new Set<string>(refs.map((r) => r.characterName));
      const ledger = this.presetStore.identityOwnership(bookUrl);
      const rows = await this.castCharacterDao.getByBook(bookUrl);
      const lockedIds = new Set<string>();
      for (const binding of await this.readAloudVoiceDao.getBindings(bookUrl)) {
        if (binding.subjectType === 'character' && binding.locked) lockedIds.add(binding.subjectId);
      }
      const stale: BookCharacterProfile[] = [];
      for (const profile of await this.bookKnowledgeDao.getCharacterProfiles(bookUrl, 500)) {
        if (profile.status !== STATUS_ACTIVE) continue;
        if (spokenIds.has(profile.id) || spokenNames.has(profile.name)) continue;
        if (known.has(profile.name) || aliasNamesOf(profile).some((a) => known.has(a))) continue;
        if (!this.untouchedProfile(profile, ledger.get(profile.id))) continue;
        const castRows = rows.filter((r) => r.id === profile.id || r.name === profile.name);
        if (lockedIds.has(profile.id) || castRows.some((r) =>
          lockedIds.has(r.id) || r.voiceEffect !== '' || r.bubbleRuleJson !== '' || r.sortOrder !== 0)) continue;
        stale.push(profile);
      }
      if (stale.length === 0) return 0;
      for (const profile of stale) {
        for (const row of rows.filter((r) => r.id === profile.id || (r.name === profile.name && !spokenIds.has(r.id)))) {
          await this.castCharacterDao.delete(row.id);
        }
        const copy = copyBookCharacterProfile(profile);
        copy.status = STATUS_DISABLED;
        copy.updatedAt = Date.now();
        await this.bookKnowledgeDao.upsertCharacterProfile(copy);
      }
      Logger.warn('AI 分配角色：' + stale.length + ' 个没再出场的人物退出配音（' +
        stale.slice(0, 8).map((p) => p.name).join('、') + '）');
      return stale.length;
    });
  }
}
