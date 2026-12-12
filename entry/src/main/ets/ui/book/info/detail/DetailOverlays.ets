import { BookInfoIntent, BookInfoIntentKind, BookInfoMenuAction, BookInfoUiState } from '../BookInfoContract';
import { HosSpacing } from '../../../theme/HosTokens';
import { DetailTheme } from './theme/detailTheme';

/**
 * 详情页菜单项键序（本屏唯一出口）。值 = 上游 BookInfoContract.kt:575-592 books 菜单键逐字对齐，
 * 动作位经 onIntent(BookInfoIntent.menu(BookInfoMenuAction.*)) 上抛屏 dispatch（控制面不动）。
 * 上游书籍知识入口（setIntentFactory(OpenKnowledgeList)）经 OPEN_KNOWLEDGE 同面导出。
 */
export class DetailMenuKeys {
  static readonly EDIT: string = 'edit_book_info';
  static readonly REFRESH: string = 'refresh_toc';
  static readonly CHANGE_SOURCE: string = 'change_book_source';
  static readonly SHARE: string = 'share_book';
  static readonly COPY_BOOK_URL: string = 'copy_book_url';
  static readonly COPY_TOC_URL: string = 'copy_toc_url';
  static readonly CLEAR_CACHE: string = 'clear_chapter_cache';
  static readonly LOGIN: string = 'login_source';
  static readonly TOGGLE_CAN_UPDATE: string = 'toggle_can_update';
  static readonly TOGGLE_READ_RECORD: string = 'toggle_read_record';
  static readonly TOGGLE_DELETE_ALERT: string = 'toggle_delete_alert';
  static readonly TOP: string = 'top_book';
  static readonly READ_RECORD: string = 'read_record';
  static readonly KNOWLEDGE: string = 'book_knowledge';
  static readonly ALL: string[] = [
    DetailMenuKeys.EDIT, DetailMenuKeys.REFRESH, DetailMenuKeys.CHANGE_SOURCE, DetailMenuKeys.SHARE,
    DetailMenuKeys.COPY_BOOK_URL, DetailMenuKeys.COPY_TOC_URL, DetailMenuKeys.CLEAR_CACHE, DetailMenuKeys.LOGIN,
    DetailMenuKeys.TOGGLE_CAN_UPDATE, DetailMenuKeys.TOGGLE_READ_RECORD, DetailMenuKeys.TOGGLE_DELETE_ALERT,
    DetailMenuKeys.TOP, DetailMenuKeys.READ_RECORD, DetailMenuKeys.KNOWLEDGE
  ];
}

/** DetailMenuKeys → 上游 BookInfoMenuAction 的动作位（键序一一对应） */
export function detailMenuActionOf(key: string): BookInfoMenuAction | null {
  switch (key) {
    case DetailMenuKeys.EDIT:
      return BookInfoMenuAction.EDIT;
    case DetailMenuKeys.REFRESH:
      return BookInfoMenuAction.REFRESH;
    case DetailMenuKeys.CHANGE_SOURCE:
      // 上游 MenuAction 无 ChangeSource 值：换源入口走 CHANGE_SOURCE_CLICK 意图（ActionRow.onAction 语义），不经菜单动作位
      return null;
    case DetailMenuKeys.SHARE:
      return BookInfoMenuAction.SHARE;
    case DetailMenuKeys.COPY_BOOK_URL:
      return BookInfoMenuAction.COPY_BOOK_URL;
    case DetailMenuKeys.COPY_TOC_URL:
      return BookInfoMenuAction.COPY_TOC_URL;
    case DetailMenuKeys.CLEAR_CACHE:
      return BookInfoMenuAction.CLEAR_CACHE;
    case DetailMenuKeys.LOGIN:
      return BookInfoMenuAction.LOGIN;
    case DetailMenuKeys.TOGGLE_CAN_UPDATE:
      return BookInfoMenuAction.TOGGLE_CAN_UPDATE;
    case DetailMenuKeys.TOGGLE_READ_RECORD:
      return BookInfoMenuAction.TOGGLE_READ_RECORD_DISABLED;
    case DetailMenuKeys.TOGGLE_DELETE_ALERT:
      return BookInfoMenuAction.TOGGLE_DELETE_ALERT;
    case DetailMenuKeys.TOP:
      return BookInfoMenuAction.TOP;
    case DetailMenuKeys.READ_RECORD:
      return BookInfoMenuAction.READ_RECORD;
    case DetailMenuKeys.KNOWLEDGE:
      return null;
    default:
      return null;
  }
}

/**
 * 菜单文案源：与旧屏 menuItems()（BookInfoScreen.ets:276-373）逐条 1:1，14 项顺序一致；
 * 文案入参全部来自 UiState/BookInfoBookUi 快照（allowUpdate = 上游 book.canUpdate）。
 */
export function detailMenuLabel(key: string, state: BookInfoUiState): string {
  const book = state.book;
  const allowUpdate: boolean = book === null ? true : book.canUpdate;
  const recordEnabled: boolean = book === null ? false : !book.disableReadRecord;
  switch (key) {
    case DetailMenuKeys.EDIT:
      return '编辑书籍信息';
    case DetailMenuKeys.REFRESH:
      return '刷新目录';
    case DetailMenuKeys.CHANGE_SOURCE:
      return '换源';
    case DetailMenuKeys.SHARE:
      return '分享/复制书目';
    case DetailMenuKeys.COPY_BOOK_URL:
      return '复制书籍地址';
    case DetailMenuKeys.COPY_TOC_URL:
      return '复制目录地址';
    case DetailMenuKeys.CLEAR_CACHE:
      return '清除章节缓存';
    case DetailMenuKeys.LOGIN:
      return book !== null && !book.isLocal ? '书源登录' : '书源登录（本地书无书源）';
    case DetailMenuKeys.TOGGLE_CAN_UPDATE:
      return allowUpdate ? '禁止更新目录' : '允许更新目录';
    case DetailMenuKeys.TOGGLE_READ_RECORD:
      return recordEnabled ? '关闭阅读记录' : '开启阅读记录';
    case DetailMenuKeys.TOGGLE_DELETE_ALERT:
      return state.deleteAlertEnabled ? '删除前不再提醒' : '删除前提醒';
    case DetailMenuKeys.TOP:
      return '置顶本书';
    case DetailMenuKeys.READ_RECORD:
      return '阅读记录';
    case DetailMenuKeys.KNOWLEDGE:
      return '书籍知识';
    default:
      return key;
  }
}

/** 菜单项点击 → 上抛动作位（KNOWLEDGE 走 OPEN_KNOWLEDGE，其余经 menu(action)） */
export function detailMenuIntentOf(key: string): BookInfoIntent {
  if (key === DetailMenuKeys.KNOWLEDGE) {
    return BookInfoIntent.openKnowledge();
  }
  const action: BookInfoMenuAction | null = detailMenuActionOf(key);
  return BookInfoIntent.menu(action === null ? BookInfoMenuAction.CUSTOM_BUTTON : action);
}
// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

@Preview({ title: 'DetailRemarkOverlay', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct DetailRemarkOverlayPreview {
  build() {
    Stack() {
      Column()
      DetailRemarkOverlay({
        initialRemark: '示例备注',
        onConfirm: () => {},
        onDismiss: () => {}
      })
    }
    .backgroundColor(DetailTheme.bg)
  }
}


/**
 * 备注编辑浮层（上游 BookInfoDialog.EditRemark）：居中卡片 + TextInput + 取消/保存。
 * 单层浮层（规格 §3.3：bindSheet 仅一层；备注是弹窗语义，浮层按 ItemRecordInsertDialog 模式）。
 */
@Component
export struct DetailRemarkOverlay {
  initialRemark: string = '';
  onConfirm: (remark: string) => void = () => {};
  onDismiss: () => void = () => {};
  @State draft: string = '';

  aboutToAppear(): void {
    this.draft = this.initialRemark;
  }

  build() {
    Column() {
      Column({ space: HosSpacing.md }) {
        Text('编辑备注')
          .fontSize(DetailTheme.sheetTitle)
          .fontWeight(FontWeight.Medium)
          .fontColor(DetailTheme.text)
          .width('100%')
          .textAlign(TextAlign.Start)
        TextInput({ placeholder: '备注（仅自己可见）', text: this.initialRemark })
          .constraintSize({ minHeight: 44 })
          .onChange((value: string) => {
            this.draft = value;
          })
        Row({ space: HosSpacing.md }) {
          Button('取消')
            .layoutWeight(1)
            .constraintSize({ minHeight: 44 })
            .backgroundColor(DetailTheme.card)
            .fontColor(DetailTheme.text)
            .onClick(() => {
              this.onDismiss();
            })
          Button('保存')
            .layoutWeight(1)
            .constraintSize({ minHeight: 44 })
            .onClick(() => {
              this.onConfirm(this.draft);
            })
        }
        .width('100%')
      }
      .width('86%')
      .padding(HosSpacing.xl)
      .backgroundColor(DetailTheme.card)
      .borderRadius(DetailTheme.overlayRadius)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(DetailTheme.mask)
  }
}
