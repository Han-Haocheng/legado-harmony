/**
 * 书源调试（真实调试会话）。上游：ui/book/source/debug/BookSourceDebugScreen.kt（316 行）
 *   + BookSourceDebugContract.kt + BookSourceDebugViewModel.kt + model/Debug.kt。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 清空 / 开始-停止）   → 页内顶栏 Row
 *   FilterChip 目标（Search/Explore/Info/Toc/Content） → 分段文本按钮
 *   FilterChip 过滤（All/Messages/Sources/Errors）     → 分段文本按钮
 *   OutlinedTextField（查询/URL）                → TextInput
 *   LazyColumn 调试日志条目（kind / 时间 / 正文）      → List + ListItem
 *   状态栏（Running / Idle / Success / Failed）   → 顶部状态行
 *
 * 功能点清单：
 *   [x] 1. 开始调试：Debug.startDebugBook(scope, bookSource, key)，按目标拼 key 分派
 *          （搜索=关键字 / 发现=explore::url / 详情=url / 目录=++url / 正文=--url，
 *           与 Debug.startDebugBook 内部的前缀判定一一对应）
 *   [x] 2. 停止调试：session.cancel()（= Debug.cancelSession，非当前会话自动忽略）
 *   [x] 3. 清空：清本地条目并 Debug.reset() 重置会话缓冲；不影响正在跑的任务
 *   [x] 4. 条目列表：session.subscribe 收 DebugEvent 渲染（kind / 相对时间 / 正文）
 *   [x] 5. 状态：运行中 / 已结束（isTerminal(Error|Completed) 或 unsubscribe 后置位）
 *   [x] 6. 过滤：全部 / 消息 / 解析源负载(isSourcePayload) / 错误
 *   [x] 7. 调试目标书源解析（AppModule.bookSourceDao.getBookSource，取名称展示）
 *   [x] 8. 返回宿主（离开时停止会话，避免后台任务继续投递）
 *   [ ] 9. 日志条目详情浮层 / 示例请求：上游 ViewModel 的 ShowEntry/UseExample 未移植；
 *          本端把正文直接展开在行内（maxLines 6），不另做弹层
 *   [ ] 10. 调试状态机细分（Loading/Success/Failed/Cancelled）：Debug 侧只给 Running/终止，
 *          中间态由事件流体现，不臆造枚举
 *
 * 平台差异（C 类）：Debug 的取消是「代号失活」，不是真正中断 Promise；事件最多保留 400 条（环形）。
 */
import { AppModule } from '../../../../di/AppModule';
import { BookSource } from '../../../../data/entities/BookSource';
import { CoroutineScope } from '../../../../model/webBook/WebBook';
import { Debug, DebugEvent, DebugEventKind, DebugSession } from '../../../../model/Debug';
import { HosColors, HosRadius, HosSizes, HosType } from '../../../theme/HosTokens';
import { Logger } from '../../../../utils/AppLog';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const TARGETS: string[] = ['搜索', '发现', '详情', '目录', '正文'];
const FILTERS: string[] = ['全部', '消息', '书源', '错误'];
const MAX_ROWS: number = 400;

@Component
export struct BookSourceDebugScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};

  @State private query: string = '';
  @State private targetIndex: number = 0;
  @State private filterIndex: number = 0;
  @State private events: DebugEvent[] = [];
  @State private running: boolean = false;
  @State private ended: boolean = false;
  @State private sourceName: string = '';

  private session: DebugSession | null = null;
  private unsubscribeFn: (() => void) | null = null;
  private scope: CoroutineScope | null = null;
  private active: boolean = true;

  aboutToAppear(): void {
    this.scope = new CoroutineScope('bookSourceDebug');
    this.loadSource();
  }

  aboutToDisappear(): void {
    this.active = false;
    this.stop();
  }


  private async loadSource(): Promise<void> {
    if (this.sourceUrl.length === 0) {
      return;
    }
    try {
      const source: BookSource | null = await AppModule.bookSourceDao.getBookSource(this.sourceUrl);
      if (source !== null) {
        this.sourceName = source.bookSourceName ?? '';
      }
    } catch (error) {
      Logger.warn('BookSourceDebugScreen.loadSource failed: ' + (error as Error).message);
    }
  }

  /** 目标 → key 前缀（Debug.startDebugBook 内部按 absUrl / "::" / "++" / "--" 分派） */
  private keyOf(): string {
    const value: string = this.query.trim();
    if (this.targetIndex === 1) {
      return 'explore::' + value;
    }
    if (this.targetIndex === 2) {
      return value;
    }
    if (this.targetIndex === 3) {
      return '++' + value;
    }
    if (this.targetIndex === 4) {
      return '--' + value;
    }
    return value;
  }

  private async start(): Promise<void> {
    if (this.running) {
      AppToast.show('已在调试中，先停止');
      return;
    }
    if (this.sourceUrl.length === 0) {
      AppToast.show('没有调试目标书源');
      return;
    }
    if (this.query.trim().length === 0) {
      AppToast.show('先填查询关键字或 URL');
      return;
    }
    const scope: CoroutineScope | null = this.scope;
    if (scope === null) {
      return;
    }
    try {
      const source: BookSource | null = await AppModule.bookSourceDao.getBookSource(this.sourceUrl);
      if (source === null) {
        AppToast.show('找不到书源：' + this.sourceUrl);
        return;
      }
      this.events = [];
      this.ended = false;
      // startDebugBook 在返回 Session 之前就先写了「⇒开始…」这条日志：记下缓冲起点，
      // 订阅完成后把这几条补进列表，否则首行永远看不到。
      const beforeCount: number = Debug.eventsSnapshot().length;
      const session: DebugSession = Debug.startDebugBook(scope, source, this.keyOf());
      this.session = session;
      this.unsubscribeFn = session.subscribe((event: DebugEvent): void => {
        this.onEvent(event);
      });
      this.running = true;
      const snapshot: DebugEvent[] = Debug.eventsSnapshot();
      if (snapshot.length > beforeCount) {
        this.events = snapshot.slice(beforeCount);
      }
    } catch (error) {
      this.running = false;
      const message: string = (error as Error).message;
      Logger.error('BookSourceDebugScreen.start failed: ' + message);
      AppToast.show('开始调试失败：' + message);
    }
  }

  private onEvent(event: DebugEvent): void {
    if (!this.active) {
      return;
    }
    const next: DebugEvent[] = this.events.concat([event]);
    this.events = next.length > MAX_ROWS ? next.slice(next.length - MAX_ROWS) : next;
    if (DebugEventKind.isTerminal(event.kind)) {
      this.running = false;
      this.ended = true;
    }
  }

  private stop(): void {
    const session: DebugSession | null = this.session;
    if (this.unsubscribeFn !== null) {
      this.unsubscribeFn();
      this.unsubscribeFn = null;
    }
    if (session !== null) {
      session.cancel();
      this.session = null;
    }
    if (this.running) {
      this.running = false;
      this.ended = true;
    }
  }

  private clear(): void {
    this.events = [];
    Debug.reset();
    AppToast.show('已清空本页日志');
  }

  private filtered(): DebugEvent[] {
    if (this.filterIndex === 0) {
      return this.events;
    }
    return this.events.filter((event: DebugEvent): boolean => {
      if (this.filterIndex === 1) {
        return event.kind === DebugEventKind.Message;
      }
      if (this.filterIndex === 2) {
        return DebugEventKind.isSourcePayload(event.kind);
      }
      return event.kind === DebugEventKind.Error;
    });
  }

  private statusText(): string {
    if (this.running) {
      return '运行中';
    }
    return this.ended ? '已结束' : '未开始';
  }

  private kindText(kind: string): string {
    if (kind === DebugEventKind.Error) {
      return '错误';
    }
    if (kind === DebugEventKind.Completed) {
      return '完成';
    }
    if (kind === DebugEventKind.SearchSource) {
      return '搜索';
    }
    if (kind === DebugEventKind.InfoSource) {
      return '详情';
    }
    if (kind === DebugEventKind.TocSource) {
      return '目录';
    }
    if (kind === DebugEventKind.ContentSource) {
      return '正文';
    }
    return '消息';
  }

  private elapsedText(event: DebugEvent): string {
    const total: number = event.elapsedMillis < 0 ? 0 : event.elapsedMillis;
    const seconds: number = Math.floor(total / 1000);
    const millis: number = total % 1000;
    return seconds.toString() + '.' + (millis < 100 ? '0' : '') + millis.toString() + 's';
  }

  @Builder
  chip(label: string, activeChip: boolean, onTap: () => void) {
    Text(label)
      .fontSize(HosType.body3)
      .fontColor(activeChip ? KitTheme.scheme(this.kitRevision).onPrimary : KitTheme.scheme(this.kitRevision).onSurface)
      .backgroundColor(activeChip ? KitTheme.scheme(this.kitRevision).primary : HosColors.componentNormal)
      .borderRadius(HosRadius.smallButton)
      .constraintSize({ minHeight: HosSizes.smallButton })
      .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
      .margin({ right: KitTheme.spacing.sm, top: KitTheme.spacing.xs })
      .textAlign(TextAlign.Center)
      .onClick(() => {
        onTap();
      })
  }

  @Builder
  logRow(event: DebugEvent) {
    Row() {
      Text(this.kindText(event.kind))
        .fontSize(HosType.caption)
        .fontColor(event.kind === DebugEventKind.Error ? HosColors.warning : KitTheme.scheme(this.kitRevision).primary)
        .width(48)
        .textAlign(TextAlign.Start)
      Column() {
        Text(event.message)
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .maxLines(6)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.elapsedText(event))
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
          .width('100%')
          .margin({ top: KitTheme.spacing.xs })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.sm })
          .onClick(() => {
            this.onBack();
          })
        Text('书源调试')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('清空')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.lg })
          .onClick(() => {
            this.clear();
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      Column() {
        Row() {
          Text(this.sourceName.length > 0 ? this.sourceName : this.sourceUrl)
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.statusText())
            .fontSize(HosType.caption)
            .fontColor(this.running ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).outline)
        }
        .width('100%')

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(TARGETS, (label: string, index: number) => {
            this.chip(label, index === this.targetIndex, () => {
              this.targetIndex = index;
            })
          }, (label: string) => 'target-' + label)
        }
        .width('100%')
        .margin({ top: KitTheme.spacing.sm })

        TextInput({ text: this.query, placeholder: '关键字 / 详情 URL / 目录 URL / 正文 URL' })  // 仅用户输入，无程序回写
          .height(HosSizes.mediumButton)
          .fontSize(HosType.body2)
          .margin({ top: KitTheme.spacing.sm })
          .backgroundColor(HosColors.textFieldBackground)
          .borderRadius(HosRadius.textField)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          .onChange((value: string) => {
            this.query = value;
          })

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(FILTERS, (label: string, index: number) => {
            this.chip(label, index === this.filterIndex, () => {
              this.filterIndex = index;
            })
          }, (label: string) => 'filter-' + label)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm })
      .alignItems(HorizontalAlign.Start)

      if (this.filtered().length === 0) {
        Column() {
          Text(this.running ? '等待调试事件…' : '暂无日志')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          Text(this.running
            ? '会话已建立，解析过程中的每条日志会实时出现在这里。'
            : '点底部「开始调试」：搜索填关键字；发现/详情填 URL；目录/正文填对应页 URL（自动加前缀）。')
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .textAlign(TextAlign.Center)
            .margin({ top: KitTheme.spacing.sm })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg })
      } else {
        List({ space: KitTheme.spacing.xs }) {
          ForEach(this.filtered(), (event: DebugEvent) => {
            ListItem() {
              this.logRow(event)
            }
          }, (event: DebugEvent) => event.timestamp.toString() + '-' + event.kind + '-' + event.message.length.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
      }

      Row() {
        Text(this.running ? '调试中…' : '开始调试')
          .fontSize(HosType.body2)
          .fontColor(this.running ? KitTheme.scheme(this.kitRevision).outline : KitTheme.scheme(this.kitRevision).onPrimary)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg })
          .backgroundColor(this.running ? HosColors.componentNormal : KitTheme.scheme(this.kitRevision).primary)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.start();
          })
        Text('停止')
          .fontSize(HosType.body2)
          .fontColor(this.running ? KitTheme.scheme(this.kitRevision).onSurface : KitTheme.scheme(this.kitRevision).outline)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg })
          .margin({ left: KitTheme.spacing.sm })
          .backgroundColor(HosColors.componentNormal)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.stop();
            AppToast.show('已停止');
          })
        Blank()
        Text('条目 ' + this.filtered().length.toString())
          .fontSize(HosType.caption)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
      }
      .width('100%')
      .padding(KitTheme.spacing.md)
      .border({ width: { top: 1 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
  }
}