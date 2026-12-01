import { ConfigCatalog, ConfigNav, ConfigRouteInfo, ConfigRoutes } from './ConfigNav';
import { ClickableSettingItem, SettingsGroup, SettingsPage, SettingsTheme } from './components/SettingItems';
import { HosFontScale } from '../theme/HosTokens';

/**
 * 设置主页。
 * Kotlin 源: ui/config/ConfigNavScreen.kt
 *
 * 上游是一屏 LazyColumn，里面只有一个 SplicedColumnGroup，13 个 ClickableSettingItem；
 * 顶栏右侧有一个搜索动作（跳 SettingsSearchScreen）。本文件逐项对齐，顺序不动：
 *   主题外观 / 其他设置 / 阅读界面 / 漫画设置 / 朗读设置 / 封面设置 / 段评气泡 /
 *   下载缓存 / 备份恢复 / AI 设置 / 翻译设置 / 隐私 / 实验室
 * 上游通过 13 个 onNavigateToXxx 回调跳转；这里统一交给 ConfigNav 路由表，
 * 未移植的页进占位页（ConfigHost 里渲染），不在主页里隐藏，避免"看起来功能没了"。
 */
@Component
export struct ConfigNavScreen {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  /** 关闭整屏设置（宿主控制显隐） */
  onClose: () => void = () => {};

  private open(route: string): void {
    ConfigNav.push(route);
  }

  build() {
    Column() {
      // 顶栏：上游 GlassMediumFlexibleTopAppBar(title = setting, actions = 搜索)
      Row() {
        Text('‹')
          .fontSize(28)
          .fontColor(SettingsTheme.text())
          .width(48)
          .height(48)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.onClose();
          })
        Text('设置')
          .fontSize(HosFontScale.px(20))
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('⌕')
          .fontSize(22)
          .fontColor(SettingsTheme.text())
          .width(48)
          .height(48)
          .textAlign(TextAlign.Center)
          .accessibilityText('搜索设置')
          .onClick(() => {
            this.open(ConfigRoutes.SEARCH);
          })
      }
      .width('100%')
      .constraintSize({ minHeight: 56 })
      .alignItems(VerticalAlign.Center)
      .padding({ left: 4, right: 4 })

      Scroll() {
        Column() {
          SettingsGroup() {
            ForEach(ConfigCatalog.entries(), (item: ConfigRouteInfo) => {
              ClickableSettingItem({
                title: item.title,
                description: item.description,
                // 真的读 ConfigRouteInfo.implemented：未移植项在行尾标出来（上游把未移植页藏掉，本端不藏，
                // 所以必须让它自己说明「点进去是占位页」，否则这个标志会撒谎、按它派工会判断错）。
                option: item.implemented ? '' : '未实现',
                onClickAction: () => {
                  this.open(item.id);
                }
              })
            }, (item: ConfigRouteInfo) => item.id)
          }
        }
        .width('100%')
        .padding({ bottom: 120 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(SettingsTheme.background())
  }
}

/**
 * 尚未移植的设置子页占位。
 *
 * 不是假界面：明确写出上游文件与"未移植"状态，点返回可回退。作用是让设置体系的分组与跳转
 * 现在就能跑通，并把剩下的页面对齐到 PORTING.md 的清单上。
 */
@Component
export struct ConfigPendingScreen {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: string = '';
  @Prop upstreamFile: string = '';
  onBack: () => void = () => {};

  build() {
    SettingsPage({ title: this.title, onBack: () => { this.onBack(); } }) {
      SettingsGroup() {
        Column() {
          Text('该页尚未移植')
            .fontSize(HosFontScale.px(16))
            .fontColor(SettingsTheme.text())
            .width('100%')
            .textAlign(TextAlign.Start)
          Text('上游实现：' + this.upstreamFile)
            .fontSize(HosFontScale.px(12))
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 4 })
          Text('状态见 harmony/entry/src/main/ets/ui/config/PORTING.md')
            .fontSize(HosFontScale.px(12))
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, top: 16, bottom: 16 })
      }
    }
  }
}
