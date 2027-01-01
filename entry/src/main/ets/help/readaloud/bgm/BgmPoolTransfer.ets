import { BgmPoolMember } from '../../../data/entities/BgmPoolMember';
import { BgmTrackEntity } from '../../../data/entities/BgmTrackEntity';
import { BgmPoolDao } from '../../../data/dao/BgmPoolDao';
import { BgmPoolStore, BgmFsPort } from './BgmPoolStore';
import { util } from '@kit.ArkTS';

/**
 * BgmPoolTransfer —— 上游 help/readaloud/cast/BgmPoolTransfer.kt（406 行，object）纯逻辑子集。
 * 背景音乐池的导出/导入：zip 包，音频在包里（manifest.json + audio/<entryName>）。
 *
 * 为什么是 zip：BgmTrackEntity.path 是应用私有目录下的绝对路径副本，只导 JSON 换台设备
 * 路径全是死的。所以配乐连同文件一起打包带走。
 *
 * zip 布局（exportZip 唯一写方，importZip 唯一读方）：
 *   manifest.json          清单：分组树 + 池 + 曲目 + 曲目归属
 *   audio/<entryName>      一条曲目一个文件，原始字节不转码
 *
 * 清单里绝不出现 path（本机绝对路径到别的设备毫无意义）；落库路径由 importZip 重新生成。
 * id 与名字分工：groups[].id 只在包内串父子关系，落库换新 UUID；池和曲目按名字互相引用。
 *
 * 形态差异：java.util.zip -> ZipArchivePort 平台替身（档 4；产品接线侧 CoreFileKit/三方库落）；
 * Kotlin object + appDb -> 构造注入 BgmPoolDao + BgmPoolStore；GSON -> JSON.parse/stringify；
 * 文件复制经 BgmFsPort（批 4 BgmPoolStore 同款注入）。
 */

export const BGM_KIND: string = 'legado-bgm-pools';
export const BGM_VERSION: number = 1;
export const BGM_MANIFEST_NAME: string = 'manifest.json';
export const BGM_AUDIO_DIR: string = 'audio';

const MAX_POOL_NAME: number = 12;
const MAX_GROUP_NAME: number = 12;
const MAX_ENTRY_COUNT: number = 4096;
const MAX_TOTAL_BYTES: number = 512 * 1024 * 1024;

/** 平台替身（档 4）：zip 打包/解包。pack/unpack 由产品接线侧实现；case 内为内存实现。 */
export interface BgmZipEntryInput {
  path: string;
  sourcePath: string;
}
export interface BgmZipArchivePort {
  /** 打包：entries（path=包内路径, sourcePath=源文件）写入 targetPath。 */
  pack(targetPath: string, entries: BgmZipEntryInput[]): void;
  /** 解包：只收 manifest 与 audio/ 下条目（越界/超限拒绝），解到 rootDir。返回解出的包内路径列表。 */
  unpack(sourcePath: string, rootDir: string): string[];
}

/** 上游 Summary：导出/导入共用。 */
export class BgmTransferSummary {
  groups: number = 0;
  pools: number = 0;
  tracks: number = 0;
  skippedMissing: number = 0;
  get isEmpty(): boolean { return this.groups === 0 && this.pools === 0 && this.tracks === 0 && this.skippedMissing === 0; }
}

/** 上游 Manifest/GroupDto/PoolDto/TrackDto：JSON 键与 @SerializedName 一致。 */
export class BgmManifestGroup {
  id: string = '';
  name: string = '';
  parentId: string = '';
  order: number = 0;
  enabled: boolean = true;
}
export class BgmManifestPool {
  name: string = '';
  groupId: string = '';
  order: number = 0;
  enabled: boolean = true;
}
export class BgmManifestTrack {
  name: string = '';
  entryName: string = '';
  durationMs: number = 0;
  sizeBytes: number = 0;
  volume: number = 1;
  enabled: boolean = true;
  order: number = 0;
  pools: string[] = [];
}
export class BgmManifest {
  kind: string = BGM_KIND;
  version: number = BGM_VERSION;
  exportedAt: number = 0;
  groups: BgmManifestGroup[] = [];
  pools: BgmManifestPool[] = [];
  tracks: BgmManifestTrack[] = [];
}

/** 上游 sanitizeName/sanitizePoolName/sanitizeGroupName（private）：trim + 分隔符换下划线 + 截断。 */
function sanitizeName(name: string | null): string {
  const trimmed = (name ?? '').trim();
  return trimmed.split('/').join('_');
}
function sanitizePoolName(name: string | null): string {
  return sanitizeName(name).substring(0, MAX_POOL_NAME);
}
function sanitizeGroupName(name: string | null): string {
  return sanitizeName(name).substring(0, MAX_GROUP_NAME);
}

/** 上游 safeFilePart(name)（private）：抹路径分隔符与控制字符，压到 64 字，空名兜底 bgm。 */
function safeFilePart(name: string): string {
  let cleaned = '';
  for (const ch of name.trim()) {
    const code = ch.codePointAt(0) ?? 0;
    if (code < 0x20 || ch === '\\' || ch === '/' || ch === ':' || ch === '*' || ch === '?' ||
      ch === '"' || ch === '<' || ch === '>' || ch === '|') {
      cleaned += '_';
    } else {
      cleaned += ch;
    }
  }
  cleaned = cleaned.replace(/^[._]+/, '').replace(/[._]+$/, '');
  const trimmed = cleaned.substring(0, 64);
  return trimmed !== '' ? trimmed : 'bgm';
}

/** 上游 extensionOf(fileName)（private）：认不出来当 mp3。 */
function extensionOf(fileName: string): string {
  const dot = fileName.lastIndexOf('.');
  if (dot < 0) return 'mp3';
  const ext = fileName.substring(dot + 1).toLowerCase();
  return /^[a-z0-9]{1,8}$/.test(ext) ? ext : 'mp3';
}

/** 上游 resolveAudioEntry(root, entryName)（private）：entryName 只许指向 audio/ 下；越界/缺失 null。 */
function resolveAudioEntry(root: string, entryName: string | null, fs: BgmFsPort): string | null {
  const relative = (entryName ?? '').trim();
  if (relative === '' || relative.startsWith('/') || relative.includes('\\')) return null;
  const parts = relative.split('/');
  for (const part of parts) {
    if (part === '' || part === '.' || part === '..') return null;
  }
  const audioRoot = root + '/' + BGM_AUDIO_DIR;
  const target = audioRoot + '/' + relative;
  if (!target.startsWith(audioRoot + '/')) return null;
  return fs.exists(target) ? target : null;
}

/** 上游 collisionFreeName(dir, baseName, extension)（private）：撞了 _1、_2 往后加。 */
function collisionFreeName(dir: string, baseName: string, extension: string, fs: BgmFsPort): string {
  let target = dir + '/' + baseName + '.' + extension;
  let index = 1;
  while (fs.exists(target)) {
    target = dir + '/' + baseName + '_' + index + '.' + extension;
    index += 1;
  }
  return target;
}

export class BgmPoolTransfer {
  private readonly bgmPoolDao: BgmPoolDao;
  private readonly bgmPoolStore: BgmPoolStore;
  private readonly fs: BgmFsPort;
  private readonly zip: BgmZipArchivePort;

  private readonly externalFilesDir: string;

  constructor(bgmPoolDao: BgmPoolDao, bgmPoolStore: BgmPoolStore, fs: BgmFsPort, zip: BgmZipArchivePort,
    externalFilesDir: string) {
    this.bgmPoolDao = bgmPoolDao;
    this.bgmPoolStore = bgmPoolStore;
    this.fs = fs;
    this.zip = zip;
    this.externalFilesDir = externalFilesDir;
  }

  /**
   * 上游 exportZip(output)：写包——分组树 + 池 + 全部配乐，音频从 path 指向的副本读。
   * 副本已经不在了的行不进包（也计数）。
   */
  async exportZip(outputPath: string): Promise<BgmTransferSummary> {
    const groups = await this.bgmPoolStore.listGroups();
    const pools = await this.bgmPoolStore.listPools();
    const tracks = await this.bgmPoolDao.getAll();
    const poolNames = new Map<string, string>();
    for (const pool of pools) { poolNames.set(pool.id, pool.name); }
    const membersByTrack = new Map<string, string[]>();
    for (const m of await this.bgmPoolDao.getAllMembers()) {
      const bucket = membersByTrack.get(m.trackId);
      const poolName = poolNames.get(m.poolId);
      if (poolName === undefined) continue;
      if (bucket === undefined) { membersByTrack.set(m.trackId, [poolName]); } else { bucket.push(poolName); }
    }
    let exported = 0;
    let missing = 0;
    const entries: BgmZipEntryInput[] = [];
    const trackDtos: BgmManifestTrack[] = [];
    for (let index = 0; index < tracks.length; index++) {
      const track = tracks[index];
      if (!this.fs.exists(track.path)) {
        missing += 1;
        continue;
      }
      // 包内工作文件名：净化后的显示名 + 下标，保证包内不重名
      const entryName = safeFilePart(track.name) + '_' + index + '.' + extensionOf(track.path);
      entries.push({ path: BGM_AUDIO_DIR + '/' + entryName, sourcePath: track.path });
      const dto = new BgmManifestTrack();
      dto.name = track.name;
      dto.entryName = entryName;
      dto.durationMs = track.durationMs;
      dto.sizeBytes = track.sizeBytes;
      dto.volume = track.volume;
      dto.enabled = track.enabled;
      dto.order = track.order;
      dto.pools = membersByTrack.get(track.id) ?? [];
      if (dto.pools.length === 0) { dto.pools = []; }
      trackDtos.push(dto);
      exported += 1;
    }
    const manifest = new BgmManifest();
    manifest.exportedAt = Date.now();
    manifest.groups = groups.map((g) => {
      const dto = new BgmManifestGroup();
      dto.id = g.id; dto.name = g.name; dto.parentId = g.parentId;
      dto.order = g.order; dto.enabled = g.enabled;
      return dto;
    });
    manifest.pools = pools.map((p) => {
      const dto = new BgmManifestPool();
      dto.name = p.name; dto.groupId = p.groupId; dto.order = p.order; dto.enabled = p.enabled;
      return dto;
    });
    manifest.tracks = trackDtos;
    // 清单放最后写：读方整包解完再读清单
    const manifestPath = outputPath + '.manifest.tmp';
    this.fs.writeTextFile(manifestPath, JSON.stringify(manifest));
    entries.push({ path: BGM_MANIFEST_NAME, sourcePath: manifestPath });
    this.zip.pack(outputPath, entries);
    const summary = new BgmTransferSummary();
    summary.groups = groups.length;
    summary.pools = pools.length;
    summary.tracks = exported;
    summary.skippedMissing = missing;
    return summary;
  }

  /**
   * 上游 importZip(input)：收包——先解包（校验路径与大小上限），再按清单落库，全程只增不删。
   * 分组/池同名复用；曲目本机已有同名直接复用；新行才复制音频；归属增量插行。
   * 包里缺音频的曲目整条跳过并计数，池归属一起不写。
   */
  async importZip(sourcePath: string, extractedRoot: string): Promise<BgmTransferSummary> {
    const summary = new BgmTransferSummary();
    // 解包（ZipArchivePort 负责路径/大小上限校验；坏包抛 IllegalArgumentException 语义）
    const extracted = this.zip.unpack(sourcePath, extractedRoot);
    if (extracted.length > MAX_ENTRY_COUNT) { throw new Error('bad package: too many entries'); }
    // 读清单
    const manifestPath = extractedRoot + '/' + BGM_MANIFEST_NAME;
    if (!this.fs.exists(manifestPath)) { throw new Error('bad package: no manifest'); }
    let manifest: BgmManifest;
    try {
      const parsed = JSON.parse(this.fs.readTextFile(manifestPath)) as Record<string, Object>;
      if (parsed['kind'] !== BGM_KIND || parsed['tracks'] === undefined) {
        throw new Error('bad package: manifest');
      }
      manifest = new BgmManifest();
      manifest.kind = String(parsed['kind'] ?? '');
      manifest.version = Number(parsed['version'] ?? 0);
      manifest.exportedAt = Number(parsed['exportedAt'] ?? 0);
      for (const g of (parsed['groups'] ?? []) as Record<string, Object>[]) {
        const dto = new BgmManifestGroup();
        dto.id = String(g['id'] ?? ''); dto.name = String(g['name'] ?? '');
        dto.parentId = String(g['parentId'] ?? ''); dto.order = Number(g['order'] ?? 0);
        dto.enabled = g['enabled'] !== false;
        manifest.groups.push(dto);
      }
      for (const p of (parsed['pools'] ?? []) as Record<string, Object>[]) {
        const dto = new BgmManifestPool();
        dto.name = String(p['name'] ?? ''); dto.groupId = String(p['groupId'] ?? '');
        dto.order = Number(p['order'] ?? 0); dto.enabled = p['enabled'] !== false;
        manifest.pools.push(dto);
      }
      for (const t of (parsed['tracks'] ?? []) as Record<string, Object>[]) {
        const dto = new BgmManifestTrack();
        dto.name = String(t['name'] ?? ''); dto.entryName = String(t['entryName'] ?? '');
        dto.durationMs = Number(t['durationMs'] ?? 0); dto.sizeBytes = Number(t['sizeBytes'] ?? 0);
        dto.volume = Number(t['volume'] ?? 1); dto.enabled = t['enabled'] !== false;
        dto.order = Number(t['order'] ?? 0);
        dto.pools = Array.isArray(t['pools']) ? (t['pools'] as string[]).map((x) => String(x)) : [];
        manifest.tracks.push(dto);
      }
    } catch (error) {
      throw new Error('bad package: ' + failureMessage(error as Error));
    }
    // 分组树
    const groupResult = await this.importGroups(manifest.groups);
    const groupIdMap = groupResult[0];
    summary.groups = groupResult[1];
    // 池：同名复用；新建走 createPool（不另写建表 DAO 调用）
    const poolIdByName = new Map<string, string>();
    for (const pool of await this.bgmPoolStore.listPools()) { poolIdByName.set(pool.name, pool.id); }
    for (const pool of manifest.pools) {
      const name = sanitizePoolName(pool.name);
      if (name === '' || poolIdByName.has(name)) continue;
      await this.bgmPoolStore.createPool(name, groupIdMap.get(pool.groupId) ?? '');
      // createPool 只回布尔：重名时库里就是那一条，按名字回捞并入
      const landed = (await this.bgmPoolStore.listPools()).find((row) => row.name === name);
      if (landed !== undefined && !poolIdByName.has(name)) {
        poolIdByName.set(name, landed.id);
        summary.pools += 1;
      }
    }
    // 曲目：本机已有同名复用；新行复制音频进 externalFiles/bgm；归属增量插行
    const dir = this.externalDir();
    for (const track of manifest.tracks) {
      const name = track.name.trim();
      if (name === '') continue;
      const source = resolveAudioEntry(extractedRoot, track.entryName, this.fs);
      if (source === null) {
        summary.skippedMissing += 1;
        continue;
      }
      const existing = await this.bgmPoolDao.getByName(name);
      let trackId: string;
      if (existing !== null) {
        trackId = existing.id;
      } else {
        const target = collisionFreeName(dir, safeFilePart(name), extensionOf(source), this.fs);
        const copied = this.fs.copy(source, target) && this.fs.sizeOf(target) > 0;
        if (!copied) {
          this.fs.remove(target);
          summary.skippedMissing += 1;
          continue;
        }
        const id = util.generateRandomUUID(true);
        const row = new BgmTrackEntity();
        row.id = id;
        row.name = name;
        row.path = target;
        // 时长沿用包里那份：同一串字节的时长不会变；sizeBytes 用本机副本真实大小
        row.durationMs = track.durationMs;
        row.sizeBytes = this.fs.sizeOf(target);
        const count = await this.bgmPoolDao.count();
        row.order = (count + 1) * 10;
        row.enabled = track.enabled;
        row.volume = Math.min(Math.max(track.volume, 0), 1);
        await this.bgmPoolDao.insert(row);
        summary.tracks += 1;
        trackId = id;
      }
      // 归属：增量插行（insertMembers ON CONFLICT IGNORE），绝不顶掉用户已有成员
      const poolIds: BgmPoolMember[] = [];
      for (const poolName of track.pools) {
        const poolId = poolIdByName.get(poolName);
        if (poolId !== undefined) {
          const member = new BgmPoolMember();
          member.poolId = poolId;
          member.trackId = trackId;
          member.enabled = true;
          poolIds.push(member);
        }
      }
      if (poolIds.length > 0) { await this.bgmPoolDao.insertMembers(poolIds); }
    }
    return summary;
  }

  /**
   * 上游 importGroups(groups)（private）：建分组树，返回 [包内 id → 本机 id 映射, 新增数]。
   * 同父同名复用本机节点；父级排在后面反复扫到一轮加不进任何行为止；
   * 名字过 createGroup 校验（先净化再建）。
   */
  private async importGroups(groups: BgmManifestGroup[]): Promise<[Map<string, string>, number]> {
    const idMap = new Map<string, string>();
    let added = 0;
    const byParentName = new Map<string, string>();
    for (const g of await this.bgmPoolStore.listGroups()) {
      byParentName.set(g.parentId + '|' + g.name, g.id);
    }
    let pending: BgmManifestGroup[] = groups.filter((g) => g.id !== '');
    let progressed = true;
    while (pending.length > 0 && progressed) {
      progressed = false;
      const next: BgmManifestGroup[] = [];
      for (const group of pending) {
        const key = group.id;
        const name = sanitizeGroupName(group.name);
        if (name === '') continue;
        let parent = '';
        if (group.parentId !== '') {
          const mapped = idMap.get(group.parentId);
          if (mapped === undefined) { next.push(group); continue; }
          parent = mapped;
        }
        const existing = byParentName.get(parent + '|' + name);
        if (existing !== undefined) {
          idMap.set(key, existing);
          progressed = true;
          continue;
        }
        if (!await this.bgmPoolStore.createGroup(name, parent)) continue;
        const landed = (await this.bgmPoolStore.listGroups()).find(
          (row) => row.parentId === parent && row.name === name);
        if (landed === undefined) continue;
        byParentName.set(parent + '|' + name, landed.id);
        idMap.set(key, landed.id);
        added += 1;
        progressed = true;
      }
      pending = next;
    }
    return [idMap, added];
  }

  /** 外部文件目录（importZip 落盘音频用；externalFiles/bgm，与 BgmPoolStore.import 同根）。 */
  private externalDir(): string {
    return this.externalFilesDir + '/bgm';
  }
}

/** 上游 failureReason 同款（局部）：异常 → 一句话原因。 */
function failureMessage(error: Error): string {
  const message = error.message;
  return message !== undefined && message !== '' ? message : (error.name || 'Error');
}
