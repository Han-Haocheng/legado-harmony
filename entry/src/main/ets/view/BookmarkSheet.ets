import { ReadTheme } from '../common/Constants';
import { Bookmark } from '../data/entities/Bookmark';
import { AppTheme, ThemeColors } from './Theme';
import { ThemeTokens } from '../ui/theme/ThemeTokens';

/** 删除按钮危险色，与替换净化规则页保持一致 */
const WARN_COLOR: string = ThemeTokens.tokens().colors.warning;
/** 顶部标题行高度 */
const HEADER_HEIGHT: number = 52;
/** 单行卡片高度估算：章节名 + 时间 + 摘录 + 上下内边距 + 行间距 */
const ROW_HEIGHT: number = 80;
/** 列表最高高度：超出后改为内部滚动，面板不再继续长高 */
const LIST_MAX_HEIGHT: number = 336;
/** 空状态高度 */
const EMPTY_HEIGHT: number = 120;

/**
 * 书签半模态面板：标题行 + 书签列表 + 空状态。
 * 书签数组与持久化都由父组件负责，本组件只渲染并回调 onJump / onDelete / onAdd，
 * 不接触任何 data/ 或 service/ 实现。
 */
@Component
export struct BookmarkSheet {
  @Prop bookmarks: Bookmark[];
  /** 跟随阅读主题，避免深色阅读下出现浅色面板 */
  @Prop theme: number = ReadTheme.LIGHT;
  // 回调给默认值：ArkTS 结构体成员必须初始化，父组件传参会覆盖
  onJump: (bm: Bookmark) => void = () => {};
  onDelete: (bm: Bookmark) => void = () => {};
  onAdd: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  /** 两位数补零 */
  private pad2(value: number): string {
    return value < 10 ? '0' + value.toString() : value.toString();
  }

  /** 毫秒时间戳格式化为 yyyy-MM-dd HH:mm，自己算，不依赖第三方库 */
  private formatTime(time: number): string {
    const date: Date = new Date(time);
    const day: string = date.getFullYear().toString() + '-' + this.pad2(date.getMonth() + 1) + '-'
      + this.pad2(date.getDate());
    return day + ' ' + this.pad2(date.getHours()) + ':' + this.pad2(date.getMinutes());
  }

  /** 章节名；为空时退回「第 N 章」，N 从 1 计（chapterIndex 从 0 计） */
  private chapterLabel(bm: Bookmark): string {
    if (bm.chapterName.length > 0) {
      return bm.chapterName;
    }
    return '第 ' + (bm.chapterIndex + 1).toString() + ' 章';
  }

  /**
   * 行 key 带上参与渲染的字段：父组件换新数组后该行才会重建，
   * 否则复用旧行，章节名和摘录会停在旧内容。
   */
  private rowKey(bm: Bookmark): string {
    return bm.time.toString() + '|' + bm.chapterName + '|' + bm.content;
  }

  /** 列表高度随条数自适应，超过上限交给内部滚动 */
  private listHeight(): number {
    const fit: number = this.bookmarks.length * ROW_HEIGHT;
    return fit < LIST_MAX_HEIGHT ? fit : LIST_MAX_HEIGHT;
  }

  /** 行无障碍描述：章节、时间、摘录与可执行动作 */
  private rowA11y(bm: Bookmark): string {
    const excerpt: string = bm.content.length > 0 ? '，摘录 ' + bm.content : '，无摘录';
    return this.chapterLabel(bm) + '，' + this.formatTime(bm.time) + excerpt + '，点击跳转，长按删除';
  }

  /** 删除不可撤销，先二次确认；与替换规则删除保持同一套弹窗写法 */
  private confirmDelete(bm: Bookmark): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除书签',
      message: '确定删除「' + this.chapterLabel(bm) + '」的书签吗？',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: WARN_COLOR,
        action: () => {
          this.onDelete(bm);
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  @Builder
  topBar() {
    Row() {
      Text('书签')
        .layoutWeight(1)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .accessibilityText('书签')

      Text('添加书签')
        .fontSize(14)
        .fontColor(this.colors().accent)
        .padding({ left: 12, right: 4, top: 6, bottom: 6 })
        .accessibilityText('添加书签')
        .onClick(() => {
          this.onAdd();
        })
    }
    .width('100%')
    .height(HEADER_HEIGHT)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  bookmarkRow(bm: Bookmark) {
    Column() {
      Row() {
        Text(this.chapterLabel(bm))
          .layoutWeight(1)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.formatTime(bm.time))
          .fontSize(11)
          .fontColor(this.colors().subText)
          .margin({ left: 8 })
      }
      .width('100%')

      Text(bm.content.length > 0 ? bm.content : '（无摘录）')
        .width('100%')
        .fontSize(12)
        .fontColor(this.colors().subText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .backgroundColor(this.colors().background)
    .borderRadius(10)
    .accessibilityText(this.rowA11y(bm))
    .onClick(() => {
      this.onJump(bm);
    })
    .gesture(
      LongPressGesture()
        .onAction(() => {
          this.confirmDelete(bm);
        })
    )
  }

  build() {
    Column() {
      this.topBar()

      if (this.bookmarks.length === 0) {
        Column() {
          Text('还没有书签，点右上角添加')
            .fontSize(14)
            .fontColor(this.colors().subText)
            .textAlign(TextAlign.Center)
            .padding(24)
        }
        .width('100%')
        .height(EMPTY_HEIGHT)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.bookmarks, (bm: Bookmark) => {
            ListItem() {
              this.bookmarkRow(bm)
            }
            .margin({ bottom: 8 })
          }, (bm: Bookmark) => this.rowKey(bm))
        }
        .width('100%')
        .height(this.listHeight())
        .padding({ left: 16, right: 16, top: 8 })
        .scrollBar(BarState.Off)
      }
    }
    // 高度由标题行 + 列表（或空状态）撑开，不占满整屏，交给半模态面板裁切
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.colors().surface)
  }
}
