import { HosFontScale } from '../../theme/HosTokens';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { ReadSettings } from '../../../help/config/settings/ReadSettings';
import { SecondaryPage, SettingsGroup, SettingsHintText, NavRow, SwitchRow, SettingsTheme, AppToast } from '../../common';
import { BubblePackageManager, BubblePackageConfig, BubblePackageEntry } from '../../../help/config/BubblePackageManager';
import { AppModule } from '../../../di/AppModule';

/**
 * 段评气泡设置页。
 * Kotlin 源: ui/config/bubble/BubbleConfigScreen.kt（577 行）+ BubbleConfigViewModel.kt（204 行）
 *            + BubbleConfigContract.kt + BubblePreviewCache.kt（111 行）
 *            + help/config/BubblePackageManager.kt（513 行，已移植：help/config/BubblePackageManager.ets）
 *
 * 【渲染边界】上游这 577 行里绝大部分是「气泡包列表 + 每个包的预览/应用/编辑/删除/导出 + 导入弹窗」，
 * 数据全部来自 BubblePackageManager（目录枚举 + 内置包 + SVG 模板解析 + 预览位图缓存）。管理器已接入，
 * 列表行/应用/编辑/导出/导入等交互仍属视图面待补（本页只落地计数与既有开关，不编造包数据）：
 *   已渲染：说明文案（bubble_config_summary）、强制使用软件气泡开关（ReadSettings.forceSoftwareParagraphBubble，
 *     与上游 BubbleSettings 同源，走 read gateway）、空状态（bubble_empty，上游本来就有 entries 为空的这一支）、
 *     手动创建（bubble_add_manual，走 BubblePackageManager.addOrUpdate 落目录与清单）、模板占位符帮助（bubble_help_*，纯文案）。
 *   不渲染：气泡包列表行、应用/编辑/导出/删除、导入（URL/文件）、新建向导的模板写入、缩略图缓存
 *     —— 全部依赖 BubblePackageManager，没有就不编造包数据。
 */
@Component
export struct BubbleConfigScreen {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  /** 上游模板占位符里的美元符号：ArkTS 单引号串里直接写也能用，但拆出来避免和模板字符串混淆 */
  private static readonly DOLLAR: string = '$';

  onBack: () => void = () => {};
  @State private settings: ReadSettings = SettingsGateways.read.currentSettings;
  /** 上游 BubbleHelpGroup 的 expanded */
  @State private helpExpanded: boolean = false;
  /** 本地气泡包数量（来自 BubblePackageManager.loadEntries()，内置包固定 1 个） */
  @State private localPackageCount: number = 0;

  aboutToAppear(): void {
    this.reload();
    this.loadBubblePackages();
  }

  private loadBubblePackages(): void {
    BubblePackageManager.configure(AppModule.context.filesDir);
    BubblePackageManager.loadEntries()
      .then((entries: BubblePackageEntry[]) => {
        this.localPackageCount = Math.max(0, entries.length - 1);
      })
      .catch((error: Error) => {
        this.localPackageCount = 0;
      });
  }

  private reload(): void {
    this.settings = SettingsGateways.read.currentSettings;
  }


  /** 上游 bubble_help_summary = "${num} 与 ${color} 怎么用"（这里用拼接写死美元符，避免转义歧义） */
  private helpSummary(): string {
    return BubbleConfigScreen.DOLLAR + '{num} 与 ' + BubbleConfigScreen.DOLLAR + '{color} 怎么用';
  }

  /** 上游 bubble_help_body：模板占位符怎么被替换 */
  private helpBody(): string {
    const dollar: string = BubbleConfigScreen.DOLLAR;
    return '书源把段评入口写成 <img src="dp:12,{...}">，其中的 12 会替换模板里的 '
      + dollar + '{num}；' + dollar + '{color} 会被替换成上面配置的颜色（status=emphasis 时用强调色）。'
      + '气泡包还可以把图片、字体放在 assets/ 下，用 asset://名称 引用。';
  }

  build() {
    SecondaryPage({ title: '段评气泡', onBack: () => { this.onBack(); } }) {
      Column() {
        Text('段评气泡把书源里的段评数字转成原生 SVG 气泡。点一下某个样式即可应用。')
          .fontSize(HosFontScale.px(12))
          .fontColor(SettingsTheme.subText())
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 4, bottom: 4 })

      SettingsGroup() {
        SwitchRow({
          title: '强制使用软件气泡',
          description: '识别正文图片形式的段评入口，并使用当前气泡样式渲染',
          checked: this.settings.forceSoftwareParagraphBubble,
          onCheckedChange: (value: boolean) => {
            SettingsGateways.read.update((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.forceSoftwareParagraphBubble = value;
              return next;
            });
            this.reload();
          }
        })
      }

      Column() {
        Text('还没有气泡样式')
          .fontSize(HosFontScale.px(14))
          .fontColor(SettingsTheme.subText())
          .width('100%')
          .textAlign(TextAlign.Start)
        Text('（气泡包管理器已接入：内置包 1 个 + 本地 ' + this.localPackageCount + ' 个）')
          .fontSize(HosFontScale.px(12))
          .fontColor(SettingsTheme.subText())
          .width('100%')
          .textAlign(TextAlign.Start)
          .margin({ top: 6 })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 16, bottom: 16 })

      SettingsGroup() {
        NavRow({
          title: '手动创建',
          description: '以内置气泡为起点改它的 SVG 模板',
          onClickAction: () => {
            // 上游 StartCreate：以内置包为模板新建目录（编辑向导属视图面，这里只落目录 + 清单）
            BubblePackageManager.configure(AppModule.context.filesDir);
            const config: BubblePackageConfig = BubblePackageManager.builtinConfig();
            config.dirName = '';
            config.name = '段评气泡';
            try {
              BubblePackageManager.addOrUpdate(config);
              this.loadBubblePackages();
            } catch (error) {
              AppToast.show('创建失败：' + (error as Error).message);
            }
          }
        })
      }

      SettingsGroup() {
        NavRow({
          title: '模板占位符',
          description: this.helpSummary(),
          onClickAction: () => {
            this.helpExpanded = !this.helpExpanded;
          }
        })
        if (this.helpExpanded) {
          Column() {
            Text(this.helpBody())
              .fontSize(HosFontScale.px(12))
              .fontColor(SettingsTheme.subText())
              .width('100%')
              .textAlign(TextAlign.Start)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 12 })
        }
      }

      SettingsHintText({ text: '气泡包的导入/编辑/删除待 BubblePackageManager 移植' })
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const BUBBLE_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('bubble.bubble_force_software', '强制使用软件气泡', '',
    '识别正文图片形式的段评入口，并使用当前气泡样式渲染'),
  new SettingSpec('bubble.bubble_add_manual', '手动创建', '', '以内置气泡为起点改它的 SVG 模板'),
];