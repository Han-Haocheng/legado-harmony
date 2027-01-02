/**
 * 书源校验前台服务（逻辑面 1:1）。上游：app/src/main/java/io/legado/app/service/BookSourceCheckService.kt
 * （205 行），pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 对齐口径：start/stop 静态入口、CheckRequest、onCreate/onStartCommand/onDestroy、
 * startForegroundNotification、showFinishedNotification/stopWithoutResultNotification/releaseWakeLock 逐行对齐；
 * 通知文案键逐字取自上游 R.string（check_book_source/cancel/progress_show/service_starting/
 * book_source_check_completed/book_source_check_cancelled）。
 *
 * 平台边界（B 档替身，可证/失效范围见 docs/known-deviations.md「其余逻辑根批 M-5a」）：
 *  - Android Service/Lifecycle/NotificationCompat/PowerManager/PendingIntent/startForegroundServiceCompat
 *    → `BookSourceCheckServiceHost` 端口 + `BookSourceCheckServiceContext`（start/stop 的 Intent 投递面）；
 *    Android 服务基类（base/BaseService.kt，D-2 不移植）的 onCreate/onStartCommand 生命周期三行在本类内
 *    以 baseOnCreate/baseOnStartCommand/baseOnDestroy 等价保留；
 *  - R.string/R.drawable → 字符串资源名（宿主用 resourceManager.getStringByNameSync 解析）；
 *  - IntentAction.start/stop、NotificationId.BookSourceCheckService 值内联为常量（M-1 未合入 main，
 *    待改引 constant/IntentAction、constant/NotificationId）；
 *  - lifecycleScope.launch/Job → Promise + BookSourceCheckJob（active/cancel/settled）；
 *    取消在飞行中的校验只置 active=false，不中断底层 Promise；
 *  - gateway.state.collectLatest → BookSourceCheckGateway.subscribe（注册即回调当前快照）。
 */
import { AppConst } from '../constant/AppConst';
import { IntentData } from '../help/IntentData';
import { BookSourceCheckGateway, BookSourceCheckState } from '../domain/gateway/BookSourceCheckGateway';
import { StartBookSourceCheckUseCase } from '../domain/usecase/BookSourceCheckUseCases';

/** 上游 companion：EXTRA_REQUEST_KEY */
const EXTRA_REQUEST_KEY: string = 'bookSourceCheckRequestKey';
/** 上游 IntentAction.start / IntentAction.stop（constant/IntentAction.kt） */
const ACTION_START: string = 'start';
const ACTION_STOP: string = 'stop';
/** 上游 NotificationId.BookSourceCheckService = 107（constant/NotificationId.kt） */
const NOTIFICATION_ID_BOOK_SOURCE_CHECK: number = 107;
/** 上游 Service.START_NOT_STICKY / STOP_FOREGROUND_REMOVE / STOP_FOREGROUND_DETACH */
const START_NOT_STICKY: number = 2;
const STOP_FOREGROUND_REMOVE: number = 1;
const STOP_FOREGROUND_DETACH: number = 2;
/** 上游 NotificationCompat.VISIBILITY_PUBLIC */
const VISIBILITY_PUBLIC: number = 1;
/** 上游 R.drawable.ic_network_check / ic_stop_black_24dp（资源名） */
const ICON_NETWORK_CHECK: string = 'ic_network_check';
const ICON_STOP_BLACK: string = 'ic_stop_black_24dp';
/** 上游 wakelock tag "legado:BookSourceCheckService" */
const WAKE_LOCK_TAG: string = 'legado:BookSourceCheckService';
const WAKE_LOCK_PARTIAL: string = 'PARTIAL_WAKE_LOCK';

/** 上游 android.content.Intent（本服务只用到 action + String extra + RequestKey） */
export class BookSourceCheckIntent {
  action: string = '';
  private extras: Map<string, Object> = new Map<string, Object>();

  constructor(action: string = '') {
    this.action = action;
  }

  putExtra(key: string, value: Object): BookSourceCheckIntent {
    this.extras.set(key, value);
    return this;
  }

  getStringExtra(key: string): string | null {
    if (!this.extras.has(key)) {
      return null;
    }
    const value: Object = this.extras.get(key) as Object;
    return typeof value === 'string' ? value as string : null;
  }
}

/** start/stop(context) 的 Context 面：startForegroundServiceCompat / startService */
export interface BookSourceCheckServiceContext {
  startForegroundService(intent: BookSourceCheckIntent): void;
  startService(intent: BookSourceCheckIntent): void;
}

/** PendingIntent 的等价物（activityPendingIntent / servicePendingIntent 的返回） */
export interface BookSourceCheckPendingIntent {
  readonly kind: string;
  readonly code: string;
}

/** NotificationCompat.Builder 的等价物（宿主提供实现；字段语义与 Android Builder 同名） */
export interface BookSourceCheckNotificationBuilder {
  setSmallIcon(icon: string): BookSourceCheckNotificationBuilder;
  setContentTitle(title: string): BookSourceCheckNotificationBuilder;
  setContentText(text: string): BookSourceCheckNotificationBuilder;
  setContentIntent(intent: BookSourceCheckPendingIntent): BookSourceCheckNotificationBuilder;
  setOnlyAlertOnce(onlyAlertOnce: boolean): BookSourceCheckNotificationBuilder;
  setOngoing(ongoing: boolean): BookSourceCheckNotificationBuilder;
  setVisibility(visibility: number): BookSourceCheckNotificationBuilder;
  addAction(icon: string, title: string, intent: BookSourceCheckPendingIntent): BookSourceCheckNotificationBuilder;
  setProgress(max: number, progress: number, indeterminate: boolean): BookSourceCheckNotificationBuilder;
  clearActions(): BookSourceCheckNotificationBuilder;
  setAutoCancel(autoCancel: boolean): BookSourceCheckNotificationBuilder;
  build(): BookSourceCheckNotificationSpec;
}

/** NotificationCompat.Builder.build() 的快照 */
export class BookSourceCheckNotificationSpec {
  title: string = '';
  text: string = '';
  progressMax: number = 0;
  progress: number = 0;
  indeterminate: boolean = false;
  ongoing: boolean = false;
  onlyAlertOnce: boolean = false;
  autoCancel: boolean = false;
  visibility: number = 0;
  actions: string[] = [];
  contentIntent: BookSourceCheckPendingIntent | null = null;
  smallIcon: string = '';
}

/** 服务宿主端口（通知/前台/唤醒锁/资源串/PendingIntent/stopSelf） */
export interface BookSourceCheckServiceHost {
  newNotificationBuilder(channelId: string): BookSourceCheckNotificationBuilder;
  /** 上游 getString(R.string.<name>, *args)；args 支持 %s/%d 占位 */
  getString(resName: string, args?: Array<string | number>): string;
  notify(id: number, notification: BookSourceCheckNotificationSpec): void;
  cancel(id: number): void;
  startForeground(id: number, notification: BookSourceCheckNotificationSpec): void;
  stopForeground(flag: number): void;
  stopSelf(): void;
  acquireWakeLock(tag: string, level: string): void;
  releaseWakeLock(): void;
  isWakeLockHeld(): boolean;
  activityPendingIntent(code: string): BookSourceCheckPendingIntent;
  servicePendingIntent(action: string): BookSourceCheckPendingIntent;
}

/** 上游 private data class CheckRequest(ids: Set<String>, keyword: String) */
class CheckRequest {
  readonly ids: Set<string>;
  readonly keyword: string;

  constructor(ids: Set<string>, keyword: string) {
    this.ids = ids;
    this.keyword = keyword;
  }
}

/** 上游 lifecycleScope.launch 返回的 Job 的等价物 */
class BookSourceCheckJob {
  active: boolean = true;
  settled: Promise<void> | null = null;

  cancel(): void {
    this.active = false;
  }
}

export class BookSourceCheckService {
  private readonly gateway: BookSourceCheckGateway;
  private readonly startBookSourceCheck: StartBookSourceCheckUseCase;
  private readonly host: BookSourceCheckServiceHost;
  private checkJob: BookSourceCheckJob | null = null;
  private finishedNotificationShown: boolean = false;
  private wakeLockAcquired: boolean = false;
  private notificationBuilder: BookSourceCheckNotificationBuilder | null = null;
  private isForeground: boolean = false;

  constructor(gateway: BookSourceCheckGateway, startBookSourceCheck: StartBookSourceCheckUseCase,
    host: BookSourceCheckServiceHost) {
    this.gateway = gateway;
    this.startBookSourceCheck = startBookSourceCheck;
    this.host = host;
  }

  /** 上游 companion fun start(context, ids, keyword) */
  static start(context: BookSourceCheckServiceContext, ids: Set<string>, keyword: string): void {
    const requestKey: string = IntentData.putData(new CheckRequest(ids, keyword));
    const intent: BookSourceCheckIntent = new BookSourceCheckIntent(ACTION_START);
    intent.putExtra(EXTRA_REQUEST_KEY, requestKey);
    context.startForegroundService(intent);
  }

  /** 上游 companion fun stop(context) */
  static stop(context: BookSourceCheckServiceContext): void {
    context.startService(new BookSourceCheckIntent(ACTION_STOP));
  }

  private getNotificationBuilder(): BookSourceCheckNotificationBuilder {
    if (this.notificationBuilder === null) {
      const builder: BookSourceCheckNotificationBuilder =
        this.host.newNotificationBuilder(AppConst.channelIdBookSourceCheck);
      builder.setSmallIcon(ICON_NETWORK_CHECK)
        .setContentTitle(this.host.getString('check_book_source'))
        .setContentIntent(this.host.activityPendingIntent('bookSourceCheck'))
        .setOnlyAlertOnce(true)
        .setOngoing(true)
        .setVisibility(VISIBILITY_PUBLIC)
        .addAction(ICON_STOP_BLACK, this.host.getString('cancel'),
          this.host.servicePendingIntent(ACTION_STOP));
      this.notificationBuilder = builder;
    }
    return this.notificationBuilder;
  }

  /** 上游 base/BaseService.kt onCreate 的三行（D-2 平台基类）：super.onCreate 后起前台通知 */
  private baseOnCreate(): void {
    this.startForegroundNotification();
    this.isForeground = true;
  }

  /** 上游 base/BaseService.kt onStartCommand：非前台时补起前台通知 */
  private baseOnStartCommand(_intent: BookSourceCheckIntent | null, _flags: number, _startId: number): void {
    if (!this.isForeground) {
      this.startForegroundNotification();
      this.isForeground = true;
    }
  }

  private baseOnDestroy(): void {
    this.isForeground = false;
  }

  onCreate(): void {
    this.baseOnCreate();
    this.gateway.subscribe((state: BookSourceCheckState): void => {
      if (state.isRunning) {
        this.getNotificationBuilder()
          .setContentText(this.host.getString('progress_show',
            [state.currentSourceName, state.completed, state.total]))
          .setProgress(state.total, state.completed, false);
        this.host.notify(NOTIFICATION_ID_BOOK_SOURCE_CHECK, this.getNotificationBuilder().build());
      }
    });
  }

  onStartCommand(intent: BookSourceCheckIntent | null, flags: number, startId: number): number {
    this.baseOnStartCommand(intent, flags, startId);
    if (intent !== null) {
      if (intent.action === ACTION_START) {
        const request: CheckRequest | null = this.readRequest(intent);
        if (request === null) {
          this.stopWithoutResultNotification();
        } else if (!(this.checkJob !== null && this.checkJob.active)
          && !this.gateway.state.isRunning) {
          this.finishedNotificationShown = false;
          this.host.acquireWakeLock(WAKE_LOCK_TAG, WAKE_LOCK_PARTIAL);
          this.wakeLockAcquired = true;
          this.launchCheck(request);
        }
      } else if (intent.action === ACTION_STOP) {
        if (this.checkJob !== null && this.checkJob.active) {
          this.checkJob.cancel();
        } else {
          this.stopWithoutResultNotification();
        }
      }
    }
    return START_NOT_STICKY;
  }

  /** 上游 IntentData.get<CheckRequest>(intent.getStringExtra(EXTRA_REQUEST_KEY)) */
  private readRequest(intent: BookSourceCheckIntent): CheckRequest | null {
    const raw: Object | null = IntentData.get(intent.getStringExtra(EXTRA_REQUEST_KEY));
    return raw === null ? null : raw as CheckRequest;
  }

  private launchCheck(request: CheckRequest): void {
    const job: BookSourceCheckJob = new BookSourceCheckJob();
    this.checkJob = job;
    const run: () => Promise<void> = async (): Promise<void> => {
      try {
        await this.startBookSourceCheck.invoke(request.ids, request.keyword);
      } finally {
        this.showFinishedNotification();
        this.releaseWakeLock();
        this.host.stopForeground(STOP_FOREGROUND_DETACH);
        this.host.stopSelf();
        job.active = false;
      }
    };
    const settled: Promise<void> = run();
    job.settled = settled;
    // 上游异常会冒泡到 lifecycleScope；本端吞掉以避免未处理 Promise 拒绝（状态已在 finally 收尾）
    settled.catch((): void => {});
  }

  onDestroy(): void {
    this.releaseWakeLock();
    if (!this.finishedNotificationShown) {
      this.host.cancel(NOTIFICATION_ID_BOOK_SOURCE_CHECK);
    }
    this.baseOnDestroy();
  }

  startForegroundNotification(): void {
    this.getNotificationBuilder()
      .setContentText(this.host.getString('service_starting'))
      .setProgress(0, 0, true);
    this.host.startForeground(NOTIFICATION_ID_BOOK_SOURCE_CHECK, this.getNotificationBuilder().build());
  }

  private showFinishedNotification(): void {
    const state: BookSourceCheckState = this.gateway.state;
    let content: string;
    if (state.cancelledCount > 0) {
      content = this.host.getString('book_source_check_cancelled',
        [state.succeededCount, state.failedCount, state.cancelledCount]);
    } else {
      content = this.host.getString('book_source_check_completed',
        [state.succeededCount, state.failedCount]);
    }
    this.getNotificationBuilder()
      .clearActions()
      .setContentText(content)
      .setProgress(0, 0, false)
      .setOngoing(false)
      .setAutoCancel(true);
    this.host.notify(NOTIFICATION_ID_BOOK_SOURCE_CHECK, this.getNotificationBuilder().build());
    this.finishedNotificationShown = true;
  }

  private stopWithoutResultNotification(): void {
    this.host.stopForeground(STOP_FOREGROUND_REMOVE);
    this.host.cancel(NOTIFICATION_ID_BOOK_SOURCE_CHECK);
    this.host.stopSelf();
  }

  private releaseWakeLock(): void {
    if (this.wakeLockAcquired && this.host.isWakeLockHeld()) {
      this.host.releaseWakeLock();
    }
    this.wakeLockAcquired = false;
  }

  /** 平台异步等价物：宿主等待当前校验任务落定（上游协程 Job.join 的替身） */
  async whenCheckSettled(): Promise<void> {
    const job: BookSourceCheckJob | null = this.checkJob;
    if (job !== null && job.settled !== null) {
      await job.settled;
    }
  }
}
