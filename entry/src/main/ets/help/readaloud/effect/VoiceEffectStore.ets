import { VoiceEffectPreset } from '../../../data/entities/VoiceEffectPreset';
import { VoiceEffectDao } from '../../../data/dao/VoiceEffectDao';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';

/**
 * VoiceEffectStore —— 上游 help/readaloud/effect/VoiceEffectStore.kt（233 行，object）逐项复刻。
 * 变声器的读写出口（管理页与朗读服务都只经这里）。
 *
 * 形态差异：Kotlin object + appDb -> 构造注入两 DAO；GSON -> JSON.parse/JSON.stringify；
 * @Volatile version -> 普通字段（单线程事件循环内自增即可）；Kotlin 快照 Map -> 本端同构字段。
 */

export const REVERB_NONE: number = 0;
export const REVERB_SMALL_ROOM: number = 1;
export const REVERB_MEDIUM_ROOM: number = 2;
export const REVERB_LARGE_ROOM: number = 3;
export const REVERB_MEDIUM_HALL: number = 4;
export const REVERB_LARGE_HALL: number = 5;
export const REVERB_PLATE: number = 6;

/** 上游 NONE：「无变声」选项的取值（角色表里存空串）。 */
export const VOICE_EFFECT_NONE: string = '';

/** 上游 THOUGHT_EFFECT：「心声混响」内置预设名（单引号台词默认套）。 */
export const THOUGHT_EFFECT: string = '心声混响';

/** 上游 data class copy() 的投影：VoiceEffectPreset 全字段浅拷贝。 */
function copyVoiceEffectPreset(source: VoiceEffectPreset): VoiceEffectPreset {
  const copy = new VoiceEffectPreset();
  copy.name = source.name;
  copy.pitch = source.pitch;
  copy.speed = source.speed;
  copy.reverbPreset = source.reverbPreset;
  copy.metal = source.metal;
  copy.enabled = source.enabled;
  copy.order = source.order;
  copy.builtin = source.builtin;
  copy.createdAt = source.createdAt;
  copy.updatedAt = source.updatedAt;
  return copy;
}

function jsonStringOf(raw: Record<string, Object>, key: string, fallback: string): string {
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

/** 上游 GSON 反序列化 VoiceEffectPreset 的逐字段读（缺字段回实体默认值）。 */
function voiceEffectPresetFromJson(raw: Record<string, Object>): VoiceEffectPreset {
  const row = new VoiceEffectPreset();
  row.name = jsonStringOf(raw, 'name', row.name);
  row.pitch = jsonNumberOf(raw, 'pitch', row.pitch);
  row.speed = jsonNumberOf(raw, 'speed', row.speed);
  row.reverbPreset = jsonNumberOf(raw, 'reverbPreset', row.reverbPreset);
  row.metal = jsonBooleanOf(raw, 'metal', row.metal);
  row.enabled = jsonBooleanOf(raw, 'enabled', row.enabled);
  row.order = jsonNumberOf(raw, 'order', row.order);
  row.builtin = jsonBooleanOf(raw, 'builtin', row.builtin);
  row.createdAt = jsonNumberOf(raw, 'createdAt', row.createdAt);
  row.updatedAt = jsonNumberOf(raw, 'updatedAt', row.updatedAt);
  return row;
}

export class VoiceEffectStore {
  private readonly voiceEffectDao: VoiceEffectDao;
  private readonly castCharacterDao: CastCharacterDao;

  /** 上游 @Volatile version：每次写库 +1，朗读侧据此决定要不要重取快照。 */
  version: number = 0;

  private presets: Map<string, VoiceEffectPreset> = new Map();
  private effectsOfCharacter: Map<string, string> = new Map();
  private loadedVersion: number = -1;

  constructor(voiceEffectDao: VoiceEffectDao, castCharacterDao: CastCharacterDao) {
    this.voiceEffectDao = voiceEffectDao;
    this.castCharacterDao = castCharacterDao;
  }

  /** 上游 usableName(name)：这个名字的预设此刻能用返回它自己，否则 NONE。 */
  async usableName(name: string): Promise<string> {
    const enabled = await this.enabledNames();
    return enabled.includes(name) ? name : VOICE_EFFECT_NONE;
  }

  /** 上游 builtins()：内置预设（平台音高/混响/带通组合的免费方案）。 */
  builtins(): VoiceEffectPreset[] {
    const p1 = new VoiceEffectPreset();
    p1.name = '魔王'; p1.pitch = 0.62; p1.speed = 0.92; p1.reverbPreset = REVERB_LARGE_HALL; p1.builtin = true;
    const p2 = new VoiceEffectPreset();
    p2.name = '哥布林'; p2.pitch = 1.9; p2.speed = 1.25; p2.builtin = true;
    const p3 = new VoiceEffectPreset();
    p3.name = '机器人'; p3.pitch = 1.08; p3.metal = true; p3.builtin = true;
    const p4 = new VoiceEffectPreset();
    p4.name = '心声混响'; p4.pitch = 0.97; p4.speed = 0.95; p4.reverbPreset = REVERB_MEDIUM_ROOM; p4.builtin = true;
    return [p1, p2, p3, p4];
  }

  /** 上游 list()：预设表为空时先补内置预设。 */
  async list(): Promise<VoiceEffectPreset[]> {
    if ((await this.voiceEffectDao.count()) === 0) { await this.seedBuiltins(); }
    const all = await this.voiceEffectDao.getAll();
    this.presets = new Map<string, VoiceEffectPreset>();
    for (const preset of all) { this.presets.set(preset.name, preset); }
    return all;
  }

  /** 上游 enabledNames()：分配悬浮窗下拉项（启用的预设）。 */
  async enabledNames(): Promise<string[]> {
    const rows = await this.list();
    return rows.filter((p: VoiceEffectPreset) => p.enabled).map((p: VoiceEffectPreset) => p.name);
  }

  /** 上游 seedBuiltins()（private）。 */
  private async seedBuiltins(): Promise<void> {
    const builtins = this.builtins();
    for (let index = 0; index < builtins.length; index++) {
      const preset = builtins[index];
      const copy = copyVoiceEffectPreset(preset);
      copy.order = index;
      await this.voiceEffectDao.insertIgnore(copy);
    }
  }

  /** 上游 save(preset)：新建/改名保存，同名覆盖。 */
  async save(preset: VoiceEffectPreset): Promise<void> {
    const old = await this.voiceEffectDao.getOne(preset.name);
    if (old === null) {
      let maxOrder = 0;
      for (const row of await this.list()) { maxOrder = Math.max(maxOrder, row.order); }
      const copy = copyVoiceEffectPreset(preset);
      copy.order = maxOrder + 1;
      copy.createdAt = Date.now();
      await this.voiceEffectDao.insert(copy);
    } else {
      const copy = copyVoiceEffectPreset(preset);
      copy.builtin = old.builtin;
      copy.createdAt = old.createdAt;
      copy.updatedAt = Date.now();
      await this.voiceEffectDao.update(copy);
    }
    this.bump();
  }

  /** 上游 setEnabled(name, enabled)。 */
  async setEnabled(name: string, enabled: boolean): Promise<void> {
    const row = await this.voiceEffectDao.getOne(name);
    if (row !== null) {
      const copy = copyVoiceEffectPreset(row);
      copy.enabled = enabled;
      copy.updatedAt = Date.now();
      await this.voiceEffectDao.update(copy);
    }
    this.bump();
  }

  /** 上游 delete(name)。 */
  async delete(name: string): Promise<void> {
    await this.voiceEffectDao.deleteByName(name);
    this.bump();
  }

  /** 上游 restoreBuiltins()：恢复被删掉的内置预设。 */
  async restoreBuiltins(): Promise<void> {
    const builtins = this.builtins();
    for (let index = 0; index < builtins.length; index++) {
      const preset = builtins[index];
      const copy = copyVoiceEffectPreset(preset);
      copy.order = -100 + index;
      await this.voiceEffectDao.insertIgnore(copy);
    }
    this.bump();
  }

  /** 上游 saveOrder(names)：管理页整体写回顺序。 */
  async saveOrder(names: string[]): Promise<void> {
    const rows = await this.list();
    const byName = new Map<string, VoiceEffectPreset>();
    for (const row of rows) { byName.set(row.name, row); }
    for (let index = 0; index < names.length; index++) {
      const row = byName.get(names[index]);
      if (row !== undefined) {
        const copy = copyVoiceEffectPreset(row);
        copy.order = index;
        await this.voiceEffectDao.update(copy);
      }
    }
    this.bump();
  }

  /** 上游 exportText()。 */
  async exportText(): Promise<string> {
    return JSON.stringify(await this.list());
  }

  /** 上游 importText(json)：同名覆盖参数，新名字追加；返回导入条数，格式不对 0。 */
  async importText(json: string): Promise<number> {
    let rows: VoiceEffectPreset[] = [];
    try {
      const parsed = JSON.parse(json) as Object;
      if (!Array.isArray(parsed)) return 0;
      const items = parsed as Object[];
      for (const item of items) {
        if (item === null || typeof item !== 'object' || Array.isArray(item)) continue;
        const row = voiceEffectPresetFromJson(item as Record<string, Object>);
        row.name = row.name.trim();
        if (row.name !== '') rows.push(row);
      }
    } catch (error) {
      return 0;
    }
    if (rows.length === 0) return 0;
    let nextOrder = 0;
    for (const row of await this.list()) { nextOrder = Math.max(nextOrder, row.order); }
    nextOrder += 1;
    for (const row of rows) {
      const old = await this.voiceEffectDao.getOne(row.name);
      const copy = copyVoiceEffectPreset(row);
      copy.order = old !== null ? old.order : nextOrder;
      if (old === null) nextOrder += 1;
      await this.voiceEffectDao.insert(copy);
    }
    this.bump();
    return rows.length;
  }

  // ---- 朗读侧（同步快照） ----

  /** 上游 refresh()：每章准备时刷一次；版本没变且快照非空就是空操作。 */
  async refresh(): Promise<void> {
    if (this.loadedVersion === this.version && this.effectsOfCharacter.size > 0) return;
    this.presets = new Map<string, VoiceEffectPreset>();
    for (const row of await this.voiceEffectDao.getAll()) { this.presets.set(row.name, row); }
    this.effectsOfCharacter = new Map<string, string>();
    for (const row of await this.castCharacterDao.getAllGlobal()) {
      if (row.voiceEffect !== '') this.effectsOfCharacter.set(row.id, row.voiceEffect);
    }
    this.loadedVersion = this.version;
  }

  /** 上游 byName(name)：这个名字的预设（停用的算没有）。 */
  byName(name: string): VoiceEffectPreset | null {
    const row = this.presets.get(name);
    return row !== undefined && row.enabled ? row : null;
  }

  /** 上游 needsSessionEffect(preset)：会话级效果（混响/金属感）。 */
  needsSessionEffect(preset: VoiceEffectPreset | null): boolean {
    return preset !== null && (preset.reverbPreset !== REVERB_NONE || preset.metal);
  }

  /** 上游 ofCharacter(characterId)：这个角色说话时该套哪个预设。 */
  ofCharacter(characterId: string | null): VoiceEffectPreset | null {
    if (characterId === null || characterId === '') return null;
    const effectName = this.effectsOfCharacter.get(characterId);
    if (effectName === undefined) return null;
    return this.byName(effectName);
  }

  /** 上游 ofSpeech(paragraphEffect, characterId)：段级优先，没设段级才跟随角色全局。 */
  ofSpeech(paragraphEffect: string | null, characterId: string | null): VoiceEffectPreset | null {
    if (paragraphEffect !== null && paragraphEffect !== '') {
      const byParagraph = this.byName(paragraphEffect);
      if (byParagraph !== null) return byParagraph;
    }
    return this.ofCharacter(characterId);
  }

  /** 上游 forgetCharacter(characterId)：角色删掉时忘掉快照。 */
  async forgetCharacter(characterId: string): Promise<void> {
    if (!this.effectsOfCharacter.has(characterId)) return;
    this.effectsOfCharacter.delete(characterId);
    this.bump();
  }

  /** 上游 invalidateCharacters()：角色列改写后必须调一次。 */
  async invalidateCharacters(): Promise<void> {
    this.effectsOfCharacter = new Map<string, string>();
    this.bump();
  }

  /** 上游 bump()（private）。 */
  private bump(): void {
    this.version += 1;
  }
}
