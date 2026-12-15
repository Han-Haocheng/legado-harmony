/**
 * 统一阅读壳三区骨架容器（issue #429 C1，用户令 2026-12-15）。
 *
 * 用户版式：「布局分为阅读主体、下栏、上栏三个区域，上下栏要在主体的前面」。
 * 本组件只承载三区骨架与层叠让位，不放任何栏内容：
 *   - 上栏槽 topSlot    → C2(#430) 填（返回 / 书名 / 章节名 / 书籍信息底栏入口）
 *   - 主体槽 bodySlot   → 现由 ReaderShell 放 ReaderView（阅读页芯）
 *   - 下栏槽 bottomSlot → C3(#431) 填（两行命令栏，按文本 / 图片 / 视频分叉）
 * ReaderView 既有自绘上下栏由 C4(#432) 删除；本卡不新增与它们重复的第二套实现（AGENTS.md §5.1）。
 *
 * 让位口径（#429 判据）：主体高度 = 视口高 − 上栏高 − 下栏高。
 * 实现 = 铺满视口的 Column 内三段（上栏占位 / 主体 layoutWeight(1) / 下栏占位）：主体吃掉剩余高度，
 * 读数恒为「视口 − 上栏 − 下栏」，不需要 calc，也不需要测量回填（无首帧跳动）。
 *
 * z 序口径：上下栏是 Stack 的后声明子节点，带 zIndex = MENU_Z_INDEX_BAR（沿用 ReaderMenuDefs 既有常量面 90），
 * 浮在主体之前并覆盖主体的上 / 下占位段；下栏用一层 Transparent 的 Stack 贴底，不拦截主体的触摸测试。
 */
import { MENU_BAR_ROW_HEIGHT, MENU_Z_INDEX_BAR } from './ReaderMenuDefs';

/** 上栏高度：官方标题栏 56vp（docs/ui-hds-guidelines.md:431「顶部标题栏 高 56vp」）。 */
export const READER_CHROME_TOP_BAR_HEIGHT = 56;
/** 下栏高度：两行命令栏 = 2 × 菜单行高（ReaderMenuDefs.MENU_BAR_ROW_HEIGHT）。 */
export const READER_CHROME_BOTTOM_BAR_HEIGHT = MENU_BAR_ROW_HEIGHT * 2;

/** 区域 id：UiTest 组件树读数的查找句柄（#429 判据「组件树读数」）。 */
export const READER_CHROME_TOP_ID = 'reader_chrome_top';
export const READER_CHROME_BODY_ID = 'reader_chrome_body';
export const READER_CHROME_BOTTOM_ID = 'reader_chrome_bottom';

@Component
export struct ReaderChrome {
  /** 上下栏显隐：进入即常驻（true）；切换入口见 ReaderShell.toggleChrome() */
  @Prop chromeVisible: boolean = true;
  @Prop topBarHeight: number = READER_CHROME_TOP_BAR_HEIGHT;
  @Prop bottomBarHeight: number = READER_CHROME_BOTTOM_BAR_HEIGHT;

  @Builder defaultSlot() {
    Column()
  }

  @BuilderParam topSlot: () => void = this.defaultSlot;
  @BuilderParam bodySlot: () => void = this.defaultSlot;
  @BuilderParam bottomSlot: () => void = this.defaultSlot;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 主体区：铺满视口，内部三段让位
      Column() {
        // 上栏占位（显隐跟随）
        Column()
          .width('100%')
          .height(this.chromeVisible ? this.topBarHeight : 0)

        // 主体：读数 = 视口 − 上栏 − 下栏
        Column() {
          this.bodySlot()
        }
        .width('100%')
        .layoutWeight(1)
        .id(READER_CHROME_BODY_ID)

        // 下栏占位（显隐跟随）
        Column()
          .width('100%')
          .height(this.chromeVisible ? this.bottomBarHeight : 0)
      }
      .width('100%')
      .height('100%')

      if (this.chromeVisible) {
        // 上栏：浮在主体之前（z 序 90）
        Column() {
          this.topSlot()
        }
        .width('100%')
        .height(this.topBarHeight)
        .zIndex(MENU_Z_INDEX_BAR)
        .id(READER_CHROME_TOP_ID)

        // 下栏：浮在主体之前（z 序 90）。外壳只负责贴底，Transparent 保证不拦截兄弟（主体）的触摸测试
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {
            this.bottomSlot()
          }
          .width('100%')
          .height(this.bottomBarHeight)
          .zIndex(MENU_Z_INDEX_BAR)
          .id(READER_CHROME_BOTTOM_ID)
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
      }
    }
    .width('100%')
    .height('100%')
  }
}
