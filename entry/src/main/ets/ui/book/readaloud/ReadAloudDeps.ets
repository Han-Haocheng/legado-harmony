/**
 * 朗读 UI 的依赖注入点（UI 只依赖端口，不直接 new 数据层实现）。
 *
 * 上游对照：ui/book/readaloud/ReadAloudPlayerScreen.kt 里通过 Koin 注入的
 *   ReadAloudVoiceRepository / CastCharacterRepository / ReadAloudSettingsGateway / HttpTtsRepository。
 * 鸿蒙端没有 Koin，装配点在 EntryAbility/AppModule（Lead 接线），UI 侧只读这里。
 *
 * 未接线时 UI 必须显式显示「数据层未接线」，不能拿空列表冒充「没有音色」。
 */
import { common } from '@kit.AbilityKit';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { HttpTtsSourceStore } from '../../../service/audio/HttpReadAloudService';
import { ReadAloudChapterLoader } from '../../../service/audio/BaseReadAloudService';

export class ReadAloudDeps {
  private static instance: ReadAloudDeps | null = null;

  voiceDao: ReadAloudVoiceDao | null = null;
  castDao: CastCharacterDao | null = null;
  httpSourceStore: HttpTtsSourceStore | null = null;
  chapterLoader: ReadAloudChapterLoader | null = null;
  /** 合成缓存目录（context.cacheDir） */
  cacheDir: string = '';
  /** 下载区根目录（context.filesDir） */
  filesDir: string = '';
  context: common.UIAbilityContext | null = null;

  static shared(): ReadAloudDeps {
    if (ReadAloudDeps.instance === null) {
      ReadAloudDeps.instance = new ReadAloudDeps();
    }
    return ReadAloudDeps.instance;
  }

  /** 一次性接线（EntryAbility onCreate 里调用；重复调用以最后一次为准）。 */
  configure(voiceDao: ReadAloudVoiceDao, castDao: CastCharacterDao,
    httpSourceStore: HttpTtsSourceStore | null, chapterLoader: ReadAloudChapterLoader | null,
    context: common.UIAbilityContext): void {
    this.voiceDao = voiceDao;
    this.castDao = castDao;
    this.httpSourceStore = httpSourceStore;
    this.chapterLoader = chapterLoader;
    this.context = context;
    this.cacheDir = context.cacheDir;
    this.filesDir = context.filesDir;
  }

  isReady(): boolean {
    return this.voiceDao !== null && this.castDao !== null;
  }
}
