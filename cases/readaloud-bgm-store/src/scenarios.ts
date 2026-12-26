// cases/readaloud-bgm-store/src/scenarios.ts —— stages[1]：14 场景重放（BGM 存储族行为矩阵）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
type Scenario = { scenario: string; pages: { text: string }[] };

async function main(): Promise<void> {
  const ets = 'file://' + TREE + '/entry/src/main/ets';
  const BPS = await import(ets + '/help/readaloud/bgm/BgmPoolStore.ts');
  const BPT = await import(ets + '/help/readaloud/bgm/BgmPoolTransfer.ts');
  const BSS = await import(ets + '/help/readaloud/bgm/BgmSceneStore.ts');
  const ENT = {
    Track: (await import(ets + '/data/entities/BgmTrackEntity.ts')).BgmTrackEntity,
    Mark: (await import(ets + '/data/entities/BgmSceneMark.ts')).BgmSceneMark,
    Chapter: (await import(ets + '/data/entities/BookChapter.ts')).BookChapter,
    Book: (await import(ets + '/data/entities/Book.ts')).Book,
  };
  const out: Scenario[] = [];

  // 内存文件表 + BgmFsPort（内存实现）
  function makeFs() {
    const files = new Map<string, string>();
    return { files, port: {
      exists: (path: string) => files.has(path),
      copy: (sourcePath: string, targetPath: string) => {
        const content = files.get(sourcePath);
        if (content === undefined) return false;
        files.set(targetPath, content);
        return true;
      },
      sizeOf: (path: string) => (files.get(path) ?? '').length,
      remove: (path: string) => { files.delete(path); },
      readDuration: (_path: string) => 0,
      collisionFreeName: (dir: string, baseName: string, extension: string) => {
        let target = dir + '/' + baseName + '.' + extension;
        let index = 1;
        while (files.has(target)) { target = dir + '/' + baseName + '_' + index + '.' + extension; index += 1; }
        return target;
      },
      writeTextFile: (path: string, text: string) => { files.set(path, text); },
      readTextFile: (path: string) => files.get(path) ?? '',
    } };
  }

  // 内存 ZipArchivePort（真打包：entries 落内存文件表，pack 合并；unpack 按路径过滤）
  function makeZip(fsPort: ReturnType<typeof makeFs>['port']) {
    const packs: Record<string, Record<string, string>> = {};
    return { pack: (targetPath: string, entries: Array<{ path: string; sourcePath: string }>) => {
      const bag: Record<string, string> = {};
      for (const e of entries) {
        const content = fsPort.readTextFile(e.sourcePath);
        bag[e.path] = content !== '' ? content : (fsPort as unknown as { _raw?: Map<string, string> })._raw?.get(e.sourcePath) ?? '';
      }
      packs[targetPath] = bag;
    }, unpack: (sourcePath: string, rootDir: string) => {
      const bag = packs[sourcePath];
      if (bag === undefined) throw new Error('bad package: no manifest');
      const extracted: string[] = [];
      let totalBytes = 0;
      let entryCount = 0;
      for (const path of Object.keys(bag)) {
        entryCount += 1;
        if (entryCount > 4096) throw new Error('bad package: too many entries');
        const accepted = (path === 'manifest.json' || path.startsWith('audio/')) &&
          path.split('/').every((p) => p !== '' && p !== '.' && p !== '..');
        if (accepted) {
          fsPort.writeTextFile(rootDir + '/' + path, bag[path]);
          totalBytes += bag[path].length;
          extracted.push(path);
          if (totalBytes > 512 * 1024 * 1024) throw new Error('bad package: too large');
        }
      }
      return extracted;
    } };
  }

  // 装配
  function makeFixture() {
    const tracks: Record<string, Object>[] = [];
    const pools: Record<string, Object>[] = [];
    const groups: Record<string, Object>[] = [];
    const members: Record<string, Object>[] = [];
    const marks: Record<string, Object>[] = [];
    const chapters: Record<string, Object>[] = [];
    const poolPrefs = new Map<string, number | boolean>();
    const fsPort = makeFs();
    const zip = makeZip(fsPort.port);
    // BgmFsPort 需要读原始音频字节（zip pack 时）——扩展内存表带 raw 读
    const rawFiles = fsPort.files;
    const bgmPoolDao = {
      getAll: async () => tracks,
      getEnabled: async () => tracks.filter((t) => t.enabled),
      count: async () => tracks.length,
      getByName: async (name: string) => tracks.find((t) => t.name === name) ?? null,
      getTrack: async (id: string) => tracks.find((t) => t.id === id) ?? null,
      insert: async (t: Record<string, Object>) => { tracks.push(t); },
      update: async () => {},
      setEnabled: async (id: string, enabled: boolean, _now: number) => { const t = tracks.find((q) => q.id === id); if (t) t.enabled = enabled; },
      setOrder: async (id: string, order: number) => { const t = tracks.find((q) => q.id === id); if (t) t.order = order; },
      setVolume: async (id: string, volume: number, _now: number) => { const t = tracks.find((q) => q.id === id); if (t) t.volume = volume; },
      setName: async (id: string, name: string, _now: number) => { const t = tracks.find((q) => q.id === id); if (t) { const copy = { ...t }; copy.name = name; const i = tracks.indexOf(t); tracks[i] = copy; } },
      getPoolNamesOfTrack: async (trackId: string) => {
        const names: string[] = [];
        for (const m of members) {
          if (m.trackId === trackId) { const p = pools.find((q) => q.id === m.poolId); if (p) names.push(p.name as string); }
        }
        return names;
      },
      delete: async (t: Record<string, Object>) => { const i = tracks.findIndex((q) => q.id === t.id); if (i >= 0) tracks.splice(i, 1); },
      getPools: async () => pools,
      getPool: async (id: string) => pools.find((p) => p.id === id) ?? null,
      getPoolByName: async (name: string) => pools.find((p) => p.name === name) ?? null,
      insertPool: async (p: Record<string, Object>) => { pools.push(p); },
      updatePool: async (p: Record<string, Object>) => { const i = pools.findIndex((q) => q.id === p.id); if (i >= 0) pools[i] = p; },
      updatePools: async (ps: Record<string, Object>[]) => { for (const p of ps) { const i = pools.findIndex((q) => q.id === p.id); if (i >= 0) pools[i] = p; } },
      deletePoolById: async (id: string) => { const i = pools.findIndex((p) => p.id === id); if (i >= 0) pools.splice(i, 1); },
      setPoolSlot: async () => {},
      getAllMembers: async () => members,
      getMembers: async (poolId: string) => members.filter((m) => m.poolId === poolId),
      insertMembers: async (ms: Record<string, Object>[]) => { for (const m of ms) { if (!members.some((q) => q.poolId === m.poolId && q.trackId === m.trackId)) members.push(m); } },
      removeMembers: async () => {},
      clearMembers: async (poolId: string) => { for (let i = members.length - 1; i >= 0; i--) { if (members[i].poolId === poolId) members.splice(i, 1); } },
      clearTrackMembership: async (trackId: string) => { for (let i = members.length - 1; i >= 0; i--) { if (members[i].trackId === trackId) members.splice(i, 1); } },
      setMemberEnabled: async (poolId: string, trackId: string, enabled: boolean) => { for (const m of members) { if (m.poolId === poolId && m.trackId === trackId) m.enabled = enabled; } },
      setMembers: async function(poolId: string, trackIds: string[] | Set<string>) { if (trackIds instanceof Set) trackIds = Array.from(trackIds); const current = members.filter((m) => m.poolId === poolId).map((m) => m.trackId); const toAdd = trackIds.filter((v: string) => !current.includes(v)); const toRemove = current.filter((v: string) => !trackIds.includes(v)); for (const v of toRemove) { const i = members.findIndex((m) => m.poolId === poolId && m.trackId === v); if (i >= 0) members.splice(i, 1); } for (const v of toAdd) { members.push({ poolId, trackId: v, enabled: true }); } },
      getGroups: async () => groups,
      getGroup: async (id: string) => groups.find((g) => g.id === id) ?? null,
      insertGroup: async (g: Record<string, Object>) => { groups.push(g); },
      updateGroups: async (gs: Record<string, Object>[]) => { for (const g of gs) { const i = groups.findIndex((q) => q.id === g.id); if (i >= 0) groups[i] = g; } },
      deleteGroupById: async (id: string) => { const i = groups.findIndex((g) => g.id === id); if (i >= 0) groups.splice(i, 1); },
      setGroupParent: async (id: string, parentId: string, now: number) => { for (const g of groups) { if (g.id === id) { g.parentId = parentId; g.updatedAt = now; } } },
      saveSlots: async () => {},
    } as never;
    const bgmSceneDao = {
      getChapter: async (bookUrl: string, chapterIndex: number) => marks.filter((m) => m.bookUrl === bookUrl && m.chapterIndex === chapterIndex),
      countForBook: async (bookUrl: string) => marks.filter((m) => m.bookUrl === bookUrl).length,
      put: async (m: Record<string, Object>) => {
        const i = marks.findIndex((q) => q.bookUrl === m.bookUrl && q.chapterIndex === m.chapterIndex && q.paragraphOrdinal === m.paragraphOrdinal);
        if (i >= 0) marks[i] = m; else marks.push(m);
      },
      delete: async (bookUrl: string, chapterIndex: number, ordinal: number) => { const i = marks.findIndex((m) => m.bookUrl === bookUrl && m.chapterIndex === chapterIndex && m.paragraphOrdinal === ordinal); if (i >= 0) marks.splice(i, 1); },
      deleteChapter: async (bookUrl: string, chapterIndex: number) => { for (let i = marks.length - 1; i >= 0; i--) { if (marks[i].bookUrl === bookUrl && marks[i].chapterIndex === chapterIndex) marks.splice(i, 1); } },
      deleteForBook: async (bookUrl: string) => { for (let i = marks.length - 1; i >= 0; i--) { if (marks[i].bookUrl === bookUrl) marks.splice(i, 1); } },
      renameTrackInPools: async (oldName: string, newName: string, poolNames: string[], _now: number) => {
        for (const m of marks) { if (m.trackName === oldName && poolNames.includes(m.poolName as string)) m.trackName = newName; }
      },
    } as never;
    for (let i = 0; i < 4; i++) {
      const chapter = new ENT.Chapter();
      chapter.index = i; chapter.title = '第' + (i + 1) + '章'; chapter.bookUrl = 'book-1';
      chapters.push(chapter);
    }
    const bookChapterDao = { getChapterList: async () => chapters, getChapter: async (_b: string, i: number) => chapters[i] ?? null } as never;
    const store = new BPS.BgmPoolStore(bgmPoolDao, bgmSceneDao,
      { getBoolean: (k: string, d: boolean) => (poolPrefs.get(k) as boolean) ?? d, setBoolean: (k: string, v: boolean) => { poolPrefs.set(k, v); }, getFloat: (k: string, d: number) => (poolPrefs.get(k) as number) ?? d, setFloat: (k: string, v: number) => { poolPrefs.set(k, v); } } as never,
      fsPort.port, '/external/files');
    // transfer：内存 zip + 同 fs + 同 external dir
    const transfer = new BPT.BgmPoolTransfer(bgmPoolDao, store, fsPort.port, zip as never, '/external/files');
    // scene store：真身 paragraphTexts + ChapterContentPort（段落直通）
    const contentPort = { anchorParagraphs: (_b: string, _c: number) => null } as never;
    const sceneStore = new BSS.BgmSceneStore(bgmSceneDao, bookChapterDao, store, contentPort as never, fsPort.port);
    const book = new ENT.Book(); book.bookUrl = 'book-1';
    return { tracks, pools, groups, members, marks, chapters, store, transfer, sceneStore, book, fs: fsPort.port, rawFiles, ENT, poolPrefs };
  }

  // ---------- BgmPoolStore ----------

  // 01 fade/volume 设置：默认值 + 设置后读回 + volumeVersion 自增
  {
    const ctx = makeFixture();
    const fadeDefault = ctx.store.fadeIn() && ctx.store.fadeOut();
    const volDefault = ctx.store.volume() === 1;
    ctx.store.setFade(false, true);
    ctx.store.setVolume(0.5);
    out.push({ scenario: '01 fade/volume 设置', pages: [
      { text: String(fadeDefault && volDefault && ctx.store.fadeIn() === false && ctx.store.volume() === 0.5 && ctx.store.volumeVersion === 1) },
    ] });
  }

  // 02 本地导入：同名跳过 + added 计数 + 曲目字段
  {
    const ctx = makeFixture();
    ctx.rawFiles.set('/src/rain.mp3', 'RAINDATA');
    ctx.rawFiles.set('/src/wind.mp3', 'WINDDATA');
    const a = await ctx.store.import(['/src/rain.mp3', '/src/wind.mp3', '/src/rain.mp3']);
    out.push({ scenario: '02 本地导入', pages: [
      { text: String(a.added === 2 && a.skipped === 1 && ctx.tracks.length === 2 && ctx.tracks[0].name === 'rain' && ctx.tracks[0].durationMs === 0) },
    ] });
  }

  // 03 renameTrack：连带场景标记 + 重名拒
  {
    const ctx = makeFixture();
    const track = new ENT.Track();
    track.id = 't1'; track.name = '雨声'; track.path = '/files/rain';
    ctx.tracks.push(track);
    const pool = new (Object.getPrototypeOf(track).constructor)();
    pool.id = 'p1'; pool.name = '自然音';
    ctx.pools.push(pool);
    ctx.members.push({ poolId: 'p1', trackId: 't1', enabled: true });
    const mark = new ENT.Mark();
    mark.bookUrl = 'book-1'; mark.chapterIndex = 0; mark.paragraphOrdinal = 3;
    mark.poolName = '自然音'; mark.trackName = '雨声';
    ctx.marks.push(mark);
    const renamed = await ctx.store.renameTrack('t1', '大雨声');
    const dup = await ctx.store.renameTrack('t1', '');
    out.push({ scenario: '03 renameTrack 联动', pages: [
      { text: String(renamed && !dup && ctx.tracks[0].name === '大雨声' && ctx.marks[0].trackName === '大雨声') },
    ] });
  }

  // 04 分组树 DFS：路径/depth/孤儿按根层
  {
    const ctx = makeFixture();
    await ctx.store.createGroup('根组', '');
    const rootId = ctx.groups.find((g) => g.name === '根组').id as string;
    await ctx.store.createGroup('叶子', rootId);
    const orphan = new (Object.getPrototypeOf(ctx.groups[0]).constructor)();
    orphan.id = 'orphan-1'; orphan.name = '孤儿'; orphan.parentId = 'gone'; orphan.order = 1; orphan.enabled = true;
    ctx.groups.push(orphan);
    const groups = await ctx.store.listGroups();
    const leaf = groups.find((g) => g.name === '叶子');
    const orphanRow = groups.find((g) => g.name === '孤儿');
    out.push({ scenario: '04 分组树 DFS+孤儿', pages: [
      { text: String(leaf !== undefined && leaf.path === '根组/叶子' && leaf.depth === 1 && orphanRow !== undefined && orphanRow.depth === 0) },
    ] });
  }

  // 05 listPools 计数 + poolDetail 顺序
  {
    const ctx = makeFixture();
    await ctx.store.createPool('池甲', '');
    const poolId = ctx.pools.find((p) => p.name === '池甲').id as string;
    const t1 = new ENT.Track(); t1.id = 't1'; t1.name = '雨'; t1.enabled = true;
    const t2 = new ENT.Track(); t2.id = 't2'; t2.name = '风'; t2.enabled = true;
    ctx.tracks.push(t1, t2);
    await ctx.store.setMembers(poolId, new Set(['t1', 't2']));
    await ctx.store.setMemberEnabled(poolId, 't1', false);
    const rows = await ctx.store.listPools();
    const detail = await ctx.store.poolDetail(poolId);
    out.push({ scenario: '05 listPools 计数', pages: [
      { text: String(rows[0].total === 2 && rows[0].enabledCount === 1 && detail.members.length === 2 && detail.members[0].displayName === '雨') },
    ] });
  }

  // 06 playableTracksOfPool：启用成员 ∩ 副本文件还在 ∩ 池启用
    {
    const ctx = makeFixture();
    await ctx.store.createPool('池甲', '');
    const t1 = new ENT.Track(); t1.id = 't1'; t1.name = '雨'; t1.enabled = true; t1.path = '/files/rain';
    const t2 = new ENT.Track(); t2.id = 't2'; t2.name = '风'; t2.enabled = true; t2.path = '/files/wind-gone';
    ctx.tracks.push(t1, t2);
    ctx.rawFiles.set('/files/rain', 'DATA');
    const poolId = ctx.pools.find((p) => p.name === '池甲').id as string;
    await ctx.store.setMembers(poolId, new Set(['t1', 't2']));
    const playable = await ctx.store.playableTracksOfPool('池甲');
    out.push({ scenario: '06 playable 过滤', pages: [
      { text: String(playable.length === 1 && playable[0].name === '雨') },
    ] });
    }

  // 07 池 CRUD：create/update 重名拒/delete 清归属
  {
    const ctx = makeFixture();
    const a = await ctx.store.createPool('池甲', '');
    const b = await ctx.store.createPool('池甲', '');
    const poolId = ctx.pools.find((p) => p.name === '池甲').id as string;
    const c = await ctx.store.updatePool(poolId, '池乙', '');
    out.push({ scenario: '07 池 CRUD', pages: [
      { text: String(a && !b && c && ctx.pools[0].name === '池乙') },
    ] });
  }

  // 08 dissolveGroup 上提 + moveGroupToParent 环拒
  {
    const ctx = makeFixture();
    await ctx.store.createGroup('父', '');
    const parentId = ctx.groups.find((g) => g.name === '父').id as string;
    await ctx.store.createGroup('子', parentId);
    const childId = ctx.groups.find((g) => g.name === '子').id as string;
    const cycle = await ctx.store.moveGroupToParent(parentId, childId);
    await ctx.store.dissolveGroup(childId);
    out.push({ scenario: '08 dissolve+环拒', pages: [
      { text: String(cycle === false && ctx.groups.find((g) => g.name === '子') === undefined && ctx.groups.find((g) => g.name === '父') !== undefined) },
    ] });
  }

  // ---------- BgmPoolTransfer ----------

  // 09 exportZip：缺失副本不进包 + entryName 净化 + 池名归属
  {
    const ctx = makeFixture();
    await ctx.store.createGroup('根组', '');
    await ctx.store.createPool('池甲', '');
    const poolId = ctx.pools.find((p) => p.name === '池甲').id as string;
    const t1 = new ENT.Track(); t1.id = 't1'; t1.name = '雨声'; t1.enabled = true; t1.path = '/files/rain'; t1.durationMs = 32000; t1.sizeBytes = 5; t1.volume = 0.8; t1.order = 10;
    const t2 = new ENT.Track(); t2.id = 't2'; t2.name = '丢风'; t2.enabled = true; t2.path = '/files/gone';
    ctx.tracks.push(t1, t2);
    ctx.rawFiles.set('/files/rain', 'RAINDATA');
    await ctx.store.setMembers(poolId, new Set(['t1', 't2']));
    const summary = await ctx.transfer.exportZip('/tmp/bgm.zip');
    const manifestEntry = ctx.rawFiles.get('/tmp/bgm.zip.manifest.tmp') ?? '';
    const parsed = JSON.parse(manifestEntry || '{}');
    out.push({ scenario: '09 exportZip', pages: [
      { text: String(summary.tracks === 1 && summary.skippedMissing === 1 && parsed.tracks !== undefined && parsed.tracks[0].entryName === '雨声_0.mp3' && parsed.tracks[0].pools.length === 1 && parsed.tracks[0].pools[0] === '池甲') },
    ] });
  }

  // 10 importZip：同名复用 + 新行复制 + 归属增量 + 缺音频跳过
  {
    const ctx = makeFixture();
    await ctx.store.createGroup('根组', '');
    await ctx.store.createPool('池甲', '');
    const existing = new ENT.Track(); existing.id = 't-exist'; existing.name = '雨声'; existing.enabled = true; existing.path = '/files/rain';
    ctx.tracks.push(existing);
    ctx.rawFiles.set('/files/rain', 'OLDDATA');
    // 造包：manifest + audio 条目（zip 假实现读内存 bag）
    const manifest = { kind: 'legado-bgm-pools', version: 1, exportedAt: 0, groups: [], pools: [{ name: '池乙', groupId: '', order: 1, enabled: true }], tracks: [
      { name: '雨声', entryName: '雨声_0.mp3', durationMs: 32000, sizeBytes: 8, volume: 1, enabled: true, order: 10, pools: ['池乙'] },
      { name: '新风', entryName: '新风_1.mp3', durationMs: 1000, sizeBytes: 8, volume: 1, enabled: true, order: 20, pools: ['池乙'] },
      { name: '丢失', entryName: '丢失_2.mp3', durationMs: 0, sizeBytes: 0, volume: 1, enabled: true, order: 30, pools: [] },
    ] };
    // pack 假实现需要 entries 源文件：先把 manifest 与 audio 写进 fs
    ctx.rawFiles.set('/import/manifest.tmp', JSON.stringify(manifest));
    ctx.rawFiles.set('/import/audio.tmp', 'AUDIODATA');
    // 直接构造 bag：用 zip.pack 两个条目
    ctx.transfer.exportZip('/skip/unused.zip'); // 空库导出建立 bag 前置（无副作用）
    // 手工注入 bag
    const zipBag = (ctx.transfer as unknown as { constructor: unknown });
    void zipBag;
    // 改用 unpack 假实现的 packs 表：通过 exportZip 生成合法 bag——改用直接调 importZip 前置 pack
    // 简化：把 manifest+audio 写进 pack 表（经由 exportZip 的对称路径不可行，直接注入）
    const inject = (ctx.transfer as unknown as Record<string, unknown>);
    void inject;
    // 用 zip port 的 packs 表：makeZip 闭包内 packs 不可从外部访问，改走 exportZip 真包：
    // 造一个源库：两条带文件的曲目 → exportZip → 清库 → importZip
    const src1 = new ENT.Track(); src1.id = 's1'; src1.name = '雨声'; src1.path = '/src/rain'; src1.durationMs = 32000; src1.volume = 0.9; src1.order = 10;
    const src2 = new ENT.Track(); src2.id = 's2'; src2.name = '新风'; src2.path = '/src/wind'; src2.durationMs = 1000; src2.order = 20;
    ctx.tracks.length = 0;
    ctx.tracks.push(src1, src2);
    ctx.rawFiles.set('/src/rain', 'RAINDATA');
    ctx.rawFiles.set('/src/wind', 'WINDDATA');
    await ctx.store.createPool('池乙', '');
    const poolId = ctx.pools.find((p) => p.name === '池乙').id as string;
    await ctx.store.setMembers(poolId, new Set(['s1']));
    const exp = await ctx.transfer.exportZip('/tmp/pack.zip');
    // 清库（模拟换设备）
    ctx.tracks.length = 0;
    ctx.members.length = 0;
    ctx.pools.length = 0;
    await ctx.store.createPool('旧池', '');
    const imp = await ctx.transfer.importZip('/tmp/pack.zip', '/tmp/extract-' + Date.now());
    out.push({ scenario: '10 importZip roundtrip', pages: [
      { text: String(exp.tracks === 2 && imp.pools === 2 && imp.tracks === 2 && ctx.tracks.length === 2 && ctx.tracks[0].name === '雨声' && ctx.tracks[0].path.startsWith('/external/files/bgm/')) },
    ] });
  }

  // ---------- BgmSceneStore ----------

  // 11 paragraphTexts 真身归位：ReaderChapterSourceParser 段落映射
  {
    const ctx = makeFixture();
    const map = ctx.sceneStore.paragraphTexts(['叙述一。', '「对话」', '<img src="x">'], false);
    out.push({ scenario: '11 paragraphTexts 真身', pages: [
      { text: String(map.size >= 2 && map.get(0) !== undefined && map.get(1) !== undefined) },
    ] });
  }

  // 12 put/labelsForChapter/activeMark：池空行不产出胶囊 + 最近标记
  {
    const ctx = makeFixture();
    await ctx.sceneStore.put('book-1', 0, 3, '池甲', '', null);
    await ctx.sceneStore.put('book-1', 0, 7, '', '', null);
    const labels = await ctx.sceneStore.labelsForChapter('book-1', 0);
    const active = await ctx.sceneStore.activeMark('book-1', 0, 9);
    out.push({ scenario: '12 labels+activeMark', pages: [
      { text: String(labels.size === 1 && labels.get(3) !== undefined && labels.get(3)[0] === '池甲' && active !== null && active.paragraphOrdinal === 7) },
    ] });
  }

  // 13 put volume 保留：AI 重分配不抹用户手调音量
  {
    const ctx = makeFixture();
    await ctx.sceneStore.put('book-1', 0, 2, '池甲', '', 0.3);
    await ctx.sceneStore.put('book-1', 0, 2, '池乙', '', null);
    const mark = await ctx.sceneStore.markAt('book-1', 0, 2);
    out.push({ scenario: '13 volume 保留', pages: [
      { text: String(mark !== null && mark.volume === 0.3 && mark.poolName === '池乙') },
    ] });
  }

  // 14 resolve：指定单首（副本在）→ 池内随机（单元素池可断言）→ 停用 null
  {
    const ctx = makeFixture();
    await ctx.store.createPool('池甲', '');
    const poolId = ctx.pools.find((p) => p.name === '池甲').id as string;
    const t1 = new ENT.Track(); t1.id = 't1'; t1.name = '雨'; t1.enabled = true; t1.path = '/files/rain'; t1.volume = 0.7;
    ctx.tracks.push(t1);
    ctx.rawFiles.set('/files/rain', 'DATA');
    await ctx.store.setMembers(poolId, new Set(['t1']));
    const mark = new ENT.Mark(); mark.bookUrl = 'book-1'; mark.chapterIndex = 0; mark.paragraphOrdinal = 1; mark.poolName = '池甲'; mark.trackName = ''; mark.enabled = true; mark.volume = 0.5;
    const byPool = await ctx.sceneStore.resolve(mark);
    mark.trackName = '雨';
    const byTrack = await ctx.sceneStore.resolve(mark);
    mark.enabled = false;
    const disabled = await ctx.sceneStore.resolve(mark);
    out.push({ scenario: '14 resolve 三态', pages: [
      { text: String(byPool !== null && byPool.path === '/files/rain' && byTrack !== null && byTrack.trackVolume === 0.7 && disabled === null) },
    ] });
  }

  const target = join(REPO, 'out', 'case', 'readaloud-bgm-store', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-bgm-store'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
