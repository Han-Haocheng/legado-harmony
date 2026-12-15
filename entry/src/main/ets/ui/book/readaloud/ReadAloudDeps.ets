/**
 * 朗读 UI 的依赖注入点（UI 只依赖端口，不直接 new 数据层实现）。
 *
 * 上游对照：ui/book/readaloud/ReadAloudPlayerScreen.kt 里通过 Koin 注入的
 *   ReadAloudVoiceRepository / CastCharacterRepository / ReadAloudSettingsGateway / HttpTtsRepository。
 * 鸿蒙端没有 Koin，装配点是组合根 di/AppModule.init 末尾的一次 configure（只此一处），UI 侧只读这里。
 *
 * 未接线时 UI 必须显式显示「数据层未接线」，不能拿空列表冒充「没有音色」。
 */
import { common } from '@kit.AbilityKit';
import { ReadAloudVoiceDao } from '../../../data/dao/ReadAloudVoiceDao';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { HttpTtsEngineGateway } from '../../../domain/gateway/HttpTtsEngineGateway';
import { ReadAloud } from '../../../model/audio/ReadAloud';
import { HttpTtsSourceStore } from '../../../service/audio/HttpReadAloudService';
import { ReadAloudChapterLoader } from '../../../service/audio/BaseReadAloudService';

export class ReadAloudDeps {
  private static instance: ReadAloudDeps | null = null;

  voiceDao: ReadAloudVoiceDao | null = null;
  castDao: CastCharacterDao | null = null;
  httpSourceStore: HttpTtsSourceStore | null = null;
  /**
   * HTTP TTS 引擎清单网关（上游 HttpTtsEngineRepository；设置页「朗读引擎」下拉的数据源之一，
   * 另一源是系统引擎能力项，见 help/audio/ReadAloudEngineCatalog.ets）。
   */
  httpEngines: HttpTtsEngineGateway | null = null;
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

  /** 一次性接线（di/AppModule.init 末尾调用；重复调用以最后一次为准）。 */
  configure(voiceDao: ReadAloudVoiceDao, castDao: CastCharacterDao,
    httpSourceStore: HttpTtsSourceStore | null, httpEngines: HttpTtsEngineGateway | null,
    chapterLoader: ReadAloudChapterLoader | null,
    context: common.UIAbilityContext): void {
    this.voiceDao = voiceDao;
    this.castDao = castDao;
    this.httpSourceStore = httpSourceStore;
    this.httpEngines = httpEngines;
    this.chapterLoader = chapterLoader;
    this.context = context;
    this.cacheDir = context.cacheDir;
    this.filesDir = context.filesDir;
  }

  /**
   * 数据层与正文来源是否已接线（朗读页「数据层未接线」提示与起播前置的判据）。
   *
   * 判据是三端口齐备：音色 DAO + 角色 DAO + 章节正文来源。缺任一项都可能表现为
   * 「音色列表空 / 角色列表空 / 起播拿不到正文」，因此不许只判其中两项。
   */
  isWired(): boolean {
    return this.voiceDao !== null && this.castDao !== null && this.chapterLoader !== null;
  }

  /**
   * 把已装配的依赖注入朗读单例（幂等；缺项不覆盖已有值）。
   *
   * 上游对照：ui/book/readaloud/player/ReadAloudPlayerCoordinator.kt:55-63 的构造注入面
   * （sessionStore / readAloudSettingsGateway / httpTtsRepository / voiceGateway / bookRepository ...，
   * 在 Koin 侧装配后作为构造参数传入）；本端没有 Koin，等价物就是这一处显式注入。
   * 调用点两处：朗读页 ReadAloudViewModel.load（进入朗读设置页时）与阅读器 ReaderView.startAloud（起播前）。
   */
  applyTo(aloud: ReadAloud): void {
    if (this.chapterLoader !== null) {
      aloud.setChapterLoader(this.chapterLoader);
    }
    if (this.httpSourceStore !== null && this.cacheDir.length > 0) {
      aloud.configureHttpTts(this.httpSourceStore, this.cacheDir);
    }
    if (this.context !== null) {
      aloud.setBackgroundContext(this.context);
    }
  }
}
