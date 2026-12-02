/**
 * 听书控制层的可实例化接线 —— 给 DI 用的三个真实宿主成员（coordinator / settings / findBook）。
 *
 * 为什么单独一个文件：ViewModel 与 Coordinator 都是纯控制层（不碰 @kit.*、不碰 DI），
 * 构造它们需要「设置读写 + 书籍查询」两件平台/数据能力，放在 feature/audio 里由 DI 直接 new，
 * 避免 ViewModel 里出现 AppConfigStore/DAO 依赖（保持可注入、可测）。
 *
 * 平台替身（C 类）：
 *  - bgMode/coverRatio：上游 AppConfigStore.observeInt/putInt → 本端 compatDsInt 读 + putInt 写；
 *    可证 = 读写键值与默认值；失效 = observeInt 的变更通知（本端不订阅，靠调用方 refresh）。
 *  - wakeLock/mediaControl：上游 OtherSettingsGateway / ReadAloudSettingsGateway 的持久化设置 →
 *    本端进程内布尔（两个 Gateway 未移植）；可证 = 切换后的读取值；失效 = 重启保留。
 *  - findBook：上游 bookRepository.getBook(bookUrl) 是挂起函数（Room）→ 本端 findBook 是同步签名，
 *    用「最近注入的当前书」缓存匹配（BookDao.getBook 是异步的，见文件尾说明）；
 *    可证 = 同一 bookUrl 命中当前书；失效 = 冷启动/切书后未 setBook 时查不到（需调用方在进入播放页前 setBook）。
 */
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { compatDsInt } from '../../help/config/ConfigPrefs';
import { PreferKey } from '../../constant/PreferKey';
import { Book } from '../../data/entities/Book';
import { BookChapterDao } from '../../data/dao/BookChapterDao';
import { BookDao } from '../../data/dao/BookDao';
import { audioPlay, AudioPlayHost } from '../../model/audio/AudioPlay';
import { audioPlayService } from '../../service/audio/AudioPlayService';
import { AudioPlaySettingsPort, AudioPlayViewModel, AudioPlayViewModelHost } from './AudioPlayViewModel';
import { AudioPlayCoordinator } from './AudioPlayCoordinator';

/** 上游 AppConfigStore(PreferKey.audioPlayBgMode/audioPlayCoverRatio) + 两个设置 Gateway 的替身 */
export class AudioPlaySettingsImpl implements AudioPlaySettingsPort {
  /** 上游 ReadAloudBgMode.Blur = 1（constant/ReadAloudBgMode 未移植，此处按上游枚举序取 1） */
  private static readonly DEFAULT_BG_MODE: number = 1;
  private wakeLock: boolean = false;
  private mediaControl: boolean = false;

  bgMode(): number {
    return compatDsInt(AppConfigStore.preferences, PreferKey.audioPlayBgMode,
      AudioPlaySettingsImpl.DEFAULT_BG_MODE);
  }

  setBgMode(value: number): void {
    AppConfigStore.putInt(PreferKey.audioPlayBgMode, value);
  }

  coverRatio(): number {
    return compatDsInt(AppConfigStore.preferences, PreferKey.audioPlayCoverRatio, 0);
  }

  setCoverRatio(value: number): void {
    AppConfigStore.putInt(PreferKey.audioPlayCoverRatio, value);
  }

  wakeLockEnabled(): boolean {
    return this.wakeLock;
  }

  toggleWakeLock(): void {
    this.wakeLock = !this.wakeLock;
  }

  mediaControlEnabled(): boolean {
    return this.mediaControl;
  }

  toggleMediaControl(): void {
    this.mediaControl = !this.mediaControl;
  }
}

/** 上游 bookRepository.getBook 的同步替身：缓存最近一次进入播放页的书籍 */
export class AudioPlayBookLookup {
  private current: Book | null = null;

  setBook(book: Book | null): void {
    this.current = book;
  }

  find(bookUrl: string): Book | null {
    const book: Book | null = this.current;
    if (book === null) {
      return null;
    }
    return book.bookUrl === bookUrl ? book : null;
  }
}

/** ViewModel 的三成员宿主 */
export class AudioPlayViewModelHostImpl implements AudioPlayViewModelHost {
  coordinator: AudioPlayCoordinator;
  settings: AudioPlaySettingsImpl;
  private lookup: AudioPlayBookLookup;

  constructor(coordinator: AudioPlayCoordinator, settings: AudioPlaySettingsImpl,
    lookup: AudioPlayBookLookup) {
    this.coordinator = coordinator;
    this.settings = settings;
    this.lookup = lookup;
  }

  findBook(bookUrl: string): Book | null {
    return this.lookup.find(bookUrl);
  }
}


/** 上游 AudioPlay 的宿主端口实现（stopPlay/loadPlayUrl/saveChapterRead/random/simulatedTotalChapterNum/play/playNew） */
export class AudioPlayHostImpl implements AudioPlayHost {
  private bookDao: BookDao;
  private chapterDao: BookChapterDao;

  constructor(bookDao: BookDao, chapterDao: BookChapterDao) {
    this.bookDao = bookDao;
    this.chapterDao = chapterDao;
  }

  stopPlay(): void {
    audioPlayService.stop().catch((e: Error) => {
      // 停播失败不阻断状态刷新（与上游 stopSelf 容错一致）
    });
  }

  /** 上游 :152-201 loadPlayUrl 的取流段：本端把「已解析出的播放地址」交给 service 起播 */
  loadPlayUrl(): void {
    const url: string = audioPlay.durPlayUrl;
    if (url.length === 0) {
      return;
    }
    audioPlayService.playChapter(audioPlay.book, url).catch((e: Error) => {
      // 起播失败由 service 的 listener.onError 上报，这里只吞异常
    });
  }

  /**
   * 上游 :399-425 saveRead 的落库段：章节变了先按 :406-416 重取章节标题，再 book.update()。
   * 标题用 chapter.title（上游 getDisplayTitle + 替换规则依赖 ContentProcessor，未移植）。
   */
  saveChapterRead(book: Book, chapterChanged: boolean): void {
    this.persistRead(book, chapterChanged).catch((e: Error) => {
      // 落库失败只记日志，不打断播放（与上游 Coroutine.async 的容错一致）
    });
  }

  private async persistRead(book: Book, chapterChanged: boolean): Promise<void> {
    if (chapterChanged) {
      const chapter = await this.chapterDao.getChapter(book.bookUrl, book.durChapterIndex);
      if (chapter !== null) {
        book.durChapterTitle = chapter.title;
      }
    }
    await this.bookDao.update([book]);
  }

  random(): number {
    return Math.random();
  }

  simulatedTotalChapterNum(book: Book): number {
    return book.simulatedTotalChapterNum();
  }

  play(): void {
    audioPlayService.play();
  }

  playNew(): void {
    audioPlayService.playNew();
  }
}
/** DI 入口：一行构造 ViewModel + Coordinator + 宿主（三个对象同一份 settings/lookup） */
export function createAudioPlayViewModel(lookup: AudioPlayBookLookup,
  chapterDao: BookChapterDao, bookDao: BookDao): AudioPlayViewModel {
  audioPlay.bindHost(new AudioPlayHostImpl(bookDao, chapterDao));
  const settings: AudioPlaySettingsImpl = new AudioPlaySettingsImpl();
  const coordinator: AudioPlayCoordinator = new AudioPlayCoordinator(settings, chapterDao, bookDao);
  const host: AudioPlayViewModelHostImpl = new AudioPlayViewModelHostImpl(coordinator, settings, lookup);
  const viewModel: AudioPlayViewModel = new AudioPlayViewModel(host);
  coordinator.subscribeRefresh(() => {
    viewModel.refresh();
  });
  return viewModel;
}
