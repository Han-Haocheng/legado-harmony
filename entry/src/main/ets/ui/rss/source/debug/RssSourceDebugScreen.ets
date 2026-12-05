/**
 * RSS 源调试（真实调试会话）。上游：ui/rss/source/debug/RssSourceDebugScreen.kt（193 行）
 *   + RssSourceDebugContract.kt + RssSourceDebugViewModel.kt + model/Debug.kt。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 清空）      → 页内顶栏 Row
 *   源 URL / 名称 + 状态行              → Text 行
 *   OutlinedTextField（解析 key）       → TextInput
 *   LazyColumn 调试日志条目             → List + ListItem（kind / 时间 / 正文）
 *   BottomBar（列表页解析 / 按 key 解析 / 停止） → 底部操作条
 *
 * 功能点清单：
 *   [x] 1. 列表页调试：Debug.startDebugRss(scope, rssSource)（整页解析，取第一个分类）
 *   [x] 2. 按 key 调试：Debug.startDebugRssWithKey(scope, rssSource, key)（分类 URL / @js 规则）
 *   [x] 3. 停止：session.cancel()
 *   [x] 4. 清空：清本地条目并 Debug.reset()
 *   [x] 5. 条目列表：session.subscribe 收 DebugEvent 渲染
 *   [x] 6. 状态：运行中 / 已结束（isTerminal 或停止）
 *   [x] 7. 源解析：AppModule.rssSources.getByKey(sourceUrl)（名称/URL 展示）
 *   [x] 8. 返回宿主（离开时停止会话）
 *   [ ] 9. 过滤（上游 Contract 无过滤枚举）：本端只按全部渲染，不臆造过滤项
 *   [ ] 10. 条目详情浮层：上游 ShowEntry 未移植，正文直接行内展开
 *
 * 日志投递前提：model/rss/RssDebug.log 已转投 Debug.log（本次改动），否则 RSS 侧事件到不了本页缓冲。
 * 平台差异（C 类）：取消是「代号失活」；事件最多保留 400 条。
 */
import { AppModule } from '../../../../di/AppModule';
import { RssSource } from '../../../../data/entities/RssSource';
import { CoroutineScope } from '../../../../model/webBook/WebBook';
import { Debug, DebugEvent, DebugEventKind, DebugSession } from '../../../../model/Debug';
import { HosColors, HosRadius, HosSizes, HosType } from '../../../theme/HosTokens';
import { Logger } from '../../../../utils/AppLog';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const MAX_ROWS: number = 400;

@Component
export struct RssSourceDebugScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};

  @State private sourceKey: string = '';
  @State private events: DebugEvent[] = [];
  @State private running: boolean = false;
  @State private ended: boolean = false;
  @State private sourceName: string = '';

  private session: DebugSession | null = null;
  private unsubscribeFn: (() => void) | null = null;
  private scope: CoroutineScope | null = null;
  private active: boolean = true;

  aboutToAppear(): void {
    this.scope = new CoroutineScope('rssSourceDebug');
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
      const source: RssSource | null = await AppModule.rssSources.getByKey(this.sourceUrl);
      if (source !== null) {
        this.sourceName = source.sourceName;
      }
    } catch (error) {
      Logger.warn('RssSourceDebugScreen.loadSource failed: ' + (error as Error).message);
    }
  }

  private async resolveSource(): Promise<RssSource | null> {
    if (this.sourceUrl.length === 0) {
      AppToast.show('没有调试目标 RSS 源');
      return null;
    }
    const source: RssSource | null = await AppModule.rssSources.getByKey(this.sourceUrl);
    if (source === null) {
      AppToast.show('找不到 RSS 源：' + this.sourceUrl);
      return null;
    }
    return source;
  }

  private bind(session: DebugSession): void {
    this.session = session;
    this.unsubscribeFn = session.subscribe((event: DebugEvent): void => {
      this.onEvent(event);
    });
    this.running = true;
  }

  private async startList(): Promise<void> {
    if (this.running) {
      AppToast.show('已在调试中，先停止');
      return;
    }
    const scope: CoroutineScope | null = this.scope;
    if (scope === null) {
      return;
    }
    try {
      const source: RssSource | null = await this.resolveSource();
      if (source === null) {
        return;
      }
      this.events = [];
      this.ended = false;
      const beforeCount: number = Debug.eventsSnapshot().length;
      this.bind(Debug.startDebugRss(scope, source));
      this.seed(beforeCount);
    } catch (error) {
      this.running = false;
      const message: string = (error as Error).message;
      Logger.error('RssSourceDebugScreen.startList failed: ' + message);
      AppToast.show('开始调试失败：' + message);
    }
  }

  private async startWithKey(): Promise<void> {
    if (this.running) {
      AppToast.show('已在调试中，先停止');
      return;
    }
    if (this.sourceKey.trim().length === 0) {
      AppToast.show('先填分类 URL 或 @js 规则');
      return;
    }
    const scope: CoroutineScope | null = this.scope;
    if (scope === null) {
      return;
    }
    try {
      const source: RssSource | null = await this.resolveSource();
      if (source === null) {
        return;
      }
      this.events = [];
      this.ended = false;
      const beforeCount: number = Debug.eventsSnapshot().length;
      this.bind(Debug.startDebugRssWithKey(scope, source, this.sourceKey.trim()));
      this.seed(beforeCount);
    } catch (error) {
      this.running = false;
      const message: string = (error as Error).message;
      Logger.error('RssSourceDebugScreen.startWithKey failed: ' + message);
      AppToast.show('开始调试失败：' + message);
    }
  }

  /** startDebug* 在返回 Session 前已写入首条日志，订阅后补进列表 */
  private seed(beforeCount: number): void {
    const snapshot: DebugEvent[] = Debug.eventsSnapshot();
    if (snapshot.length > beforeCount) {
      this.events = snapshot.slice(beforeCount);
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
    if (DebugEventKind.isSourcePayload(kind)) {
      return '负载';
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
  logRow(event: DebugEvent) {
    Row() {
      Text(this.kindText(event.kind))
        .fontSize(HosType.caption)
        .fontColor(event.kind === DebugEventKind.Error ? HosColors.warning : KitTheme.scheme(this.kitRevision).primary)
        .width(48)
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
        Text('RSS 源调试')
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

        TextInput({ text: this.sourceKey, placeholder: '分类 URL 或 @js 规则（按 key 解析用）' })  // 仅用户输入，无程序回写
          .height(HosSizes.mediumButton)
          .fontSize(HosType.body2)
          .margin({ top: KitTheme.spacing.sm })
          .backgroundColor(HosColors.textFieldBackground)
          .borderRadius(HosRadius.textField)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          .onChange((value: string) => {
            this.sourceKey = value;
          })
      }
      .width('100%')
      .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm })
      .alignItems(HorizontalAlign.Start)

      if (this.events.length === 0) {
        Column() {
          Text(this.running ? '等待调试事件…' : '暂无日志')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          Text(this.running
            ? '会话已建立，XPath/JSON 解析各步骤的日志会实时出现在这里。'
            : '「列表页解析」按源规则第一个分类整页取；「按 key 解析」用于验证某个分类 URL 或 @js 规则。')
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
          ForEach(this.events, (event: DebugEvent) => {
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
        Text('列表页解析')
          .fontSize(HosType.body3)
          .fontColor(this.running ? KitTheme.scheme(this.kitRevision).outline : KitTheme.scheme(this.kitRevision).onPrimary)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          .backgroundColor(this.running ? HosColors.componentNormal : KitTheme.scheme(this.kitRevision).primary)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.startList();
          })
        Text('按 key 解析')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          .margin({ left: KitTheme.spacing.sm })
          .backgroundColor(HosColors.componentNormal)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.startWithKey();
          })
        Text('停止')
          .fontSize(HosType.body3)
          .fontColor(this.running ? KitTheme.scheme(this.kitRevision).onSurface : KitTheme.scheme(this.kitRevision).outline)
          .height(HosSizes.mediumButton)
          .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.md })
          .margin({ left: KitTheme.spacing.sm })
          .onClick(() => {
            this.stop();
            AppToast.show('已停止');
          })
        Blank()
        Text('条目 ' + this.events.length.toString())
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
