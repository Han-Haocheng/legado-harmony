import { common } from '@kit.AbilityKit';
import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { Bookmark } from '../../../data/entities/Bookmark';
import { ReplaceRule } from '../../../data/entities/ReplaceRule';
import { AndroidBackupData, BackupService } from '../../../service/BackupService';
import { Restore, RestorePayload, RestoreResult } from '../../../help/storage/Restore';
import { Logger } from '../../../utils/AppLog';
import { MainNavigator } from '../MainNavigator';
import { HosColors, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';
import { WidgetColors } from '../../widget/WidgetTheme';
import { AppToast } from '../../common';

/**
 * 备份与恢复。上游：MainRouteSettingsBackup → ui/config/... 备份页
 *
 * 上游把这个入口放在「设置 → 备份恢复」；鸿蒙侧设置页由另一个波次负责（ui/config/），
 * 所以本波次先把这一页挂在 ROUTE_SETTINGS_BACKUP 上，保证「我的」「书架」里的入口都能用，
 * 等 ui/config/ 落地后整页搬过去、这里只留路由名。
 *
 * 三个动作（导出备份 / 从本应用备份恢复 / 从 Android 备份恢复）连同旧单页里的入库语义
 * 原样搬过来，没有改任何一条数据规则。
 */
@Component
export struct BackupRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State loading: boolean = false;

  onBack: () => void = () => {};


  private abilityContext(): common.UIAbilityContext | undefined {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      return undefined;
    }
    return host as common.UIAbilityContext;
  }

  private async doExport(): Promise<void> {
    this.loading = true;
    try {
      const host: common.UIAbilityContext | undefined = this.abilityContext();
      if (host === undefined) {
        AppToast.show('未获取到应用上下文');
        return;
      }
      const bookmarks: Bookmark[] = await AppModule.bookmarks.flowAll();
      const rules: ReplaceRule[] = await AppModule.replaceRules.getAll();
      const config = await AppModule.settings.loadReadConfig();
      const saved: string | null =
        await BackupService.exportToFile(host, BackupService.build(bookmarks, rules, config));
      AppToast.show(saved === null ? '已取消' : '备份已导出');
    } catch (err) {
      Logger.error('doExport failed: ' + (err as Error).message);
      AppToast.show('导出失败');
    } finally {
      this.loading = false;
    }
  }

  /** 从 Android 端 Legado 的 ZIP 备份恢复（书架 + 书签 + 划线笔记 + 规则 + 分组 + 排版） */
  private async doImportAndroid(): Promise<void> {
    this.loading = true;
    try {
      const host: common.UIAbilityContext | undefined = this.abilityContext();
      if (host === undefined) {
        AppToast.show('未获取到应用上下文');
        return;
      }
      const data: AndroidBackupData | null = await BackupService.readAndroidZip(host);
      if (data === null) {
        AppToast.show('已取消');
        return;
      }
      if (data.books.length === 0 && data.bookmarks.length === 0 && data.markings.length === 0
        && data.groups.length === 0 && data.bookSources.length === 0 && data.replaceRules.length === 0
        && data.txtTocRules.length === 0 && data.rssSources.length === 0
        && data.readConfig === null) {
        AppToast.show('备份里没有可用数据');
        return;
      }
      // 落库统一走 help/storage/Restore.ets 的 canonical 执行面（上游 Restore.kt:131-416）：
      // 本页只负责「取回 Android ZIP + 把结果提示出来」，不再自己写 DAO。
      const payload = new RestorePayload();
      payload.books = data.books;
      payload.bookmarks = data.bookmarks;
      payload.markings = data.markings;
      payload.groups = data.groups;
      payload.bookSources = data.bookSources;
      payload.rssSources = data.rssSources;
      payload.replaceRules = data.replaceRules;
      payload.txtTocRules = data.txtTocRules;
      payload.readConfig = data.readConfig;
      // presentFiles 用解析成功的条目：备份里没有的类别不做整表替换
      // （与上游 fileToListT 的「文件不存在即 no-op」一致）。
      payload.presentFiles = new Set<string>(data.files);
      const restoreResult: RestoreResult = await Restore.apply(payload);
      // 排版落库后仍要把主题推给阅读界面（上游 restore 末尾 ReadConfigUpdateBus 的等价动作）
      if (restoreResult.readConfigApplied && data.readConfig !== null) {
        MainNavigator.publishReadTheme(data.readConfig.theme);
      }
      MainNavigator.requestShelfRefresh();
      MainNavigator.requestSourcesRefresh();
      AppToast.show('已恢复 ' + data.books.length.toString() + ' 本书、'
        + data.bookmarks.length.toString() + ' 条书签、'
        + data.markings.length.toString() + ' 条划线笔记、'
        + data.replaceRules.length.toString() + ' 条净化规则、'
        + data.groups.length.toString() + ' 个分组、'
        + data.txtTocRules.length.toString() + ' 条分章规则'
        + (restoreResult.bookSourceResult === null ? '' : '、书源 ' + restoreResult.bookSourceResult.summary())
        + (data.rssSources.length === 0 ? '' : '、RSS 源 ' + data.rssSources.length.toString() + ' 个')
        + (data.readConfig === null ? '' : '、阅读排版'));
    } catch (err) {
      Logger.error('doImportAndroid failed: ' + (err as Error).message);
      AppToast.show('恢复失败：' + (err as Error).message);
    } finally {
      this.loading = false;
    }
  }

  private async doImport(): Promise<void> {
    this.loading = true;
    try {
      const host: common.UIAbilityContext | undefined = this.abilityContext();
      if (host === undefined) {
        AppToast.show('未获取到应用上下文');
        return;
      }
      const text: string | null = await BackupService.importFromFile(host);
      if (text === null) {
        AppToast.show('已取消');
        return;
      }
      const data = BackupService.parse(text);
      await AppModule.bookmarks.deleteAll();
      await AppModule.replaceRules.deleteAll();
      for (const bm of data.bookmarks) {
        await AppModule.bookmarks.insert(bm);
      }
      for (const rule of data.replaceRules) {
        await AppModule.replaceRules.insert(rule);
      }
      await AppModule.settings.saveReadConfig(data.readConfig);
      MainNavigator.publishReadTheme(data.readConfig.theme);
      MainNavigator.requestShelfRefresh();
      AppToast.show('已恢复 ' + data.bookmarks.length.toString() + ' 条书签、'
        + data.replaceRules.length.toString() + ' 条规则');
    } catch (err) {
      Logger.error('doImport failed: ' + (err as Error).message);
      AppToast.show('恢复失败：' + (err as Error).message);
    } finally {
      this.loading = false;
    }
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

  @Builder
  backupRow(title: string, hint: string, action: () => void) {
    Column({ space: HosSpacing.xs }) {
      Text(title)
        .fontSize(HosType.subtitle1)
        .fontColor(HosColors.textPrimary)
        .width('100%')
        .textAlign(TextAlign.Start)
      Text(hint)
        .fontSize(HosType.body3)
        .fontColor(HosColors.separator)
        .width('100%')
        .textAlign(TextAlign.Start)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
    .accessibilityText(title + ' ' + hint)
    .onClick(() => {
      action();
    })
  }

  build() {
    Stack() {
      Column() {
        Row() {
          Button('返回')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: 36 })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .onClick(() => {
              this.onBack();
            })
          Text('备份与恢复')
            .fontSize(HosType.title4)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.textColor())
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
          Blank().width(56)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })

        Column() {
          this.backupRow('导出备份', '把书签、替换规则、阅读设置写成 JSON 文件', () => {
            this.doExport();
          })
          this.backupRow('从本应用备份恢复', '导入本应用导出的 JSON 备份', () => {
            this.doImport();
          })
          this.backupRow('从 Android 备份恢复', '导入 Legado 的 ZIP 备份（书架 + 书签 + 规则 + 书源 + 排版）', () => {
            this.doImportAndroid();
          })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 8, bottom: 24 })
        .backgroundColor(HosColors.surface)
        .borderRadius(HosRadius.card)
        .margin({ left: 12, right: 12 })

        Blank()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.bg())

      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(HosColors.emphasize)
          Text('处理中…')
            .fontSize(HosType.body2)
            .fontColor(HosColors.textSecondary)
            .margin({ top: 8 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(HosColors.maskLight)
      }
    }
    .width('100%')
    .height('100%')
  }
}