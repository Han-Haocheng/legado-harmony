// 重放侧边界替身：CacheBookServiceHost / CacheBookServiceContext / CacheBookServiceDataPort
// （与 Kotlin 侧 android.app.Service、NotificationCompat、notificationManager、splitties appCtx、
//   LogUtils/AppLog、appDb 桩的记录文本逐字一致；字符串资源取自 __strings.ts）。
import { record } from './probe';
import { SERVICE_STRINGS } from './__strings';

function snapshotText(n: any): string {
  return 'channel=' + n.channelId +
    ',icon=' + n.smallIcon +
    ',title=' + n.contentTitle +
    ',text=' + n.contentText +
    ',progress=' + n.progress + '/' + n.progressMax + '/' + n.indeterminate +
    ',ongoing=' + n.ongoing +
    ',onlyAlertOnce=' + n.onlyAlertOnce +
    ',visibility=' + n.visibility +
    ',actions=' + (n.actions as string[]).join('|') +
    ',contentIntent=' + n.contentIntent;
}

class TestNotificationBuilder {
  private state: any = {
    channelId: '',
    smallIcon: '',
    contentTitle: '',
    contentText: '',
    progressMax: 0,
    progress: 0,
    indeterminate: false,
    ongoing: false,
    onlyAlertOnce: false,
    visibility: 0,
    actions: [] as string[],
    contentIntent: '',
  };

  constructor(channelId: string) {
    this.state.channelId = channelId;
  }

  setSmallIcon(icon: string): TestNotificationBuilder {
    this.state.smallIcon = icon;
    return this;
  }

  setOngoing(ongoing: boolean): TestNotificationBuilder {
    this.state.ongoing = ongoing;
    return this;
  }

  setOnlyAlertOnce(onlyAlertOnce: boolean): TestNotificationBuilder {
    this.state.onlyAlertOnce = onlyAlertOnce;
    return this;
  }

  setContentTitle(title: string): TestNotificationBuilder {
    this.state.contentTitle = title;
    return this;
  }

  setContentText(text: string): TestNotificationBuilder {
    this.state.contentText = text;
    return this;
  }

  setContentIntent(intent: any): TestNotificationBuilder {
    this.state.contentIntent = intent === null || intent === undefined ? '' : String(intent);
    return this;
  }

  addAction(icon: string, title: string, intent: any): TestNotificationBuilder {
    this.state.actions.push(icon + ':' + title + ':' + String(intent));
    return this;
  }

  setVisibility(visibility: number): TestNotificationBuilder {
    this.state.visibility = visibility;
    return this;
  }

  setProgress(max: number, progress: number, indeterminate: boolean): TestNotificationBuilder {
    this.state.progressMax = max;
    this.state.progress = progress;
    this.state.indeterminate = indeterminate;
    return this;
  }

  build(): any {
    return {
      channelId: this.state.channelId,
      smallIcon: this.state.smallIcon,
      contentTitle: this.state.contentTitle,
      contentText: this.state.contentText,
      progressMax: this.state.progressMax,
      progress: this.state.progress,
      indeterminate: this.state.indeterminate,
      ongoing: this.state.ongoing,
      onlyAlertOnce: this.state.onlyAlertOnce,
      visibility: this.state.visibility,
      actions: (this.state.actions as string[]).slice(),
      contentIntent: this.state.contentIntent,
    };
  }
}

export class TestHost {
  newNotificationBuilder(channelId: string): any {
    return new TestNotificationBuilder(channelId);
  }

  getString(resName: string): string {
    return SERVICE_STRINGS[resName] ?? ('#' + resName);
  }

  notify(id: number, notification: any): void {
    record('notify:' + id + '|' + snapshotText(notification));
  }

  startForeground(id: number, notification: any): void {
    record('service.startForeground:' + id + '|' + snapshotText(notification));
  }

  stopForeground(flag: number): void {
    record('stopForeground:' + flag);
  }

  stopSelf(): void {
    record('service.stopSelf');
  }

  activityPendingIntent(code: string): any {
    return {
      kind: 'activity',
      code: code,
      toString: (): string => 'activity:' + code,
    };
  }

  servicePendingIntent(action: string): any {
    return {
      kind: 'service',
      code: action,
      toString: (): string => 'service:' + action,
    };
  }

  runtimeMemory(): any {
    return { usedMb: 12, totalMb: 34, maxMb: 99 };
  }

  logError(message: string): void {
    record('log.e:' + message);
  }

  appLog(message: string): void {
    record('appLog:' + message.replace(/\n/g, '\\n'));
  }

  logDiagnostics(message: string): void {
    record('log.d:CacheBookDiagnostics:' + message.replace(/, heap=.*$/, ', heap=<runtime>'));
  }
}

export class TestContext {
  deliver: ((intent: any) => void) | null = null;
  throwError: boolean = false;

  startForegroundService(intent: any): void {
    record('ctx.startForegroundService:' + describeIntent(intent));
    if (this.throwError) {
      throw new Error('no service');
    }
    if (this.deliver !== null) {
      this.deliver(intent);
    }
  }
}

export function describeIntent(intent: any): string {
  let text: string = 'action=' + (intent.action !== undefined && intent.action !== null ? intent.action : 'null');
  const bookUrl: string | null = intent.getStringExtra('bookUrl');
  if (bookUrl !== null) {
    text += ';bookUrl=' + bookUrl;
  }
  const source: string | null = intent.getStringExtra('source');
  if (source !== null) {
    text += ';source=' + source;
  }
  const start: number = intent.getIntExtra('start', NaN);
  if (!Number.isNaN(start)) {
    text += ';start=' + start;
  }
  const end: number = intent.getIntExtra('end', NaN);
  if (!Number.isNaN(end)) {
    text += ';end=' + end;
  }
  const indices: number[] | null = intent.getIntArrayExtra('indices');
  if (indices !== null) {
    text += ';indices=[' + indices.join(',') + ']';
  }
  const removeRequestId: number = intent.getLongExtra('removeRequestId', NaN);
  if (!Number.isNaN(removeRequestId)) {
    text += ';removeRequestId=' + removeRequestId;
  }
  return text;
}

export function createTestDataPort(db: any): any {
  return {
    chapterCount: async (bookUrl: string): Promise<number> => db.chapterCounts.get(bookUrl) ?? 0,
    insertChapters: async (chapters: any[]): Promise<void> => {
      record('db.chapter.insert:' + chapters.map((c: any): string => c.bookUrl + '#' + c.index).join(';'));
    },
    updateBook: async (book: any): Promise<void> => {
      record('db.book.update:' + book.bookUrl + ':total=' + book.totalChapterNum);
    },
  };
}
