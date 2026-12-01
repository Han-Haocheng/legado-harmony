/**
 * 听书音频的下载区。
 *
 * 上游对照：help/readaloud/playback/ReadAloudAudioStore.kt（157 行），逐方法搬运。
 * 目录结构：`filesDir/readAloudAudio/<bookUrl 的 md5>/`，文件名沿用朗读缓存那一套
 * （源身份 + 语速 + 句子文本的哈希，`.mp3`）。名字一致的意义（上游注释照抄）：朗读侧只要
 * 在这两个目录里找到同名文件就直接播，不用再联网——「下载过的章节点朗读就是播下载好的」。
 *
 * 为什么不共用缓存目录：缓存会按设置清、系统存储紧张也会回收；下载的东西不能被清掉。
 * 删除要能精确到章，所以文件名清单记在 read_aloud_audio_downloads 表里（文件名是内容哈希，
 * 反推不出属于哪一章）。
 *
 * 与上游的差异：
 *  1. 上游 object + appDb 直连；这里注入 `ReadAloudAudioDownloadStore` 端口 + filesDir，
 *     不越界建 DAO（数据层已有 ReadAloudAudioDownloadDao，但见下）。
 *  2. 数据层 dao 接口当前缺 `upsert`（上游有 @Insert(onConflict = REPLACE)），本文件用
 *     扩展接口声明所需方法，实现由数据层补——已在 INVENTORY §9 记为跨域缺口。
 *  3. 无声占位（上游 2160 字节的 R.raw.silent_sound）本端不产生，检测逻辑保留只为与
 *     上游同名文件语义一致（例如从 Android 备份恢复过来的文件）。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { ReadAloudAudioDownload } from '../../../../data/entities/ReadAloudAudioDownload';
import { ReadAloudAudioDownloadDao } from '../../../../data/dao/ReadAloudAudioDownloadDao';
import { md5Encode16 } from '../../../../utils/MD5Utils';
import { Logger } from '../../../../utils/AppLog';

/** 数据层目前的 dao 接口缺 upsert（上游有），这里显式声明本模块需要的完整端口。 */
export interface ReadAloudAudioDownloadStore extends ReadAloudAudioDownloadDao {
  upsert(row: ReadAloudAudioDownload): Promise<void>;
}

/** 下载进度（章节 + 句子两条，界面要同时显示）。 */
export class ReadAloudAudioProgress {
  running: boolean = false;
  bookUrl: string = '';
  chapterTotal: number = 0;
  chapterDone: number = 0;
  currentChapter: string = '';
  sentenceTotal: number = 0;
  sentenceDone: number = 0;
  failed: number = 0;

  get chapterFraction(): number {
    return this.chapterTotal <= 0 ? 0 : this.chapterDone / this.chapterTotal;
  }

  get sentenceFraction(): number {
    return this.sentenceTotal <= 0 ? 0 : this.sentenceDone / this.sentenceTotal;
  }
}

export type ReadAloudAudioProgressListener = (progress: ReadAloudAudioProgress) => void;

export class ReadAloudAudioStore {
  /**
   * 无声占位音频的大小（上游 R.raw.silent_sound 的字节数）。
   *
   * 认不出它就会被它骗：一句合成失败留下空壳，之后朗读认到同名文件，当成「已经有音频了」
   * 不再重新合成，这一句永远只有 0.1 秒空白。
   */
  static readonly SILENT_SOUND_BYTES: number = 2160;

  private static instance: ReadAloudAudioStore | null = null;

  private store: ReadAloudAudioDownloadStore | null = null;
  private filesDir: string = '';
  private progressValue: ReadAloudAudioProgress = new ReadAloudAudioProgress();
  private listeners: ReadAloudAudioProgressListener[] = [];

  static shared(): ReadAloudAudioStore {
    if (ReadAloudAudioStore.instance === null) {
      ReadAloudAudioStore.instance = new ReadAloudAudioStore();
    }
    return ReadAloudAudioStore.instance;
  }

  /** 注入数据层 dao 与应用 filesDir（EntryAbility 接线）。 */
  init(store: ReadAloudAudioDownloadStore, filesDir: string): void {
    this.store = store;
    this.filesDir = filesDir;
  }

  get isReady(): boolean {
    return this.store !== null && this.filesDir.length > 0;
  }

  /** 上游 progress: StateFlow<Progress>：取值 + 订阅。 */
  get progress(): ReadAloudAudioProgress {
    return this.progressValue;
  }

  subscribe(listener: ReadAloudAudioProgressListener): () => void {
    this.listeners.push(listener);
    return () => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  /** 开一批下载：只写内存状态，界面点下按钮立刻就能看到「进行中」。 */
  beginDownload(bookUrl: string, chapterTotal: number): void {
    const progress = new ReadAloudAudioProgress();
    progress.running = true;
    progress.bookUrl = bookUrl;
    progress.chapterTotal = Math.max(chapterTotal, 1);
    this.setProgress(progress);
  }

  /** 进度一律走整体改写（上游用 update {} 原子改写，避免不同协程互相覆盖）。 */
  updateProgress(transform: (progress: ReadAloudAudioProgress) => ReadAloudAudioProgress): void {
    this.setProgress(transform(this.progressValue));
  }

  finishProgress(): void {
    const next: ReadAloudAudioProgress = this.progressValue;
    next.running = false;
    this.setProgress(next);
  }

  private setProgress(progress: ReadAloudAudioProgress): void {
    this.progressValue = progress;
    for (const listener of this.listeners) {
      listener(progress);
    }
  }

  private dirOf(bookUrl: string): string {
    return this.filesDir + '/readAloudAudio/' + md5Encode16(bookUrl);
  }

  /** 这份文件是不是无声占位（不是真音频）。 */
  static isSilentPlaceholder(path: string): boolean {
    return ReadAloudAudioStore.fileSize(path) === ReadAloudAudioStore.SILENT_SOUND_BYTES;
  }

  /** 这一句已经下载好的音频；没有、半截文件、无声占位都返回 null。 */
  downloadedFile(bookUrl: string, fileName: string): string | null {
    if (bookUrl.length === 0 || this.filesDir.length === 0) {
      return null;
    }
    const path: string = this.dirOf(bookUrl) + '/' + fileName + '.mp3';
    const size: number = ReadAloudAudioStore.fileSize(path);
    if (size <= 0 || size === ReadAloudAudioStore.SILENT_SOUND_BYTES) {
      return null;
    }
    return path;
  }

  /** 把合成在缓存目录里的那份复制进下载区（缓存会被清，下载区不会）。 */
  saveFrom(bookUrl: string, fileName: string, source: string): string | null {
    const dir: string = this.dirOf(bookUrl);
    try {
      fs.mkdirSync(dir, true);
    } catch (e) {
      Logger.error('ReadAloudAudioStore: 建目录失败 ' + (e as Error).message);
    }
    const target: string = dir + '/' + fileName + '.mp3';
    const targetSize: number = ReadAloudAudioStore.fileSize(target);
    if (targetSize === ReadAloudAudioStore.SILENT_SOUND_BYTES) {
      // 下载失败留下的空壳：让新合成出来的那份覆盖它
      ReadAloudAudioStore.deleteFile(target);
    } else if (targetSize > 0) {
      // 合成缓存已清、下载区仍留有完整文件：视为命中，不重复合成
      return target;
    }
    if (ReadAloudAudioStore.fileSize(source) <= 0) {
      return null;
    }
    // 先写同目录临时文件，成功后 rename 覆盖目标：中途失败只留 .tmp-*，
    // 目标既不会被写成半截文件，也不会出现「行说有、文件坏了」的坏引用。
    const temp: string = ReadAloudAudioStore.tempPath(target);
    try {
      fs.copyFileSync(source, temp);
    } catch (e) {
      ReadAloudAudioStore.deleteFile(temp);
      Logger.error('ReadAloudAudioStore: 复制失败 ' + (e as Error).message);
      return null;
    }
    if (!ReadAloudAudioStore.commitTemp(temp, target)) {
      Logger.error('ReadAloudAudioStore: 临时文件落位失败 ' + target);
      return null;
    }
    return target;
  }

  async list(bookUrl: string): Promise<ReadAloudAudioDownload[]> {
    const store = this.requireStore();
    if (store === null) {
      return [];
    }
    return await store.getForBook(bookUrl);
  }

  async downloadedChapters(bookUrl: string): Promise<Set<number>> {
    const store = this.requireStore();
    if (store === null) {
      return new Set<number>();
    }
    const chapters: number[] = await store.getDownloadedChapters(bookUrl);
    return new Set<number>(chapters);
  }

  async record(bookUrl: string, chapterIndex: number, title: string,
    files: string[]): Promise<void> {
    const store = this.requireStore();
    if (store === null) {
      return;
    }
    const row = new ReadAloudAudioDownload();
    row.bookUrl = bookUrl;
    row.chapterIndex = chapterIndex;
    row.title = title;
    row.files = files.join(',');
    row.createTime = Date.now();
    await store.upsert(row);
  }

  /** 删掉一章的下载音频与记录，返回删掉的句子数。 */
  async delete(bookUrl: string, chapterIndex: number): Promise<number> {
    const store = this.requireStore();
    if (store === null) {
      return 0;
    }
    const row = await store.getOne(bookUrl, chapterIndex);
    if (row === null) {
      return 0;
    }
    const dir: string = this.dirOf(bookUrl);
    const names: string[] = row.files.length === 0 ? [] : row.files.split(',');
    // 先移入同目录下的临时回收站，删行成功后才真正删除；删行失败则把文件移回，
    // 保证「行在 → 文件在」。旧做法先删文件再删行，删行失败就留下指向空文件的坏引用。
    const trash: string = ReadAloudAudioStore.trashDir(dir);
    if (!ReadAloudAudioStore.moveToTrash(dir, trash, names)) {
      Logger.warn('ReadAloudAudioStore: 移入回收站失败，放弃本次删除 ' + bookUrl);
      return 0;
    }
    try {
      await store.delete(bookUrl, chapterIndex);
    } catch (e) {
      ReadAloudAudioStore.restoreFromTrash(dir, trash, names);
      throw e as Error;
    }
    ReadAloudAudioStore.purgeTrash(trash);
    return names.length;
  }

  /** 删掉若干章（目录页长按菜单用）。 */
  async deleteChapters(bookUrl: string, chapterIndices: number[]): Promise<number> {
    let total: number = 0;
    for (const chapterIndex of chapterIndices) {
      total += await this.delete(bookUrl, chapterIndex);
    }
    return total;
  }

  /** 整本书的下载音频全清（书架/缓存管理里用）。 */
  async deleteBook(bookUrl: string): Promise<number> {
    const store = this.requireStore();
    if (store === null) {
      return 0;
    }
    const rows: ReadAloudAudioDownload[] = await store.getForBook(bookUrl);
    const dir: string = this.dirOf(bookUrl);
    const allNames: string[] = [];
    for (const row of rows) {
      const names: string[] = row.files.length === 0 ? [] : row.files.split(',');
      for (const name of names) {
        allNames.push(name);
      }
    }
    const trash: string = ReadAloudAudioStore.trashDir(dir);
    if (!ReadAloudAudioStore.moveToTrash(dir, trash, allNames)) {
      Logger.warn('ReadAloudAudioStore: 整书移入回收站失败，放弃本次删除 ' + bookUrl);
      return 0;
    }
    try {
      await store.deleteForBook(bookUrl);
    } catch (e) {
      ReadAloudAudioStore.restoreFromTrash(dir, trash, allNames);
      throw e as Error;
    }
    ReadAloudAudioStore.purgeTrash(trash);
    return allNames.length;
  }

  private requireStore(): ReadAloudAudioDownloadStore | null {
    const store = this.store;
    if (store === null || this.filesDir.length === 0) {
      Logger.warn('ReadAloudAudioStore: 未接线（store/filesDir 为空）');
      return null;
    }
    return store;
  }

  private static fileSize(path: string): number {
    try {
      return fs.statSync(path).size;
    } catch (e) {
      return 0;
    }
  }

  private static deleteFile(path: string): void {
    try {
      fs.unlinkSync(path);
    } catch (e) {
      // 不存在即视为已删除（上游 FileUtils.delete 忽略失败）
    }
  }

  // ---- 文件系统原子性辅助（临时文件 + 同目录 rename / 回收站） ---------------

  /** 目标同目录下的临时名：同一卷内 rename 是原子的，跨卷时退化但仍是「先写后换」 */
  private static tempPath(target: string): string {
    return target + '.tmp-' + Date.now();
  }

  /** 把已经写好的临时文件 rename 成目标；失败清临时文件并返回 false，目标保持不变 */
  private static commitTemp(temp: string, target: string): boolean {
    try {
      fs.moveFileSync(temp, target);
      return true;
    } catch (e) {
      ReadAloudAudioStore.deleteFile(temp);
      return false;
    }
  }

  /** 同目录回收站路径（用点前缀，避免被当成一章的音频） */
  private static trashDir(dir: string): string {
    return dir + '/.trash-' + Date.now();
  }

  /** 把一批文件移进回收站；任一步失败就把已移的移回并返回 false（调用方据此放弃删行） */
  private static moveToTrash(dir: string, trash: string, names: string[]): boolean {
    if (names.length === 0) {
      return true;
    }
    try {
      fs.mkdirSync(trash, true);
    } catch (e) {
      return false;
    }
    const moved: string[] = [];
    for (const name of names) {
      const source: string = dir + '/' + name + '.mp3';
      if (ReadAloudAudioStore.fileSize(source) <= 0) {
        continue;
      }
      try {
        fs.moveFileSync(source, trash + '/' + name + '.mp3');
        moved.push(name);
      } catch (e) {
        ReadAloudAudioStore.restoreFromTrash(dir, trash, moved);
        ReadAloudAudioStore.purgeTrash(trash);
        return false;
      }
    }
    return true;
  }

  /** 从回收站移回下载区（删行失败时回滚，保证「行在 → 文件在」） */
  private static restoreFromTrash(dir: string, trash: string, names: string[]): void {
    for (const name of names) {
      const from: string = trash + '/' + name + '.mp3';
      if (ReadAloudAudioStore.fileSize(from) <= 0) {
        continue;
      }
      try {
        fs.moveFileSync(from, dir + '/' + name + '.mp3');
      } catch (e) {
        Logger.warn('ReadAloudAudioStore: 回收站回滚失败 ' + from);
      }
    }
  }

  /** 删除干净后清掉回收站目录（目录已空） */
  private static purgeTrash(trash: string): void {
    try {
      const names: string[] = fs.listFileSync(trash);
      for (const name of names) {
        ReadAloudAudioStore.deleteFile(trash + '/' + name);
      }
      fs.rmdirSync(trash);
    } catch (e) {
      // 回收站不存在或已清，忽略（残留的 .trash-* 不是坏引用，下次清理会带走）
    }
  }
}
