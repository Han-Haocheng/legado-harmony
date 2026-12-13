import { BookInfoIntent, BookInfoIntentKind, BookInfoMenuAction, BookInfoUiState } from '../BookInfoContract';
import { BookType } from '../../../../constant/BookType';
import { HosSpacing } from '../../../theme/HosTokens';
import { DetailTheme } from './theme/detailTheme';

/**
 * 详情页菜单单源（键面 + 文案 + 动作映射 + 2026-12-13 条件可见性）。
 *
 * 上游：BookInfoScreen.kt BookInfoOverflowMenu（:1048-1156）+ TopBarActions（:892-914，
 * 编辑/分享常驻顶栏）。菜单项含上游条件位逐条对齐：
 *   编辑(仅入架) 刷新 阅读记录 独立关闭阅读记录(入架) 重新同步远程/上传WebDav(本地)
 *   登录(源有登录) 设置源变量/设置书籍变量/拷贝URL×2(有源) 置顶 允许更新(非本地)
 *   拆分超长章节(本地文本) 删除提醒 清理缓存 日志 标记/取消私密；
 * 分享 = 顶栏常驻件（TopBarActions），本端经 DetailMenuKeys.SHARE 同面渲染在菜单条。
 * 上游书籍知识入口（setIntentFactory(OpenKnowledgeList)）经 OPEN_KNOWLEDGE 同面导出。
 */
export class DetailMenuKeys {
  static readonly CUSTOM_BUTTON: string = 'custom_button';
  static readonly EDIT: string = 'edit_book_info';
  static readonly REFRESH: string = 'refresh_toc';
  static readonly READ_RECORD: string = 'read_record';
  static readonly TOGGLE_READ_RECORD: string = 'toggle_read_record';
  static readonly SYNC_REMOTE: string = 'sync_remote';
  static readonly UPLOAD: string = 'upload_remote';
  static readonly LOGIN: string = 'login_source';
  static readonly SET_SOURCE_VARIABLE: string = 'set_source_variable';
  static readonly SET_BOOK_VARIABLE: string = 'set_book_variable';
  static readonly COPY_BOOK_URL: string = 'copy_book_url';
  static readonly COPY_TOC_URL: string = 'copy_toc_url';
  static readonly TOP: string = 'top_book';
  static readonly TOGGLE_CAN_UPDATE: string = 'toggle_can_update';
  static readonly TOGGLE_SPLIT_LONG_CHAPTER: string = 'toggle_split_long_chapter';
  static readonly TOGGLE_DELETE_ALERT: string = 'toggle_delete_alert';
  static readonly CLEAR_CACHE: string = 'clear_chapter_cache';
  static readonly SHOW_LOG: string = 'show_log';
  static readonly TOGGLE_PRIVATE: string = 'toggle_private';
  static readonly CHANGE_SOURCE: string = 'change_book_source';
  static readonly SHARE: string = 'share_book';
  static readonly KNOWLEDGE: string = 'book_knowledge';

  /**
   * 本屏菜单键序：前 4 键固定（自定义按钮/编辑/刷新/阅读记录），后续键按上游条件位
   * 逐条过滤（visibilityOf）。CHANGE_SOURCE / SHARE / KNOWLEDGE 是本端动作面（上游分别
   * 走 ActionRow / 顶栏 Share / setIntentFactory），不属上游 OverflowMenu 键面。
   */
  static readonly ALL: string[] = [
    DetailMenuKeys.CUSTOM_BUTTON, DetailMenuKeys.EDIT, DetailMenuKeys.REFRESH,
    DetailMenuKeys.READ_RECORD, DetailMenuKeys.TOGGLE_READ_RECORD, DetailMenuKeys.SYNC_REMOTE,
    DetailMenuKeys.UPLOAD, DetailMenuKeys.LOGIN, DetailMenuKeys.SET_SOURCE_VARIABLE,
    DetailMenuKeys.SET_BOOK_VARIABLE, DetailMenuKeys.COPY_BOOK_URL, DetailMenuKeys.COPY_TOC_URL,
    DetailMenuKeys.TOP, DetailMenuKeys.TOGGLE_CAN_UPDATE, DetailMenuKeys.TOGGLE_SPLIT_LONG_CHAPTER,
    DetailMenuKeys.TOGGLE_DELETE_ALERT, DetailMenuKeys.CLEAR_CACHE, DetailMenuKeys.SHOW_LOG,
    DetailMenuKeys.TOGGLE_PRIVATE, DetailMenuKeys.CHANGE_SOURCE, DetailMenuKeys.SHARE,
    DetailMenuKeys.KNOWLEDGE
  ];

  /** 上游 BookInfoOverflowMenu 的条件位（BookType.text = 0x1，见 constant/BookType） */
  static visible(key: string, state: BookInfoUiState): boolean {
    const book = state.book;
    const isLocal: boolean = book !== null && book.isLocal;
    const isText: boolean = book !== null && (book.type & BookType.text) !== 0;
    switch (key) {
      case DetailMenuKeys.CUSTOM_BUTTON:
        return state.bookSourceUi !== null && state.bookSourceUi.hasCustomButton;
      case DetailMenuKeys.EDIT:
        return state.inBookshelf;
      case DetailMenuKeys.TOGGLE_READ_RECORD:
        return state.inBookshelf && book !== null;
      case DetailMenuKeys.SYNC_REMOTE:
      case DetailMenuKeys.UPLOAD:
        return isLocal;
      case DetailMenuKeys.LOGIN:
        return state.bookSourceUi !== null && state.bookSourceUi.hasLogin;
      case DetailMenuKeys.SET_SOURCE_VARIABLE:
      case DetailMenuKeys.SET_BOOK_VARIABLE:
      case DetailMenuKeys.COPY_BOOK_URL:
      case DetailMenuKeys.COPY_TOC_URL:
        return state.bookSourceUi !== null;
      case DetailMenuKeys.TOGGLE_CAN_UPDATE:
        return book !== null && !isLocal;
      case DetailMenuKeys.TOGGLE_SPLIT_LONG_CHAPTER:
        return isLocal && isText;
      default:
        return true;
    }
  }
}

/** DetailMenuKeys → 上游 BookInfoMenuAction 动作位（条件键全量映射；上游 MenuAction 无换源值） */
export function detailMenuActionOf(key: string): BookInfoMenuAction | null {
  switch (key) {
    case DetailMenuKeys.CUSTOM_BUTTON:
      return BookInfoMenuAction.CUSTOM_BUTTON;
    case DetailMenuKeys.EDIT:
      return BookInfoMenuAction.EDIT;
    case DetailMenuKeys.REFRESH:
      return BookInfoMenuAction.REFRESH;
    case DetailMenuKeys.READ_RECORD:
      return BookInfoMenuAction.READ_RECORD;
    case DetailMenuKeys.TOGGLE_READ_RECORD:
      return BookInfoMenuAction.TOGGLE_READ_RECORD_DISABLED;
    case DetailMenuKeys.SYNC_REMOTE:
      return BookInfoMenuAction.SYNC_REMOTE;
    case DetailMenuKeys.UPLOAD:
      return BookInfoMenuAction.UPLOAD;
    case DetailMenuKeys.LOGIN:
      return BookInfoMenuAction.LOGIN;
    case DetailMenuKeys.SET_SOURCE_VARIABLE:
      return BookInfoMenuAction.SET_SOURCE_VARIABLE;
    case DetailMenuKeys.SET_BOOK_VARIABLE:
      return BookInfoMenuAction.SET_BOOK_VARIABLE;
    case DetailMenuKeys.COPY_BOOK_URL:
      return BookInfoMenuAction.COPY_BOOK_URL;
    case DetailMenuKeys.COPY_TOC_URL:
      return BookInfoMenuAction.COPY_TOC_URL;
    case DetailMenuKeys.TOP:
      return BookInfoMenuAction.TOP;
    case DetailMenuKeys.TOGGLE_CAN_UPDATE:
      return BookInfoMenuAction.TOGGLE_CAN_UPDATE;
    case DetailMenuKeys.TOGGLE_SPLIT_LONG_CHAPTER:
      return BookInfoMenuAction.TOGGLE_SPLIT_LONG_CHAPTER;
    case DetailMenuKeys.TOGGLE_DELETE_ALERT:
      return BookInfoMenuAction.TOGGLE_DELETE_ALERT;
    case DetailMenuKeys.CLEAR_CACHE:
      return BookInfoMenuAction.CLEAR_CACHE;
    case DetailMenuKeys.SHOW_LOG:
      return BookInfoMenuAction.SHOW_LOG;
    case DetailMenuKeys.TOGGLE_PRIVATE:
      return BookInfoMenuAction.TOGGLE_PRIVATE;
    default:
      return null;
  }
}

/** 菜单文案源：值取上游 values-zh-rCN strings.xml（2026-12-13 对拍），开关项随 UiState 翻转 */
export function detailMenuLabel(key: string, state: BookInfoUiState): string {
  const book = state.book;
  const allowUpdate: boolean = book === null ? true : book.canUpdate;
  const recordEnabled: boolean = book === null ? false : !book.disableReadRecord;
  const isLocal: boolean = book !== null && book.isLocal;
  switch (key) {
    case DetailMenuKeys.CUSTOM_BUTTON:
      return '自定义按钮';
    case DetailMenuKeys.EDIT:
      return '编辑书籍信息';
    case DetailMenuKeys.REFRESH:
      return '刷新';
    case DetailMenuKeys.READ_RECORD:
      return '阅读记录';
    case DetailMenuKeys.TOGGLE_READ_RECORD:
      return recordEnabled ? '独立关闭阅读记录' : '独立开启阅读记录';
    case DetailMenuKeys.SYNC_REMOTE:
      return '重新同步远程书籍';
    case DetailMenuKeys.UPLOAD:
      return '上传 WebDav';
    case DetailMenuKeys.LOGIN:
      return isLocal ? '书源登录（本地书无书源）' : '登录';
    case DetailMenuKeys.SET_SOURCE_VARIABLE:
      return '设置源变量';
    case DetailMenuKeys.SET_BOOK_VARIABLE:
      return '设置书籍变量';
    case DetailMenuKeys.COPY_BOOK_URL:
      return '拷贝书籍 URL';
    case DetailMenuKeys.COPY_TOC_URL:
      return '拷贝目录 URL';
    case DetailMenuKeys.TOP:
      return '置顶';
    case DetailMenuKeys.TOGGLE_CAN_UPDATE:
      return allowUpdate ? '允许更新' : '禁止更新';
    case DetailMenuKeys.TOGGLE_SPLIT_LONG_CHAPTER:
      return book !== null && book.splitLongChapter ? '关闭超长章节拆分' : '拆分超长章节';
    case DetailMenuKeys.TOGGLE_DELETE_ALERT:
      return state.deleteAlertEnabled ? '删除前不再提醒' : '删除前提醒';
    case DetailMenuKeys.CLEAR_CACHE:
      return '清理缓存';
    case DetailMenuKeys.SHOW_LOG:
      return '日志';
    case DetailMenuKeys.TOGGLE_PRIVATE:
      return state.bookPrivate ? '取消私密标记' : '标记为私密';
    case DetailMenuKeys.CHANGE_SOURCE:
      return '换源';
    case DetailMenuKeys.SHARE:
      return '分享/复制书目';
    case DetailMenuKeys.KNOWLEDGE:
      return '书籍知识';
    default:
      return key;
  }
}

/** 菜单项点击 → 上抛动作位（CHANGE_SOURCE 走意图、KNOWLEDGE 走 openKnowledge、其余经 menu(action)） */
export function detailMenuIntentOf(key: string): BookInfoIntent {
  if (key === DetailMenuKeys.CHANGE_SOURCE) {
    return BookInfoIntent.of(BookInfoIntentKind.CHANGE_SOURCE_CLICK);
  }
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
        onConfirm: () => {
        },
        onDismiss: () => {
        }
      })
    }
    .backgroundColor(DetailTheme.bg)
  }
}


/**
 * 备注编辑浮层（上游 BookInfoDialogs 的 EditRemark AlertDialog）：居中卡片 + TextInput + 取消/保存。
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
