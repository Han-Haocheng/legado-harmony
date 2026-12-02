/**
 * 书源管理/编辑的页面栈宿主 —— 上游 ui/main/MainNavGraph.kt 里 MainRouteBookSourceManage /
 * MainRouteBookSourceEdit 两段注册的等价物（本端不照搬 Navigation 3 路由键，用页面栈）。
 *
 * 与 ui/main 的对接契约（本文件不改 ui/main）：
 *  - 管理入口（我的页 → 规则 → 书源管理）：BookSourceRouteScreen({ initialPage: 0, onExit })
 *  - 编辑入口（阅读页/详情页「编辑书源」、或管理入口进编辑）：
 *      BookSourceRouteScreen({ initialPage: 1, sourceUrl, onExit })
 *  - onExit 由宿主（ui/main/routes/BookSource*RouteScreen.ets）接到导航返回；
 *    管理页进编辑、编辑页返回都留在本组件内的页面栈里，不打断宿主导航。
 *
 * 参数形状对齐上游：列表页 importUrl（本端暂不接外部 import 预填，见下）；编辑页 sourceUrl（空 = 新建）。
 * 上游「外部 Intent 带 importSource 预填导入」属 Android 机制（规格 S1-C04 标注为「不做」），本端不搬。
 */
import { ReadTheme } from '../../../common/Constants';
import { BookSourceEditView } from './edit/BookSourceEditView';
import { BookSourceManageView } from './manage/BookSourceManageView';

const PAGE_MANAGE: number = 0;
const PAGE_EDIT: number = 1;

@Component
export struct BookSourceRouteScreen {
  @Prop theme: number = ReadTheme.LIGHT;
  /** 0 = 管理页，1 = 直接进编辑页（上游 MainRouteBookSourceEdit） */
  @Prop initialPage: number = PAGE_MANAGE;
  /** 编辑页参数：空串 = 新建 */
  @Prop sourceUrl: string = '';
  onExit: () => void = () => {};
  /** 打开书源调试页（上游 ui/book/source/debug/BookSourceDebugScreen.kt） */
  onOpenDebug: (sourceUrl: string) => void = () => {};

  @State page: number = PAGE_MANAGE;
  @State editingUrl: string = '';

  aboutToAppear(): void {
    this.editingUrl = this.sourceUrl;
    this.page = this.initialPage === PAGE_EDIT ? PAGE_EDIT : PAGE_MANAGE;
  }

  build() {
    Stack() {
      if (this.page === PAGE_MANAGE) {
        BookSourceManageView({
          theme: this.theme,
          onBack: (): void => {
            this.onExit();
          },
          onEdit: (sourceUrl: string): void => {
            this.editingUrl = sourceUrl;
            this.page = PAGE_EDIT;
          },
          onOpenDebug: (sourceUrl: string): void => {
            this.onOpenDebug(sourceUrl);
          }
        })
      } else {
        BookSourceEditView({
          theme: this.theme,
          sourceUrl: this.editingUrl,
          onBack: (): void => {
            if (this.initialPage === PAGE_EDIT) {
              // 上游从阅读页/详情页直接进编辑：返回即退出页面栈
              this.onExit();
            } else {
              this.page = PAGE_MANAGE;
            }
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
