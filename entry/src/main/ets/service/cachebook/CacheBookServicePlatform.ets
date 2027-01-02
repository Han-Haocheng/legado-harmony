/**
 * CacheBookService 平台宿主（卡 A，issue #773）。
 *
 * 上游对照（Android 平台边界 → 鸿蒙平台 API，上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）：
 *  - android.app.Service + startForegroundService(Intent) → 进程内单例懒建 CacheBookService：
 *    首次投递 onCreate()，每次投递 onStartCommand(intent, 0, ++startId)；stopSelf 延后到 microtask 执行 onDestroy。
 *  - NotificationCompat.Builder / notify / startForeground → @kit.NotificationKit notificationManager.publish
 *    （NOTIFICATION_CONTENT_BASIC_TEXT；isOngoing / isAlertOnce / wantAgent / actionButtons 逐项映射；
 *     鸿蒙 NotificationRequest 无 visibility / 进度条 / 自定义状态栏小图标字段，progress 以 additionalText 呈现）。
 *  - 前台保活 → @kit.BackgroundTasksKit backgroundTaskManager.startBackgroundRunning(ContinuousTaskRequest)
 *    （API 21+ 重载，MODE_DATA_TRANSFER + SUBMODE_LIVE_VIEW_NOTIFICATION：避开旧重载「同一 UIAbility 同时只能一个
 *     长时任务」与 AudioPlayBackgroundTask/ReadAloudBackgroundTask 的 AUDIO_PLAYBACK 冲突）；
 *    进度更新走 updateDataTransferProgress（API 26.0.1，仅 DATA_TRANSFER 长时任务）。
 *  - PendingIntent → @kit.AbilityKit wantAgent.getWantAgent(START_ABILITY)，want.parameters.cacheBookAction 带动作。
 *  - java.lang.Runtime 内存读数 → @ohos.hidebug（VM heap 读数，仅诊断日志）。
 *  - LogUtils / AppLog → utils/AppLog Logger。
 *  - R.string → 产品 base string.json 的 6 项英文串（不随系统 locale）。
 *
 * 通知动作回链：EntryAbility.onNewWant / 冷启 launchWant → CacheBookServicePlatformHost.dispatchWant(want)；
 * AppModule.init 尚未完成时动作进静态待发队列，页面在 AppModule.init 后调用 drainPending() 投递。
 *
 * 仅宿主层：CacheBookModel.install 仍无调用点，下载未恢复（首次下载会在 CacheBookModel.createRepository 抛错）。
 * 平台替身范围与失效范围登记在 docs/known-deviations.md。
 */
import { common, wantAgent } from '@kit.AbilityKit';
import type { Want, WantAgent } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import hidebug from '@ohos.hidebug';
import type { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../../utils/AppLog';
import {
  CacheBookNotificationSpec,
  CacheBookPendingIntent,
  CacheBookRuntimeMemory,
  CacheBookService,
  CacheBookServiceIntent,
} from '../CacheBookService';
import type {
  CacheBookNotificationBuilder,
  CacheBookServiceContext,
  CacheBookServiceDataPort,
  CacheBookServiceHost,
} from '../CacheBookService';
import type { Book } from '../../data/entities/Book';
import type { BookChapter } from '../../data/entities/BookChapter';
import type { BookChapterDao } from '../../data/dao/BookChapterDao';
import type { BookDao } from '../../data/dao/BookDao';
import type { DownloadCacheSettingsGateway } from '../../domain/gateway/DownloadCacheSettingsGateway';

const CACHE_BOOK_ACTION_PARAM: string = 'cacheBookAction';
const CACHE_BOOK_ACTIVITY_INTENT: string = 'activity:cacheActivity';
const CACHE_BOOK_ACTIVITY_CODE: string = 'cacheActivity';
const CACHE_BOOK_NOTIFICATION_ID_FALLBACK: number = -1;
const BYTES_PER_MB: bigint = BigInt(1024);

/** 资源名 → 产品 base 英文串（上游 R.string.*；值与 entry/src/main/resources/base/element/string.json 同源） */
const CACHE_BOOK_STRINGS: Map<string, string> = new Map<string, string>([
  ['service_starting', 'Starting service'],
  ['offline_cache', 'Offline cache'],
  ['cancel', 'Cancel'],
  ['error_no_source', 'No source'],
  ['error_get_book_info', 'Failed to obtain book information'],
  ['error_get_chapter_list', 'Failed to obtain chapters list'],
]);

/** 动作按钮快照的编码项：icon|title|pendingIntent */
class CacheBookActionDescriptor {
  readonly icon: string;
  readonly title: string;
  readonly intent: string;

  constructor(icon: string, title: string, intent: string) {
    this.icon = icon;
    this.title = title;
    this.intent = intent;
  }
}

/** 上游 NotificationCompat.Builder 的字段累积 + build() 快照（宿主侧实现） */
export class CacheBookNotificationBuilderImpl implements CacheBookNotificationBuilder {
  private readonly channelId: string;
  private smallIcon: string = '';
  private ongoing: boolean = false;
  private onlyAlertOnce: boolean = false;
  private contentTitle: string = '';
  private contentText: string = '';
  private contentIntent: string = '';
  private actions: string[] = [];
  private visibility: number = 0;
  private progressMax: number = 0;
  private progress: number = 0;
  private indeterminate: boolean = false;

  constructor(channelId: string) {
    this.channelId = channelId;
  }

  setSmallIcon(icon: string): CacheBookNotificationBuilder {
    this.smallIcon = icon;
    return this;
  }

  setOngoing(ongoing: boolean): CacheBookNotificationBuilder {
    this.ongoing = ongoing;
    return this;
  }

  setOnlyAlertOnce(onlyAlertOnce: boolean): CacheBookNotificationBuilder {
    this.onlyAlertOnce = onlyAlertOnce;
    return this;
  }

  setContentTitle(title: string): CacheBookNotificationBuilder {
    this.contentTitle = title;
    return this;
  }

  setContentText(text: string): CacheBookNotificationBuilder {
    this.contentText = text;
    return this;
  }

  setContentIntent(intent: CacheBookPendingIntent): CacheBookNotificationBuilder {
    this.contentIntent = intent.toString();
    return this;
  }

  addAction(icon: string, title: string, intent: CacheBookPendingIntent): CacheBookNotificationBuilder {
    this.actions.push(icon + '|' + title + '|' + intent.toString());
    return this;
  }

  setVisibility(visibility: number): CacheBookNotificationBuilder {
    this.visibility = visibility;
    return this;
  }

  setProgress(max: number, progress: number, indeterminate: boolean): CacheBookNotificationBuilder {
    this.progressMax = max;
    this.progress = progress;
    this.indeterminate = indeterminate;
    return this;
  }

  build(): CacheBookNotificationSpec {
    const spec: CacheBookNotificationSpec = new CacheBookNotificationSpec();
    spec.channelId = this.channelId;
    spec.smallIcon = this.smallIcon;
    spec.contentTitle = this.contentTitle;
    spec.contentText = this.contentText;
    spec.progressMax = this.progressMax;
    spec.progress = this.progress;
    spec.indeterminate = this.indeterminate;
    spec.ongoing = this.ongoing;
    spec.onlyAlertOnce = this.onlyAlertOnce;
    spec.visibility = this.visibility;
    spec.actions = this.actions.slice();
    spec.contentIntent = this.contentIntent;
    return spec;
  }
}

/** appDb 章节/书籍读写的产品真身适配（上游 appDb.bookChapterDao.getChapterCount/insert 与 Book.update()） */
export class CacheBookServiceDataPortImpl implements CacheBookServiceDataPort {
  private readonly chapters: BookChapterDao;
  private readonly books: BookDao;

  constructor(chapters: BookChapterDao, books: BookDao) {
    this.chapters = chapters;
    this.books = books;
  }

  async chapterCount(bookUrl: string): Promise<number> {
    return this.chapters.getChapterCount(bookUrl);
  }

  async insertChapters(chapters: BookChapter[]): Promise<void> {
    if (chapters.length === 0) {
      return;
    }
    const bookUrl: string = chapters[0].bookUrl;
    await this.chapters.insert(bookUrl, chapters);
  }

  async updateBook(book: Book): Promise<void> {
    await this.books.update([book]);
  }
}

/**
 * CacheBookService 平台宿主：CacheBookServiceHost（12 方法）+ CacheBookServiceContext（投递面）。
 * 进程内单例服务实例由本类持有；AppModule.init 构造本类，EntryAbility/pages 负责动作回链。
 */
export class CacheBookServicePlatformHost implements CacheBookServiceHost, CacheBookServiceContext {
  private static activeHost: CacheBookServicePlatformHost | null = null;
  private static pendingActions: string[] = [];

  private readonly context: common.UIAbilityContext;
  private readonly gateway: DownloadCacheSettingsGateway;
  private readonly data: CacheBookServiceDataPort;
  private service: CacheBookService | null = null;
  private startId: number = 0;
  private stopScheduled: boolean = false;
  private foregroundNotificationId: number = CACHE_BOOK_NOTIFICATION_ID_FALLBACK;
  private pendingAgents: Map<string, Promise<WantAgent | null>> = new Map<string, Promise<WantAgent | null>>();
  private continuousTaskActive: boolean = false;
  private continuousTaskRequesting: boolean = false;
  private continuousTaskId: number = CACHE_BOOK_NOTIFICATION_ID_FALLBACK;
  private continuousTaskEpoch: number = 0;
  private lastNotificationSpec: CacheBookNotificationSpec | null = null;
  private notificationQueue: Promise<void> = Promise.resolve();

  constructor(context: common.UIAbilityContext, gateway: DownloadCacheSettingsGateway,
    data: CacheBookServiceDataPort) {
    this.context = context;
    this.gateway = gateway;
    this.data = data;
    CacheBookServicePlatformHost.activeHost = this;
  }

  /** 入口 Want 的动作回链（EntryAbility 冷启 launchWant / 热启 onNewWant 共用） */
  static dispatchWant(want: Want): void {
    const parameters: Record<string, Object> | undefined = want.parameters;
    if (parameters === undefined) {
      return;
    }
    const raw: Object | undefined = parameters[CACHE_BOOK_ACTION_PARAM];
    if (raw === undefined || raw === null) {
      return;
    }
    const action: string = String(raw);
    if (action.length === 0) {
      return;
    }
    const host: CacheBookServicePlatformHost | null = CacheBookServicePlatformHost.activeHost;
    if (host === null) {
      CacheBookServicePlatformHost.pendingActions.push(action);
      return;
    }
    host.startForegroundService(new CacheBookServiceIntent(action));
  }

  /** AppModule.init 完成后由页面调用：投递初始化前排队/待派发的动作 */
  drainPending(): void {
    const actions: string[] = CacheBookServicePlatformHost.pendingActions;
    CacheBookServicePlatformHost.pendingActions = [];
    for (const action of actions) {
      this.startForegroundService(new CacheBookServiceIntent(action));
    }
  }

  // ---- CacheBookServiceContext（上游 Context.startForegroundService 投递面） ----
  startForegroundService(intent: CacheBookServiceIntent): void {
    if (this.stopScheduled) {
      this.performStopSelf();
    }
    let created: boolean = false;
    try {
      if (this.service === null) {
        this.service = new CacheBookService(this.gateway, this, this.data);
        created = true;
        this.service.onCreate();
      }
      this.startId += 1;
      this.service.onStartCommand(intent, 0, this.startId);
    } catch (error) {
      if (created) {
        this.service = null;
      }
      throw error as Error;
    }
  }

  // ---- CacheBookServiceHost（通知 / 资源串 / 前台 / PendingIntent / 内存 / 日志） ----
  newNotificationBuilder(channelId: string): CacheBookNotificationBuilder {
    return new CacheBookNotificationBuilderImpl(channelId);
  }

  getString(resName: string): string {
    const value: string | undefined = CACHE_BOOK_STRINGS.get(resName);
    return value !== undefined ? value : '';
  }

  notify(id: number, notification: CacheBookNotificationSpec): void {
    this.lastNotificationSpec = notification;
    this.enqueuePublish(id, notification);
    this.updateTransferProgress(notification);
  }

  startForeground(id: number, notification: CacheBookNotificationSpec): void {
    this.foregroundNotificationId = id;
    this.lastNotificationSpec = notification;
    this.enqueuePublish(id, notification);
    this.ensureContinuousTask();
    this.updateTransferProgress(notification);
  }

  stopForeground(_flag: number): void {
    this.stopContinuousTask();
    const id: number = this.foregroundNotificationId;
    this.foregroundNotificationId = CACHE_BOOK_NOTIFICATION_ID_FALLBACK;
    if (id >= 0) {
      this.cancelNotification(id);
    }
  }

  stopSelf(): void {
    // stopSelf 会在 onStartCommand / stopIfIdle 内同步被调（CacheBookService.ets:342/767），延后到 microtask 执行 onDestroy。
    if (this.stopScheduled) {
      return;
    }
    this.stopScheduled = true;
    Promise.resolve().then((): void => {
      if (this.stopScheduled) {
        this.performStopSelf();
      }
    });
  }

  activityPendingIntent(code: string): CacheBookPendingIntent {
    const key: string = 'activity:' + code;
    this.ensurePendingAgent('activity', code, key);
    return new CacheBookPendingIntent('activity', code);
  }

  servicePendingIntent(action: string): CacheBookPendingIntent {
    const key: string = 'service:' + action;
    this.ensurePendingAgent('service', action, key);
    return new CacheBookPendingIntent('service', action);
  }

  runtimeMemory(): CacheBookRuntimeMemory {
    try {
      const vm: hidebug.VMMemoryInfo = hidebug.getAppVMMemoryInfo();
      const limit: hidebug.MemoryLimit = hidebug.getAppMemoryLimit();
      const usedMb: number = Number(vm.heapUsed / BYTES_PER_MB);
      const totalMb: number = Number(vm.totalHeap / BYTES_PER_MB);
      const maxMb: number = Number(limit.vmTotalHeapSize / BYTES_PER_MB);
      return new CacheBookRuntimeMemory(usedMb, totalMb, maxMb);
    } catch (error) {
      const reason: string = CacheBookServicePlatformHost.describeError(error as BusinessError);
      Logger.warn('CacheBookServicePlatformHost: runtimeMemory 读取失败：' + reason);
      return new CacheBookRuntimeMemory(0, 0, 0);
    }
  }

  logError(message: string): void {
    Logger.error('[CacheBook] ' + message);
  }

  appLog(message: string): void {
    Logger.warn('[CacheBook] ' + message);
  }

  logDiagnostics(message: string): void {
    Logger.info('[CacheBookDiagnostics] ' + message);
  }

  private performStopSelf(): void {
    this.stopScheduled = false;
    const service: CacheBookService | null = this.service;
    if (service !== null) {
      this.service = null;
      try {
        service.onDestroy();
      } catch (error) {
        const reason: string = CacheBookServicePlatformHost.describeError(error as BusinessError);
        Logger.warn('CacheBookServicePlatformHost: onDestroy 失败：' + reason);
      }
    }
    this.stopContinuousTask();
    this.lastNotificationSpec = null;
    const id: number = this.foregroundNotificationId;
    this.foregroundNotificationId = CACHE_BOOK_NOTIFICATION_ID_FALLBACK;
    if (id >= 0) {
      this.cancelNotification(id);
    }
  }

  private ensurePendingAgent(kind: string, code: string, key: string): void {
    if (this.pendingAgents.has(key)) {
      return;
    }
    const want: Want = {
      bundleName: this.context.abilityInfo.bundleName,
      abilityName: this.context.abilityInfo.name,
    };
    if (kind === 'service') {
      const parameters: Record<string, Object> = {};
      parameters[CACHE_BOOK_ACTION_PARAM] = code;
      want.parameters = parameters;
    }
    const info: wantAgent.WantAgentInfo = {
      wants: [want],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: CacheBookServicePlatformHost.requestCodeOf(key),
    };
    let agent: Promise<WantAgent | null>;
    try {
      agent = wantAgent.getWantAgent(info).catch((error: Error): WantAgent | null => {
        Logger.warn('CacheBookServicePlatformHost: getWantAgent 失败：' + error.message);
        return null;
      });
    } catch (error) {
      const reason: string = CacheBookServicePlatformHost.describeError(error as BusinessError);
      Logger.warn('CacheBookServicePlatformHost: getWantAgent 抛错：' + reason);
      agent = Promise.resolve<WantAgent | null>(null);
    }
    this.pendingAgents.set(key, agent);
  }

  private resolveWantAgent(intentKey: string): Promise<WantAgent | null> {
    const existing: Promise<WantAgent | null> | undefined = this.pendingAgents.get(intentKey);
    if (existing !== undefined) {
      return existing;
    }
    return Promise.resolve<WantAgent | null>(null);
  }

  private enqueuePublish(id: number, spec: CacheBookNotificationSpec): void {
    this.notificationQueue = this.notificationQueue
      .then((): Promise<void> => this.publishNotification(id, spec))
      .catch((error: Error): void => {
        Logger.warn('CacheBookServicePlatformHost: 发布通知队列失败：' + error.message);
      });
  }

  private async publishNotification(id: number, spec: CacheBookNotificationSpec): Promise<void> {
    const request: notificationManager.NotificationRequest = await this.buildNotificationRequest(id, spec);
    try {
      await notificationManager.publish(request);
    } catch (error) {
      const reason: string = CacheBookServicePlatformHost.describeError(error as BusinessError);
      Logger.warn('CacheBookServicePlatformHost: publish 失败：' + reason);
    }
  }

  private async buildNotificationRequest(id: number,
    spec: CacheBookNotificationSpec): Promise<notificationManager.NotificationRequest> {
    const title: string = spec.contentTitle.length > 0 ? spec.contentTitle : this.getString('offline_cache');
    const text: string = spec.contentText.length > 0 ? spec.contentText : title;
    const normal: notificationManager.NotificationBasicContent = {
      title: title,
      text: text,
    };
    const progressText: string = CacheBookServicePlatformHost.progressTextOf(spec);
    if (progressText.length > 0) {
      normal.additionalText = progressText;
    }
    const content: notificationManager.NotificationContent = {
      notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
      normal: normal,
    };
    const request: notificationManager.NotificationRequest = {
      id: id,
      content: content,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing: spec.ongoing,
      isAlertOnce: spec.onlyAlertOnce,
    };
    if (spec.contentIntent.length > 0) {
      const contentAgent: WantAgent | null = await this.resolveWantAgent(spec.contentIntent);
      if (contentAgent !== null) {
        request.wantAgent = contentAgent;
      }
    }
    const buttons: notificationManager.NotificationActionButton[] = [];
    for (const encoded of spec.actions) {
      const action: CacheBookActionDescriptor | null = CacheBookServicePlatformHost.parseAction(encoded);
      if (action === null) {
        continue;
      }
      const actionAgent: WantAgent | null = await this.resolveWantAgent(action.intent);
      if (actionAgent === null) {
        continue;
      }
      const button: notificationManager.NotificationActionButton = {
        title: action.title,
        wantAgent: actionAgent,
      };
      buttons.push(button);
    }
    if (buttons.length > 0) {
      request.actionButtons = buttons;
    }
    return request;
  }

  private cancelNotification(id: number): void {
    notificationManager.cancel(id).catch((error: Error): void => {
      Logger.warn('CacheBookServicePlatformHost: cancel 通知失败：' + error.message);
    });
  }

  private ensureContinuousTask(): void {
    if (this.continuousTaskActive || this.continuousTaskRequesting) {
      return;
    }
    this.continuousTaskRequesting = true;
    const epoch: number = this.continuousTaskEpoch;
    this.ensurePendingAgent('activity', CACHE_BOOK_ACTIVITY_CODE, CACHE_BOOK_ACTIVITY_INTENT);
    this.resolveWantAgent(CACHE_BOOK_ACTIVITY_INTENT)
      .then((agent: WantAgent | null): Promise<void> => {
        if (agent === null) {
          this.continuousTaskRequesting = false;
          Logger.warn('CacheBookServicePlatformHost: 长时任务缺少 wantAgent，跳过 DATA_TRANSFER 申请');
          return Promise.resolve();
        }
        const request: backgroundTaskManager.ContinuousTaskRequest =
          new backgroundTaskManager.ContinuousTaskRequest();
        request.backgroundTaskModes = [backgroundTaskManager.BackgroundTaskMode.MODE_DATA_TRANSFER];
        request.backgroundTaskSubmodes = [backgroundTaskManager.BackgroundTaskSubmode.SUBMODE_LIVE_VIEW_NOTIFICATION];
        request.wantAgent = agent;
        return backgroundTaskManager.startBackgroundRunning(this.context, request)
          .then((notification: backgroundTaskManager.ContinuousTaskNotification): void => {
            this.continuousTaskRequesting = false;
            const taskId: number = notification.continuousTaskId !== undefined
              ? notification.continuousTaskId : CACHE_BOOK_NOTIFICATION_ID_FALLBACK;
            if (epoch !== this.continuousTaskEpoch) {
              if (taskId >= 0) {
                backgroundTaskManager.stopBackgroundRunning(this.context, taskId)
                  .catch((error: Error): void => {
                    Logger.warn('CacheBookServicePlatformHost: 取消过期长时任务失败：' + error.message);
                  });
              }
              return;
            }
            this.continuousTaskActive = true;
            this.continuousTaskId = taskId;
            Logger.info('CacheBookServicePlatformHost: 已申请 DATA_TRANSFER 长时任务 id=' +
              taskId.toString() + ' notificationId=' + notification.notificationId.toString());
            if (this.lastNotificationSpec !== null) {
              this.updateTransferProgress(this.lastNotificationSpec);
            }
          })
          .catch((error: Error): void => {
            this.continuousTaskRequesting = false;
            Logger.warn('CacheBookServicePlatformHost: startBackgroundRunning 失败：' + error.message);
          });
      })
      .catch((error: Error): void => {
        this.continuousTaskRequesting = false;
        Logger.warn('CacheBookServicePlatformHost: 长时任务申请失败：' + error.message);
      });
  }

  private stopContinuousTask(): void {
    this.continuousTaskEpoch += 1;
    this.continuousTaskActive = false;
    this.continuousTaskRequesting = false;
    const taskId: number = this.continuousTaskId;
    this.continuousTaskId = CACHE_BOOK_NOTIFICATION_ID_FALLBACK;
    if (taskId >= 0) {
      // 只按 ID 停自己申请的 DATA_TRANSFER 长时任务；无 ID 重载会取消本 UIAbility 全部长时任务（含音频）。
      backgroundTaskManager.stopBackgroundRunning(this.context, taskId)
        .catch((error: Error): void => {
          Logger.warn('CacheBookServicePlatformHost: stopBackgroundRunning 失败：' + error.message);
        });
    }
  }

  private updateTransferProgress(spec: CacheBookNotificationSpec): void {
    if (!this.continuousTaskActive || this.continuousTaskId < 0) {
      return;
    }
    const title: string = spec.contentTitle.length > 0 ? spec.contentTitle : this.getString('offline_cache');
    const fileName: string = spec.contentText.length > 0 ? spec.contentText : title;
    const progressInfo: backgroundTaskManager.ProgressInfo = {
      title: title,
      fileName: fileName,
    };
    if (spec.progressMax > 0 && !spec.indeterminate) {
      const percent: number = Math.round(spec.progress * 100 / spec.progressMax);
      progressInfo.progressValue = percent < 0 ? 0 : (percent > 100 ? 100 : percent);
    }
    const data: backgroundTaskManager.DataTransferProgress = {
      continuousTaskId: this.continuousTaskId,
      progressInfo: progressInfo,
    };
    try {
      backgroundTaskManager.updateDataTransferProgress(this.context, data);
    } catch (error) {
      const reason: string = CacheBookServicePlatformHost.describeError(error as BusinessError);
      Logger.warn('CacheBookServicePlatformHost: updateDataTransferProgress 失败：' + reason);
    }
  }

  private static progressTextOf(spec: CacheBookNotificationSpec): string {
    if (spec.progressMax > 0) {
      return spec.progress.toString() + '/' + spec.progressMax.toString();
    }
    if (spec.indeterminate) {
      return '...';
    }
    return '';
  }

  private static parseAction(encoded: string): CacheBookActionDescriptor | null {
    const first: number = encoded.indexOf('|');
    if (first < 0) {
      return null;
    }
    const second: number = encoded.indexOf('|', first + 1);
    if (second < 0) {
      return null;
    }
    return new CacheBookActionDescriptor(encoded.substring(0, first),
      encoded.substring(first + 1, second), encoded.substring(second + 1));
  }

  private static requestCodeOf(key: string): number {
    let hash: number = 0;
    for (let i = 0; i < key.length; i++) {
      hash = (hash * 31 + key.charCodeAt(i)) & 0x7fffffff;
    }
    return hash;
  }

  private static describeError(error: BusinessError): string {
    if (error === undefined || error === null) {
      return '';
    }
    const code: number | undefined = error.code;
    const message: string | undefined = error.message;
    if (code !== undefined && message !== undefined) {
      return code.toString() + ' ' + message;
    }
    if (message !== undefined) {
      return message;
    }
    return String(error);
  }
}
