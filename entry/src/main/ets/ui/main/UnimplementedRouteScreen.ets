import { ReadTheme } from '../../common/Constants';
import {
  AppTheme as KitTheme,
  KitCard,
  KitCardVariant,
  KitText,
  KitTextScale,
  KitTextTone,
  KitTopBar,
  KitThemeMode
 } from '@arkui-kit/md3';

/**
 * 未移植路由的占位页（arkui-kit 试点屏，2026-12-04）。
 *
 * 上游 ui/main/MainNavKey.kt 里 60+ 条路由中，本波次只落地了主界面 + 「更多」菜单涉及的
 * 那几个目的地；其余路由仍在 MainNavKey.ets 里登记了名字（保住上游的路由表），
 * 打开时落到这里，明确写出「上游是谁负责的」，而不是静默空白页或干脆不给入口。
 *
 * arkui-kit 接入（第一批，HAR 真依赖路线）：
 *   - 组件来自 ohpm 包 @arkui-kit/md3（libs/md3.har，scripts/link-arkui-kit-har.mjs 接线）；
 *   - 顶栏/文本/卡片**真实例化**：KitTopBar(showBack/onBack)、KitText(textScale/tone)、
 *     KitCard(variant + content)，d.ets 的构造参数或枚举成员一旦对不上就编译期失败；
 *   - 卡片**不用**尾随 builder 写法：本仓 ArkTS 编译器在「KitCard({...}) { … }.width()…」这种
 *     「尾随 builder + 链式属性」上报 10505001 Declaration or statement expected（2026-12-04 实测，
 *     UnimplementedRouteScreen.ets:84）。改为显式 content: () => { this.cardBody(); }，
 *     并把 .width/.margin 提到外层容器 Column 上——不在组件调用后挂属性链。
 *   - 主题只在本屏做最小桥接：readTheme 仍是本仓唯一真源，进入时与切换时单向 push 给
 *     KitTheme.setMode；**不建全局主题层**（readTheme 与 md3.revision 双轨统一属下一批）。
 *   - 底色取 KitTheme.scheme(kitRevision).background，与 kit 组件同一套「读 'md3.revision'
 *     建立 UI 依赖」的写法，不自造第二套订阅机制。
 */
@Component
export struct UnimplementedRouteScreen {
  @StorageProp('readTheme') @Watch('syncKitTheme') theme: number = ReadTheme.LIGHT;
  /** kit 主题版本号：读它建立 UI 依赖，切主题后本屏底色跟着重建。 */
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop routeName: string = '';
  @Prop upstreamOwner: string = '';
  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.syncKitTheme();
  }

  /** 单向推送（不反向写 readTheme）：DARK → Dark；LIGHT 与 EYE 都落到 Light（kit 无护眼档）。 */
  syncKitTheme(): void {
    KitTheme.setMode(this.theme === ReadTheme.DARK ? KitThemeMode.Dark : KitThemeMode.Light);
  }

  private bg(): string {
    return KitTheme.scheme(this.kitRevision).background;
  }

  /** 卡片正文：显式传给 KitCard 的 content（不用尾随 builder，见文件头说明）。 */
  @Builder
  cardBody() {
    Column({ space: KitTheme.spacing.sm }) {
      KitText({
        content: '这个页面还没有移植',
        textScale: KitTextScale.TitleMedium,
        tone: KitTextTone.OnSurface
      })
      KitText({
        content: '路由：' + this.routeName,
        textScale: KitTextScale.BodyMedium,
        tone: KitTextTone.OnSurfaceVariant
      })
      if (this.upstreamOwner.length > 0) {
        KitText({
          content: '上游：' + this.upstreamOwner,
          textScale: KitTextScale.BodyMedium,
          tone: KitTextTone.OnSurfaceVariant
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      KitTopBar({
        title: '目的地',
        showBack: true,
        onBack: () => {
          this.onBack();
        }
      })

      Column() {
        KitCard({
          variant: KitCardVariant.Filled,
          content: () => {
            this.cardBody();
          }
        })
      }
      .width('100%')
      .margin({ left: KitTheme.spacing.md, right: KitTheme.spacing.md, top: KitTheme.spacing.md })

      Blank()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bg())
  }
}
