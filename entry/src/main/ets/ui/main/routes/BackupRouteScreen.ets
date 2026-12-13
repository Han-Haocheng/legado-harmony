import { common } from '@kit.AbilityKit';
import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { Bookmark } from '../../../data/entities/Bookmark';
import { ReplaceRule } from '../../../data/entities/ReplaceRule';
import { AndroidBackupData, BackupService } from '../../../service/BackupService';
import { BookSourceImport, BookSourceImportResult } from '../../../service/BookSourceImport';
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
      await AppModule.replaceRules.deleteAll();
      for (const rule of data.replaceRules) {
        await AppModule.replaceRules.insert(rule);
      }
      // 书与书签都是 INSERT OR REPLACE：bookUrl 唯一、书签主键是 time，
      // 重复导入同一份备份只会覆盖，不会产生重复行。
      //
      // book.group 是分组位掩码（上游 BookGroupDao.kt 的 (groupId & :id) > 0 判定：属于组 1+2 的书
      // group = 3），上游 Restore.kt:133-154 按备份行原样写书、不做任何 id 映射；本端
      // BookGroupDao.insert 现在也原样保留备份 groupId（@Insert(REPLACE) 写主键，BookGroupDao.kt:48-49），
      // 所以这里同样**不映射**：group=3 必须还是 3，按「整值查表」会把它落成 0，多组归属就丢了。
      for (const book of data.books) {
        await AppModule.books.insert(book);
      }
      for (const bookmark of data.bookmarks) {
        await AppModule.bookmarks.insert(bookmark);
      }
      // 划线笔记同样是 INSERT OR REPLACE（主键 time），重复导入同一份备份只会覆盖；
      // bookUrl 已在解析阶段按书名 + 作者补齐（上游经典备份没有这一列）。
      for (const marking of data.markings) {
        await AppModule.markings.insert(marking);
      }
      // 分组整表替换，位置照上游：书表在 Restore.kt:133-154，分组在 Restore.kt:173-175。
      // 上游 replaceAll = BookGroupDao.kt:52-60 的 deleteAll() + insert(*groups)，
      // 不先清表就会留下「本地独有分组」（恢复后成了 本地 ∪ 备份）。
      await AppModule.bookGroups.deleteEverything();
      for (const group of data.groups) {
        await AppModule.bookGroups.insert(group);
      }
      // 书源按 bookSourceUrl 去重：库里已有则整行覆盖（备份里带着源的最新配置），没有才插入。
      // 不做 deleteAll：上游 Restore 对 bookSource.json 的语义就是逐条 insert(REPLACE)，
      // 备份里没有的源（用户后来新增的）必须保留。
      const sourceResult: BookSourceImportResult =
        await BookSourceImport.importList(data.bookSources, AppModule.bookSources);
      // RSS 源逐条 insert(REPLACE)：与书源同一「备份内容为准」语义（上游 rssSourceDao.insert），
      // 不 deleteAll —— 备份里没有的源（用户新增的）必须保留。
      if (data.rssSources.length > 0) {
        await AppModule.rssSources.insertSources(data.rssSources);
      }
      await AppModule.txtTocRules.deleteAll();
      for (const tocRule of data.txtTocRules) {
        await AppModule.txtTocRules.insert(tocRule);
      }
      // readConfig 为 null 表示备份里没有这份配置，此时不能拿默认值覆盖用户当前排版
      if (data.readConfig !== null) {
        await AppModule.settings.saveReadConfig(data.readConfig);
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
        + (data.bookSources.length === 0 ? '' : '、书源 ' + sourceResult.summary())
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