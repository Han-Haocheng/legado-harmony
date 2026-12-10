/**
 * 漫画阅读设置面板 —— 上游 ui/book/manga/MangaSettingsPanel.kt（909 行）的分类与控件逐项搬运，
 * 但只保留本端真的能生效的项（PORTING.md「设置项对照」有全量表）。
 *
 * 分类照抄上游 5 类：阅读 / 页脚 / 菜单 / 滤镜 / 自动阅读。
 *  - 阅读：滚动模式、页面缩放、缩放起始位置、宽页模式、双页模式（+封面单页/反转/错位）、
 *    禁用双指缩放、禁用滚动动画、禁用交叉淡入、禁止点击滚动、长按、自动背景、侧边距；
 *  - 页脚：隐藏页脚/章节名/页码/进度（上游存 footerConfig JSON；本端已接线，跨会话保持，见 PORTING.md §4.3）；
 *  - 菜单：隐藏书名；菜单配色/玻璃/浮动条等需要 Material3 动态取色与模糊，按「占位」禁用并给出原因；
 *  - 滤镜：灰度、墨水屏（阈值）、红/绿/蓝/透明度/亮度 —— 通过 drawing.ColorFilter 矩阵真实生效；
 *  - 自动阅读：每页停留秒数。
 *
 * 不支持区：翻译 / OCR / 气泡遮罩修复。上游依赖 ONNX Runtime + ML Kit + Paddle 模型，
 * 鸿蒙 SDK 无这些运行时（详见 PORTING.md「能力边界」）；这里只展示禁用入口 + 原因，不做假开关。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import {
  MangaReaderSettings,
  MangaReaderSettingsCategory,
  MangaReaderSettingKey
} from './MangaReaderContract';
import {
  MangaDoublePageMode,
  MangaPageScaleType,
  MangaScrollMode,
  MangaWidePageMode,
  MangaZoomStartPosition
} from './config/MangaReaderConfig';
import { HosType, HosRadius } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

const CATEGORY_TITLES: string[] = ['阅读', '页脚', '菜单', '滤镜', '自动阅读'];

@Component
export struct MangaSettingsView {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop theme: number = ReadTheme.LIGHT;
  @Prop settings: MangaReaderSettings = new MangaReaderSettings();
  @Prop category: number = MangaReaderSettingsCategory.READING;
  onCategory: (category: number) => void = () => {};
  onBool: (key: string, value: boolean) => void = () => {};
  onNumber: (key: string, value: number) => void = () => {};
  onClose: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  private categoryIndex(): number {
    const list: number[] = [
      MangaReaderSettingsCategory.READING,
      MangaReaderSettingsCategory.FOOTER,
      MangaReaderSettingsCategory.MENU,
      MangaReaderSettingsCategory.FILTER,
      MangaReaderSettingsCategory.AUTO_READ
    ];
    return Math.max(0, list.indexOf(this.category));
  }

  // ------------------------------------------------------------ 复用行

  @Builder
  sectionTitle(text: string) {
    Text(text)
      .width('100%')
      .fontSize(HosType.caption)
      .fontColor(this.colors().subText)
      .margin({ top: 10, bottom: 2 })
  }

  @Builder
  switchRow(label: string, key: string, value: boolean, description: string) {
    Row() {
      Column() {
        Text(label)
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
        if (description.length > 0) {
          Text(description)
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Toggle({ type: ToggleType.Switch, isOn: value })
        .selectedColor(this.colors().accent)
        .accessibilityText(label)
        .onChange((isOn: boolean) => {
          this.onBool(key, isOn);
        })
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }

  @Builder
  valueRow(label: string, valueText: string, description: string) {
    Row() {
      Column() {
        Text(label)
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
        if (description.length > 0) {
          Text(description)
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text(valueText)
        .fontSize(HosType.body2)
        .fontColor(this.colors().accent)
        .accessibilityText(label + '，当前 ' + valueText)
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }

  @Builder
  sliderRow(label: string, key: string, value: number, min: number, max: number, step: number) {
    Column() {
      Row() {
        Text(label)
          .fontSize(HosType.body2)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        Text(value.toString())
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
      }
      .width('100%')
      Slider({ value: value, min: min, max: max, step: step, style: SliderStyle.OutSet })
        .width('100%')
        .selectedColor(this.colors().accent)
        .accessibilityText(label + '，当前 ' + value.toString())
        .onChange((newValue: number) => {
          this.onNumber(key, Math.round(newValue));
        })
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }

  @Builder
  disabledRow(label: string, reason: string) {
    Column() {
      Text(label)
        .width('100%')
        .fontSize(HosType.body2)
        .fontColor(this.colors().subText)
      Text(reason)
        .width('100%')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .margin({ top: 2 })
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .opacity(0.7)
    .accessibilityText(label + '，暂不支持：' + reason)
  }

  // ------------------------------------------------------------ 菜单

  @Builder
  scrollModeMenu() {
    Menu() {
      MenuItem({ content: MangaScrollMode.label(MangaScrollMode.PAGE_LEFT_TO_RIGHT) })
        .onClick(() => {
          this.onNumber(MangaReaderSettingKey.SCROLL_MODE, MangaScrollMode.PAGE_LEFT_TO_RIGHT);
        })
      MenuItem({ content: MangaScrollMode.label(MangaScrollMode.PAGE_RIGHT_TO_LEFT) })
        .onClick(() => {
          this.onNumber(MangaReaderSettingKey.SCROLL_MODE, MangaScrollMode.PAGE_RIGHT_TO_LEFT);
        })
      MenuItem({ content: MangaScrollMode.label(MangaScrollMode.PAGE_TOP_TO_BOTTOM) })
        .onClick(() => {
          this.onNumber(MangaReaderSettingKey.SCROLL_MODE, MangaScrollMode.PAGE_TOP_TO_BOTTOM);
        })
      MenuItem({ content: MangaScrollMode.label(MangaScrollMode.WEBTOON) })
        .onClick(() => {
          this.onNumber(MangaReaderSettingKey.SCROLL_MODE, MangaScrollMode.WEBTOON);
        })
      MenuItem({ content: MangaScrollMode.label(MangaScrollMode.WEBTOON_WITH_GAP) })
        .onClick(() => {
          this.onNumber(MangaReaderSettingKey.SCROLL_MODE, MangaScrollMode.WEBTOON_WITH_GAP);
        })
    }
  }

  @Builder
  scaleTypeMenu() {
    Menu() {
      ForEach([0, 1, 2, 3, 4, 5], (type: number) => {
        MenuItem({ content: MangaPageScaleType.label(type) })
          .onClick(() => {
            this.onNumber(MangaReaderSettingKey.PAGE_SCALE_TYPE, type);
          })
      }, (type: number) => 'scale:' + type.toString())
    }
  }

  @Builder
  zoomStartMenu() {
    Menu() {
      ForEach([0, 1, 2, 3], (position: number) => {
        MenuItem({ content: MangaZoomStartPosition.label(position) })
          .onClick(() => {
            this.onNumber(MangaReaderSettingKey.ZOOM_START_POSITION, position);
          })
      }, (position: number) => 'zoom:' + position.toString())
    }
  }

  @Builder
  widePageMenu() {
    Menu() {
      ForEach([0, 1, 2, 3], (mode: number) => {
        MenuItem({ content: MangaWidePageMode.label(mode) })
          .onClick(() => {
            this.onNumber(MangaReaderSettingKey.WIDE_PAGE_MODE, mode);
          })
      }, (mode: number) => 'wide:' + mode.toString())
    }
  }

  @Builder
  doublePageMenu() {
    Menu() {
      ForEach([0, 1, 2], (mode: number) => {
        MenuItem({ content: MangaDoublePageMode.label(mode) })
          .onClick(() => {
            this.onNumber(MangaReaderSettingKey.DOUBLE_PAGE_MODE, mode);
          })
      }, (mode: number) => 'double:' + mode.toString())
    }
  }

  // ------------------------------------------------------------ 分类内容

  @Builder
  readingContent() {
    Column() {
      Row() {
        this.valueRow('滚动模式', MangaScrollMode.label(this.settings.scrollMode),
          '单页左右/上下、条漫；修改立即生效并写入本书配置')
      }
      .bindMenu(this.scrollModeMenu())
      Row() {
        this.valueRow('页面缩放', MangaPageScaleType.label(this.settings.pageScaleType),
          '适应屏幕/拉伸/适应宽度/适应高度/原始大小/智能适应')
      }
      .bindMenu(this.scaleTypeMenu())
      Row() {
        this.valueRow('缩放起始位置', MangaZoomStartPosition.label(this.settings.zoomStartPosition),
          '放大后视口的初始位置')
      }
      .bindMenu(this.zoomStartMenu())
      Row() {
        this.valueRow('宽页模式', MangaWidePageMode.label(this.settings.widePageMode),
          '宽图（宽高比 > 1）的显示方式；拆分仅在双页时生效')
      }
      .bindMenu(this.widePageMenu())
      Row() {
        this.valueRow('双页显示', MangaDoublePageMode.label(this.settings.doublePageMode),
          '横屏或始终把相邻两页并排（本批仅落配置，渲染未接，见 PORTING.md D1）')
      }
      .bindMenu(this.doublePageMenu())
      this.switchRow('双页封面单页', MangaReaderSettingKey.DOUBLE_PAGE_COVER_SINGLE,
        this.settings.doublePageCoverSingle, '第 0 页不参与配对，避免封面与下一页拼在一起')
      this.switchRow('双页反转', MangaReaderSettingKey.DOUBLE_PAGE_INVERT,
        this.settings.doublePageInvert, '右到左阅读时交换左右页')
      this.switchRow('双页错位', MangaReaderSettingKey.DOUBLE_PAGE_SHIFT,
        this.settings.doublePageShift, '换章后的第一页保持单页，从第二页重新配对')
      this.switchRow('禁用双指缩放', MangaReaderSettingKey.DISABLE_SCALE,
        this.settings.disableScale, '上游默认开启（关闭缩放手势）')
      this.switchRow('禁用滚动动画', MangaReaderSettingKey.DISABLE_SCROLL_ANIMATION,
        this.settings.disableScrollAnimation, '翻页不做动画过渡')
      this.switchRow('禁用交叉淡入', MangaReaderSettingKey.DISABLE_CROSS_FADE,
        this.settings.disableCrossFade, '图片加载完成不做淡入')
      this.switchRow('禁止点击滚动', MangaReaderSettingKey.DISABLE_CLICK_SCROLL,
        this.settings.disableClickScroll, '关闭左右点击翻页，只保留滑动')
      this.switchRow('长按菜单', MangaReaderSettingKey.LONG_PRESS,
        this.settings.longPressEnabled, '长按页面弹出菜单')
      this.switchRow('自动背景', MangaReaderSettingKey.AUTO_BACKGROUND,
        this.settings.autoBackground, '按图片边缘颜色选择背景')
      this.sliderRow('条漫侧边距 (dp)', MangaReaderSettingKey.SIDE_PADDING,
        this.settings.sidePaddingPercent, 0, 40, 1)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  footerContent() {
    Column() {
      Text('页脚开关存在 footerConfig JSON 里（上游 MangaReaderViewModel.updateFooterSetting）：改动会立即写回全局设置，重开书或重启应用后保持。')
        .width('100%')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .padding({ top: 6, bottom: 2 })
      this.switchRow('隐藏页脚', MangaReaderSettingKey.HIDE_FOOTER,
        this.settings.hideFooter, '')
      this.switchRow('隐藏章节名', MangaReaderSettingKey.HIDE_CHAPTER_NAME,
        this.settings.hideChapterName, '页脚左侧章节名')
      this.switchRow('隐藏页码', MangaReaderSettingKey.HIDE_PAGE_NUMBER,
        this.settings.hidePageNumber, '页脚「N/M」')
      this.switchRow('隐藏进度条', MangaReaderSettingKey.HIDE_PROGRESS,
        this.settings.hideProgress, '页脚可拖动的进度条')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  menuContent() {
    Column() {
      this.switchRow('隐藏书名', MangaReaderSettingKey.HIDE_TITLE,
        this.settings.hideMangaTitle, '顶栏只显示章节名')
      this.sectionTitle('菜单样式（依赖 Material3 动态取色 / 模糊）')
      this.disabledRow('顶部栏液态玻璃', '本 SDK 未接入 Material3 动态取色与模糊管线，按规格占位')
      this.disabledRow('底部栏液态玻璃', '同上；菜单底栏保持纯色背景')
      this.disabledRow('底栏浮动 / 模糊 / 紧凑', '同上；底栏固定贴底、无模糊')
      this.disabledRow('菜单配色（tonalSpot 等 7 种）', '同上；菜单配色沿用应用主题')
      this.sectionTitle('点击区域的九宫格动作')
      this.disabledRow('九宫格点击动作（9 项）', '上游 clickActions 存在 MangaReaderSettings；本端未提供编辑入口与位置命中，保留默认行为（左右翻页、中间菜单）')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  filterContent() {
    Column() {
      this.switchRow('灰度', MangaReaderSettingKey.ENABLE_GRAY, this.settings.enableGray,
        '对图片绘制结果做饱和度 0 的矩阵变换')
      this.switchRow('墨水屏模式', MangaReaderSettingKey.ENABLE_EINK, this.settings.enableEInk,
        '开启后灰度矩阵让位于墨水屏处理')
      this.sliderRow('墨水屏阈值', MangaReaderSettingKey.EINK_THRESHOLD,
        this.settings.eInkThreshold, 0, 255, 5)
      this.sectionTitle('颜色滤镜（写入本书 mangaColorFilter）')
      this.sliderRow('红', MangaReaderSettingKey.FILTER_RED, this.settings.filterRed, 0, 255, 5)
      this.sliderRow('绿', MangaReaderSettingKey.FILTER_GREEN, this.settings.filterGreen, 0, 255, 5)
      this.sliderRow('蓝', MangaReaderSettingKey.FILTER_BLUE, this.settings.filterBlue, 0, 255, 5)
      this.sliderRow('透明度', MangaReaderSettingKey.FILTER_ALPHA, this.settings.filterAlpha, 0, 255, 5)
      this.sliderRow('亮度', MangaReaderSettingKey.FILTER_LIGHT, this.settings.filterLight, -255, 255, 5)
      Text('矩阵口径照抄上游 mangaColorMatrix：灰度 = 饱和度 0；红/绿/蓝/透明度 = (255-值)/255 乘到对应行；亮度项上游矩阵未使用，这里只落配置（PORTING.md 已登记）。')
        .width('100%')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .margin({ top: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  autoReadContent() {
    Column() {
      this.sliderRow('每页停留（秒）', MangaReaderSettingKey.AUTO_READ_SPEED,
        this.settings.autoReadSpeed, 1, 30, 1)
      Text('自动阅读在阅读页顶栏/底栏的「自动」按钮开启；开启后按此速度自动翻页，到章末自动进入下一章。')
        .width('100%')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .margin({ top: 4 })
      this.sectionTitle('本 SDK 不支持')
      this.disabledRow('漫画翻译 / OCR / 气泡遮罩修复',
        '上游依赖 ONNX Runtime + ML Kit 文字识别 + Paddle 文本检测模型；鸿蒙 SDK 无 ONNX Runtime 与 ML Kit（MindSpore Lite 存在但需 .ms 模型与转换工具链，仓库内 assets/manga-inpaint 只有许可证）。详见 PORTING.md「能力边界」。')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        Text('阅读设置')
          .layoutWeight(1)
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().text)
        Text('关闭')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText('关闭设置')
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')
      .padding({ bottom: 6 })

      Scroll() {
        Row({ space: KitTheme.spacing.sm }) {
          ForEach(CATEGORY_TITLES, (title: string, index: number) => {
            Text(title)
              .fontSize(HosType.body3)
              .fontColor(this.categoryIndex() === index ? KitTheme.scheme(this.kitRevision).onPrimary : this.colors().text)
              .backgroundColor(this.categoryIndex() === index ? this.colors().accent : this.colors().background)
              .borderRadius(HosRadius.card)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .accessibilityText(title + (this.categoryIndex() === index ? '，已选中' : ''))
              .onClick(() => {
                this.onCategory(index + 1);
              })
          }, (title: string) => title)
        }
        .padding({ right: 8 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      Scroll() {
        Column() {
          if (this.category === MangaReaderSettingsCategory.READING) {
            this.readingContent()
          } else if (this.category === MangaReaderSettingsCategory.FOOTER) {
            this.footerContent()
          } else if (this.category === MangaReaderSettingsCategory.MENU) {
            this.menuContent()
          } else if (this.category === MangaReaderSettingsCategory.FILTER) {
            this.filterContent()
          } else {
            this.autoReadContent()
          }
        }
        .width('100%')
        .padding({ bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .margin({ top: 4 })
    }
    .width('100%')
    .height('82%')
    .padding({ left: 16, right: 16, top: 14 })
    .backgroundColor(this.colors().surface)
    .borderRadius({ topLeft: 16, topRight: 16 })
  }
}
