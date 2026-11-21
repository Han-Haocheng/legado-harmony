import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetMetrics } from '../WidgetTheme';

/**
 * 页面骨架。上游：ui/widget/components/AppScaffold.kt（被 69 个页面引用）
 *
 * 上游做的是 topBar / bottomBar / snackbarHost / FAB / 内容 insets + 三套引擎（Material/Miuix/Mochi）
 * 的模糊与液态玻璃采样。ArkTS 版只保留**骨架语义**：顶栏占位、内容区（layoutWeight）、底栏占位、
 * 背景色；模糊/玻璃/引擎切换属于主题引擎能力，未移植（见 ui/widget/PORTING.md「未移植」）。
 *
 * ArkUI 无法探测 @BuilderParam 是否传入，所以调用方传 topBar/bottomBar 时必须同时把
 * withTopBar / withBottomBar 置 true（这是本端的显式约定，不是占位）。
 *
 * 用法：
 *   AppScaffold({
 *     withTopBar: true,
 *     topBar: () => { GlassMediumFlexibleTopAppBar({ title: '书籍详情', ... }) },
 *     content: () => { Scroll() { ... } }
 *   })
 */
@Component
export struct AppScaffold {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop withTopBar: boolean = false;
  @Prop withBottomBar: boolean = false;
  @Prop topBarHeight: number = WidgetMetrics.topBarHeight;
  /** 背景色留空则用主题 background（上游 containerColor = colorScheme.background） */
  @Prop containerColor: string = '';

  @BuilderParam topBar: () => void = this.emptySlot;
  @BuilderParam bottomBar: () => void = this.emptySlot;
  @BuilderParam content: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Column() {
      if (this.withTopBar) {
        Column() {
          this.topBar()
        }
        .width('100%')
        .height(this.topBarHeight)
      }

      Column() {
        this.content()
      }
      .width('100%')
      .layoutWeight(1)

      if (this.withBottomBar) {
        Column() {
          this.bottomBar()
        }
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.containerColor.length > 0 ? this.containerColor : this.colors().background)
  }
}
