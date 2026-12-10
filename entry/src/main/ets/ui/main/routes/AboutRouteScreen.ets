import { common, bundleManager } from '@kit.AbilityKit';
import { ReadTheme } from '../../../common/Constants';
import { Logger } from '../../../utils/AppLog';
import { HosType } from '../../theme/HosTokens';
import { WidgetColors } from '../../widget/WidgetTheme';
import { MainNavigator } from '../MainNavigator';
import { CrashReportParam, ROUTE_CRASH_REPORT } from '../MainNavKey';
import { AppToast } from '../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 关于页（body）。上游：MainNavGraph.kt:1939 entry<MainRouteAbout> → ui/about/AboutScreen.kt + AboutViewModel。
 *
 * 只出 body：标题与返回由宿主单一 Navigation 的 NavDestination 承担（pages/Index.ets 注册，
 * 标题来自 MainNavGraph.routeTitleOf）。
 *
 * 组件映射（上游 Compose → ArkUI）：LazyColumn + SettingItem 行 → List + ListItem。
 * 内容全部真实可得：版本名/版本号/包名走 bundleManager 实时读；项目主页真实 URL；
 * 许可文档上游读 APK assets 的 md，本端 HAP 未打包，如实写「未收录」。
 */

const PROJECT_HOME: string = 'https://github.com/HapeLee/legado-with-MD3';

class AboutInfo {
  bundleName: string = '';
  versionName: string = '';
  versionCode: number = 0;
  loadError: string = '';
}

@Component
export struct AboutRouteScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State info: AboutInfo = new AboutInfo();

  aboutToAppear(): void {
    this.loadInfo();
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private textColor(): ResourceColor {
    return this.colors().text;
  }

  private subColor(): ResourceColor {
    return this.colors().subText;
  }

  private bg(): ResourceColor {
    return this.colors().background;
  }


  private loadInfo(): void {
    const info: AboutInfo = new AboutInfo();
    try {
      const bundleInfo: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      info.bundleName = bundleInfo.name;
      info.versionName = bundleInfo.versionName;
      info.versionCode = bundleInfo.versionCode;
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('AboutRouteScreen.loadInfo failed: ' + message);
      info.loadError = '读取应用版本失败：' + message;
    }
    this.info = info;
  }

  private openHomepage(): void {
    const host: common.Context | undefined = this.getUIContext().getHostContext();
    if (host === undefined) {
      AppToast.show('打开失败：拿不到应用上下文');
      return;
    }
    try {
      const uiContext: common.UIAbilityContext = host as common.UIAbilityContext;
      uiContext.openLink(PROJECT_HOME).catch((err: Error) => {
        Logger.error('AboutRouteScreen.openLink failed: ' + err.message);
        AppToast.show('打开浏览器失败：' + err.message);
      });
    } catch (err) {
      Logger.error('AboutRouteScreen.openLink threw: ' + (err as Error).message);
      AppToast.show('打开浏览器失败：' + (err as Error).message);
    }
  }

  @Builder
  infoRow(title: string, value: string) {
    ListItem() {
      Row() {
        Text(title)
          .fontSize(HosType.subtitle1)
          .fontColor(this.textColor())
        Text(value.length > 0 ? value : '（读不到）')
          .fontSize(HosType.body2)
          .fontColor(this.subColor())
          .layoutWeight(1)
          .textAlign(TextAlign.End)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    }
  }

  @Builder
  linkRow(title: string, detail: string, onTap: () => void) {
    ListItem() {
      Column() {
        Row() {
          Text(title)
            .fontSize(HosType.subtitle1)
            .fontColor(this.textColor())
            .layoutWeight(1)
          Text('›')
            .fontSize(HosType.subtitle1)
            .fontColor(KitTheme.scheme(this.kitRevision).outline)
        }
        .width('100%')
        Text(detail)
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
          .width('100%')
          .margin({ top: 2 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .alignItems(HorizontalAlign.Start)
      .accessibilityText(title + '，' + detail)
      .onClick(() => {
        onTap();
      })
    }
  }

  build() {
    List() {
      ListItem() {
        Column() {
          Text('legado-with-MD3 · 鸿蒙（ArkTS）移植')
            .fontSize(HosType.subtitle1)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
            .width('100%')
            .textAlign(TextAlign.Center)
          Text('上游为 Kotlin/Compose 实现；本端逻辑侧 1:1、视图侧用 ArkUI 重设计')
            .fontSize(HosType.body3)
            .fontColor(this.subColor())
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 4 })
        }
        .width('100%')
        .padding({ top: 16, bottom: 12 })
      }
      this.infoRow('版本名', this.info.versionName)
      this.infoRow('版本号', this.info.versionCode > 0 ? this.info.versionCode.toString() : '')
      this.infoRow('包名', this.info.bundleName)
      if (this.info.loadError.length > 0) {
        ListItem() {
          Text(this.info.loadError)
            .fontSize(HosType.body3)
            .fontColor(KitTheme.scheme(this.kitRevision).primary)
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 10 })
        }
      }
      this.linkRow('上游项目主页', PROJECT_HOME, () => {
        this.openHomepage();
      })
      this.linkRow('崩溃报告',
        '本端无崩溃捕获器，通常为空；上游由 CrashHandler 在崩溃时自动拉起',
        () => {
          const param: CrashReportParam = new CrashReportParam();
          param.errorText = '';
          MainNavigator.navigateToRoute(ROUTE_CRASH_REPORT, param);
        })
      this.linkRow('开源许可 / 隐私政策 / 免责声明',
        '上游读 APK assets 里的 LICENSE.md、privacyPolicy.md、disclaimer.md；本端 HAP 未打包这些资源，故不展示正文',
        () => {
          AppToast.show('本端未打包许可文档资源');
        })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor(this.bg())
    .divider({ strokeWidth: 1, color: KitTheme.scheme(this.kitRevision).outlineVariant })
  }
}