import { ReadTheme } from '../common/Constants';
import { BookMarking } from '../data/entities/BookMarking';
import { BookMarkingCodec } from '../data/BookMarkingCodec';
import { AppTheme, ThemeColors } from './Theme';
import { ThemeTokens } from '../ui/theme/ThemeTokens';

/** 删除按钮危险色，与书签、替换净化面板保持一致 */
const WARN_COLOR: string = ThemeTokens.tokens().colors.warning;
/** 顶部标题行高度 */
const HEADER_HEIGHT: number = 52;
/** 单行卡片高度估算：章节名 + 时间 + 摘录 2 行 + 笔记 2 行 + 上下内边距 + 行间距 */
const ROW_HEIGHT: number = 118;
/** 列表最高高度：超出后改为内部滚动，面板不再继续长高（460 - 标题行 52 - 上内边距 8） */
const LIST_MAX_HEIGHT: number = 392;
/** 空状态高度 */
const EMPTY_HEIGHT: number = 120;

/**
 * 划线笔记半模态面板：标题行 + 划线列表 + 空状态。
 * 划线数组与持久化都由父组件负责，本组件只渲染并回调 onJump / onDelete / onAdd，
 * 不接触任何 data/ 或 service/ 实现。
 */
@Component
export struct MarkingSheet {
  @Prop markings: BookMarking[];
  /** 跟随阅读主题，避免深色阅读下出现浅色面板 */
  @Prop theme: number = ReadTheme.LIGHT;
  // 回调给默认值：ArkTS 结构体成员必须初始化，父组件传参会覆盖
  onJump: (marking: BookMarking) => void = () => {};
  onDelete: (marking: BookMarking) => void = () => {};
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
  private chapterLabel(marking: BookMarking): string {
    if (marking.chapterName.length > 0) {
      return marking.chapterName;
    }
    const index: number = marking.chapterIndex === null ? 0 : marking.chapterIndex;
    return '第 ' + (index + 1).toString() + ' 章';
  }

  /** 笔记正文：content 优先，note 兜底（与上游同名字段的旧数据） */
  /** 摘录正文：上游存在 anchorJson.selectedText 里（1.0 的 bookText 列已随迁移并入锚点） */
  private excerptText(marking: BookMarking): string {
    return BookMarkingCodec.anchorText(marking);
  }

  private noteText(marking: BookMarking): string {
    if (marking.note.length > 0) {
      return marking.note;
    }
    return marking.note;
  }

  /**
   * 行 key 带上参与渲染的字段：父组件换新数组后该行才会重建，
   * 否则复用旧行，章节名、摘录和笔记会停在旧内容。
   */
  private rowKey(marking: BookMarking): string {
    return marking.createdAt.toString() + '|' + marking.chapterName + '|' + BookMarkingCodec.anchorText(marking) + '|'
      + this.noteText(marking);
  }

  /** 列表高度随条数自适应，超过上限交给内部滚动 */
  private listHeight(): number {
    const fit: number = this.markings.length * ROW_HEIGHT;
    return fit < LIST_MAX_HEIGHT ? fit : LIST_MAX_HEIGHT;
  }

  /** 行无障碍描述：章节、时间、摘录、笔记与可执行动作 */
  private rowA11y(marking: BookMarking): string {
    const text: string = BookMarkingCodec.anchorText(marking);
    const excerpt: string = text.length > 0 ? '，摘录 ' + text : '，无摘录';
    const note: string = this.noteText(marking).length > 0 ? '，笔记 ' + this.noteText(marking) : '，无笔记';
    return this.chapterLabel(marking) + '，' + this.formatTime(marking.createdAt) + excerpt + note
      + '，点击跳转，长按删除';
  }

  /** 删除不可撤销，先二次确认；与书签删除保持同一套弹窗写法 */
  private confirmDelete(marking: BookMarking): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除划线',
      message: '确定删除「' + this.chapterLabel(marking) + '」的划线吗？',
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
          this.onDelete(marking);
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  @Builder
  topBar() {
    Row() {
      Text('划线笔记')
        .layoutWeight(1)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .accessibilityText('划线笔记')

      Text('划线本章')
        .fontSize(14)
        .fontColor(this.colors().accent)
        .padding({ left: 12, right: 4, top: 6, bottom: 6 })
        .accessibilityText('划线本章')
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
  markingRow(marking: BookMarking) {
    Column() {
      Row() {
        Text(this.chapterLabel(marking))
          .layoutWeight(1)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.formatTime(marking.createdAt))
          .fontSize(11)
          .fontColor(this.colors().subText)
          .margin({ left: 8 })
      }
      .width('100%')

      Text(this.excerptText(marking))
        .width('100%')
        .fontSize(13)
        .fontColor(this.excerptText(marking).length > 0 ? this.colors().text : this.colors().subText)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 4 })

      if (this.noteText(marking).length > 0) {
        Text('笔记：' + this.noteText(marking))
          .width('100%')
          .fontSize(12)
          .fontColor(this.colors().text)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 4 })
      } else {
        Text('（无笔记）')
          .width('100%')
          .fontSize(12)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .margin({ top: 4 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 14, right: 12, top: 12, bottom: 12 })
    .backgroundColor(this.colors().background)
    .borderRadius(10)
    .accessibilityText(this.rowA11y(marking))
    .onClick(() => {
      this.onJump(marking);
    })
    .gesture(
      LongPressGesture()
        .onAction(() => {
          this.confirmDelete(marking);
        })
    )
  }

  build() {
    Column() {
      this.topBar()

      if (this.markings.length === 0) {
        Column() {
          Text('还没有划线，点右上角划线本章')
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
          ForEach(this.markings, (marking: BookMarking) => {
            ListItem() {
              this.markingRow(marking)
            }
            .margin({ bottom: 8 })
          }, (marking: BookMarking) => this.rowKey(marking))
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
