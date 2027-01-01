import { BgmSceneMark } from '../../../data/entities/BgmSceneMark';
import { Book } from '../../../data/entities/Book';
import { BgmSceneDao } from '../../../data/dao/BgmSceneDao';
import { BookChapterDao } from '../../../data/dao/BookChapterDao';
import { BgmPoolStore, BgmFsPort } from './BgmPoolStore';
import { ReaderChapterSourceParser } from '../../../feature/reader/core/source/ReaderChapterSource';
import { ChapterContentPort } from '../cast/CastAssignmentStore';

/**
 * BgmSceneStore —— 上游 help/readaloud/cast/BgmSceneStore.kt（243 行，object）逐项复刻。
 * 正文背景音乐场景标记的读写出口（界面/朗读服务都只经这里，不直连 DAO）。
 *
 * 除 CRUD 外还负责「这段该放哪首」：指定了单首就用它，否则在池内启用的配乐里随机取
 * 一首（副本文件已被删的跳过）。
 *
 * 批 3 遗留归位：AiSceneAssignUseCase 的段落序号此前走 ChapterContentPort 数组下标
 * （偏差登记），本卡 BgmSceneStore 真身落地后 paragraphTexts 走 ReaderChapterSourceParser。
 *
 * 形态差异：Kotlin object + appDb -> 构造注入 BgmSceneDao + BookChapterDao + BgmPoolStore；
 * BookHelp.getContent/ContentProcessor 深链 -> ChapterContentPort 平台替身（批 4 定义复用，
 * 只影响 overview 的 preview 列；场景分派决策不经过它）；kotlin.random.Random -> Math.random
 * （resolve 的随机取曲；golden 用单元素池规避非确定性）；@Volatile version -> 普通字段。
 */

/** 总览行里的正文提示长度：够认出一段，又不会把卡片撑满。 */
const PREVIEW_CHARS: number = 48;

export class BgmSceneStore {
  private readonly bgmSceneDao: BgmSceneDao;
  private readonly bookChapterDao: BookChapterDao;
  private readonly bgmPoolStore: BgmPoolStore;
  private readonly contentPort: ChapterContentPort;

  /** 上游 @Volatile version：每次写入自增。朗读中的配乐轨靠它发现「用户刚改过这一段」。 */
  version: number = 0;

  private readonly fs: BgmFsPort;

  constructor(bgmSceneDao: BgmSceneDao, bookChapterDao: BookChapterDao,
    bgmPoolStore: BgmPoolStore, contentPort: ChapterContentPort, fs: BgmFsPort) {
    this.bgmSceneDao = bgmSceneDao;
    this.bookChapterDao = bookChapterDao;
    this.bgmPoolStore = bgmPoolStore;
    this.contentPort = contentPort;
    this.fs = fs;
  }

  /**
   * 上游 paragraphTexts(paragraphs, adaptSpecialStyle)（internal）：
   * One row per input paragraph; visual HTML lines never create new stored ordinals.
   * 真身：ReaderChapterSourceParser.parse + AndroidReaderHtmlSemanticTextResolver
   * （批 3 的 Port 数组下标偏差随本真身归位）。
   */
  paragraphTexts(paragraphs: string[], adaptSpecialStyle: boolean): Map<number, string> {
    // 上游传 AndroidReaderHtmlSemanticTextResolver（android.text.Spanned 依赖，未移植）；
    // null 时显式 HTML 段落会 requireNotNull 抛错——纯文本段落不受影响（登记 known-deviations）。
    const source = ReaderChapterSourceParser.parse(0, '', paragraphs, false, adaptSpecialStyle, null);
    const out = new Map<number, string>();
    for (const paragraph of source.paragraphs) {
      out.set(paragraph.ordinal, source.semanticContent.substring(paragraph.start, paragraph.endExclusive).replace(/[\n\u0000-\u001F]+$/, ''));
    }
    return out;
  }

  /** 上游 positionsToOrdinals(source)：HTML line breaks never renumber saved marks。 */
  positionsToOrdinals(source: import('../../../feature/reader/core/source/ReaderChapterSource').ReaderChapterSource): Array<[number, number]> {
    const out: Array<[number, number]> = [];
    for (const paragraph of source.paragraphs) {
      if (paragraph.endExclusive > paragraph.start) { out.push([paragraph.start, paragraph.ordinal]); }
    }
    return out;
  }

  /** 上游 marks(bookUrl, chapterIndex)：本章全部标记（按段落序号升序）。 */
  async marks(bookUrl: string, chapterIndex: number): Promise<BgmSceneMark[]> {
    return this.bgmSceneDao.getChapter(bookUrl, chapterIndex);
  }

  /**
   * 上游 labelsForChapter(bookUrl, chapterIndex)：渲染侧整章读取（段落序号 → (池名, 曲目)）。
   * 池名为空的行不产出胶囊。
   */
  async labelsForChapter(bookUrl: string, chapterIndex: number): Promise<Map<number, [string, string]>> {
    const rows = await this.marks(bookUrl, chapterIndex);
    const out = new Map<number, [string, string]>();
    for (const mark of rows) {
      if (mark.enabled && mark.poolName !== '') { out.set(mark.paragraphOrdinal, [mark.poolName, mark.trackName]); }
    }
    return out;
  }

  /** 上游 markAt(bookUrl, chapterIndex, ordinal)：段前胶囊当前值（没有标记 null）。 */
  async markAt(bookUrl: string, chapterIndex: number, ordinal: number): Promise<BgmSceneMark | null> {
    const rows = await this.bgmSceneDao.getChapter(bookUrl, chapterIndex);
    for (const mark of rows) {
      if (mark.paragraphOrdinal === ordinal) return mark;
    }
    return null;
  }

  /**
   * 上游 overview(book, chapterIndex)：本章配乐总览（一行 = 一个配乐区间）。
   * 正文只用来认段落（preview）；章节内容读不到时 preview 为空，池/曲目/音量照样能看能改。
   */
  async overview(book: Book, chapterIndex: number): Promise<BgmOverviewRow[]> {
    const marked = (await this.marks(book.bookUrl, chapterIndex))
      .filter((m) => m.enabled && (m.poolName !== '' || m.trackName !== ''));
    if (marked.length === 0) return [];
    const previews = await this.paragraphPreviews(book.bookUrl, chapterIndex);
    // 区间终点：下一条标记的起点；最后一条铺到本章段尾（正文读不到就至少铺一段）
    let maxOrdinal = marked[marked.length - 1].paragraphOrdinal;
    for (const key of previews.keys()) { maxOrdinal = Math.max(maxOrdinal, key); }
    const chapterTail = maxOrdinal + 1;
    const out: BgmOverviewRow[] = [];
    for (let index = 0; index < marked.length; index++) {
      const mark = marked[index];
      const next = index + 1 < marked.length ? marked[index + 1].paragraphOrdinal : chapterTail;
      const row = new BgmOverviewRow();
      row.ordinal = mark.paragraphOrdinal;
      row.endOrdinal = Math.max(mark.paragraphOrdinal + 1, next);
      row.poolName = mark.poolName;
      row.trackName = mark.trackName;
      row.volume = Math.min(Math.max(mark.volume, 0), 1);
      row.preview = (previews.get(mark.paragraphOrdinal) ?? '').trim().substring(0, PREVIEW_CHARS);
      out.push(row);
    }
    return out;
  }

  /** 上游 paragraphPreviews(book, chapterIndex)（private）：段落序号 → 正文。 */
  private async paragraphPreviews(bookUrl: string, chapterIndex: number): Promise<Map<number, string>> {
    const paragraphs = this.contentPort.anchorParagraphs(bookUrl, chapterIndex);
    if (paragraphs === null) return new Map<number, string>();
    // adaptSpecialStyle 由 Port 侧约定（上游取 ContentProcessor.captureSettings）；
    // 本端 Port 返回的就是处理后的段落，直接映射。
    return this.paragraphTexts(paragraphs, false);
  }

  /**
   * 上游 put(bookUrl, chapterIndex, ordinal, poolName, trackName, volume)：
   * 保存/更新一段的分配；volume null = 保留原有音量（AI 重分配不抹用户手调音量）。
   */
  async put(bookUrl: string, chapterIndex: number, ordinal: number,
    poolName: string, trackName: string, volume: number | null = null): Promise<void> {
    const existing = await this.markAt(bookUrl, chapterIndex, ordinal);
    const mark = new BgmSceneMark();
    mark.bookUrl = bookUrl;
    mark.chapterIndex = chapterIndex;
    mark.paragraphOrdinal = ordinal;
    mark.poolName = poolName.trim();
    mark.trackName = trackName.trim();
    mark.volume = Math.min(Math.max(volume !== null ? volume : (existing !== null ? existing.volume : 1), 0), 1);
    await this.bgmSceneDao.put(mark);
    this.version += 1;
  }

  /** 上游 clear(bookUrl, chapterIndex, ordinal)。 */
  async clear(bookUrl: string, chapterIndex: number, ordinal: number): Promise<void> {
    await this.bgmSceneDao.delete(bookUrl, chapterIndex, ordinal);
    this.version += 1;
  }

  /**
   * 上游 clearChapter(bookUrl, chapterIndex)：清空整章标记。
   * 必须走这里而不是直接 dao.deleteChapter：version 不变会让朗读轨看起来「删除没作用」。
   */
  async clearChapter(bookUrl: string, chapterIndex: number): Promise<void> {
    await this.bgmSceneDao.deleteChapter(bookUrl, chapterIndex);
    this.version += 1;
  }

  /** 上游 sheetData(bookUrl, chapterIndex, ordinal)：悬浮窗一次性读取。 */
  async sheetData(bookUrl: string, chapterIndex: number, ordinal: number): Promise<BgmSheetData> {
    const mark = await this.markAt(bookUrl, chapterIndex, ordinal);
    const pools = await this.bgmPoolStore.enabledPoolNames();
    const pool = mark !== null ? mark.poolName : '';
    const pinned = mark !== null ? mark.trackName : '';
    const playable = await this.bgmPoolStore.playableTracksOfPool(pool);
    let tracks = playable.map((t) => t.name);
    if (pinned !== '' && !tracks.includes(pinned)) { tracks.push(pinned); }
    const distinct: string[] = [];
    for (const t of tracks) { if (!distinct.includes(t)) distinct.push(t); }
    const data = new BgmSheetData();
    data.pools = pools;
    data.tracks = distinct;
    data.pool = pool;
    data.track = pinned;
    data.volume = mark !== null ? mark.volume : 1;
    data.assigned = mark !== null;
    return data;
  }

  /** 上游 deleteForBook(bookUrl)。 */
  async deleteForBook(bookUrl: string): Promise<void> {
    await this.bgmSceneDao.deleteForBook(bookUrl);
  }

  /** 上游 countForBook(bookUrl)。 */
  async countForBook(bookUrl: string): Promise<number> {
    return this.bgmSceneDao.countForBook(bookUrl);
  }

  /** 上游 pickerData()：悬浮窗两个候选列表（池名 + 配乐库曲名）。 */
  async pickerData(): Promise<[string[], string[]]> {
    const pools = await this.bgmPoolStore.enabledPoolNames();
    const trackNames: string[] = [];
    for (const track of await this.bgmPoolStore.list()) { trackNames.push(track.name); }
    return [pools, trackNames];
  }

  /**
   * 上游 resolve(mark)：这段实际要播的文件与曲目自身音量。
   * 顺序：指定单首 → 池内随机（副本文件还在才可播）；随机每次问都重掷。
   * 只给曲目那一半音量，段内音量由调用方再乘一次。
   */
  async resolve(mark: BgmSceneMark): Promise<BgmResolved | null> {
    if (!mark.enabled) return null;
    if (mark.trackName.trim() !== '') {
      const name = mark.trackName.trim();
      for (const track of await this.bgmPoolStore.list()) {
        if (track.name === name && track.enabled && this.fs.exists(track.path)) {
          const resolved = new BgmResolved();
          resolved.path = track.path;
          resolved.trackVolume = Math.min(Math.max(track.volume, 0), 1);
          return resolved;
        }
      }
    }
    if (mark.poolName.trim() !== '') {
      const playable = await this.bgmPoolStore.playableTracksOfPool(mark.poolName.trim());
      if (playable.length > 0) {
        const track = playable[Math.floor(Math.random() * playable.length)];
        const resolved = new BgmResolved();
        resolved.path = track.path;
        resolved.trackVolume = Math.min(Math.max(track.volume, 0), 1);
        return resolved;
      }
    }
    return null;
  }

  /** 上游 activeMark(bookUrl, chapterIndex, ordinal)：最近一个不晚于它的标记。 */
  async activeMark(bookUrl: string, chapterIndex: number, ordinal: number): Promise<BgmSceneMark | null> {
    const rows = await this.marks(bookUrl, chapterIndex);
    let chosen: BgmSceneMark | null = null;
    for (const mark of rows) {
      if (mark.paragraphOrdinal <= ordinal) chosen = mark;
    }
    return chosen;
  }

  /** 上游 resolve(bookUrl, chapterIndex, ordinal, poolName, trackName, volume)：试听（不落库）。 */
  async resolvePreview(bookUrl: string, chapterIndex: number, ordinal: number,
    poolName: string, trackName: string, volume: number = 1): Promise<BgmResolved | null> {
    const mark = new BgmSceneMark();
    mark.bookUrl = bookUrl;
    mark.chapterIndex = chapterIndex;
    mark.paragraphOrdinal = ordinal;
    mark.poolName = poolName;
    mark.trackName = trackName;
    mark.volume = volume;
    return this.resolve(mark);
  }

}

/** 上游 OverviewRow：总览的一行。 */
export class BgmOverviewRow {
  ordinal: number = 0;
  /** 本区间结束于哪一段（不含），即下一条标记的起点。 */
  endOrdinal: number = 0;
  poolName: string = '';
  trackName: string = '';
  volume: number = 1;
  /** 起点段落正文前几十字，用来认这是哪一段。 */
  preview: string = '';
  /** 列表右侧显示：指定了单首就报曲名，留空报池。 */
  get musicLabel(): string { return this.trackName !== '' ? this.trackName : this.poolName; }
}

/** 上游 SheetData：弹层初始值。 */
export class BgmSheetData {
  pools: string[] = [];
  tracks: string[] = [];
  pool: string = '';
  track: string = '';
  /** 本段音量（0–1），没有标记时 1。 */
  volume: number = 1;
  assigned: boolean = false;
}

/** 上游 Resolved：播哪个文件 + 这条配乐自己的音量（实际播放音量 = 它 × 本段音量）。 */
export class BgmResolved {
  path: string = '';
  trackVolume: number = 1;
}