import { ClickableSettingItem, DropdownSettingItem, SettingsGroup, SettingsHintText, SettingsPage, SliderSettingItem, SwitchSettingItem, SettingsTheme } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { MangaSettings } from '../../../help/config/settings/MangaSettings';
import { ReadSettings } from '../../../help/config/settings/ReadSettings';
import { ColorPickerSheet } from '../../theme/ColorPickerSheet';
import { ColorUtils } from '../../common/theme/ColorUtils';

/**
 * 漫画设置页。
 * Kotlin 源: feature/settings/manga/MangaConfigScreen.kt（305 行）+ MangaConfigViewModel.kt（56 行）
 *            + ui/book/manga/config/MangaScrollMode.kt、MangaPageConfig.kt（取值常量）
 *
 * 分组与条目顺序照上游 SearchableSettingsList 的 item(...)：
 *   无标题组：漫画浏览
 *   阅读布局（manga_config_reading）：默认阅读方式 /(条漫时) 默认条漫留白、
 *     /(横屏滚动时) 页面缩放模式 / 宽页处理 /(horizontal) 缩放起始位置 + 双页模式 +（双页非关闭时）三个双页开关 /
 *     隐藏章节首尾提示
 *   阅读操作（manga_config_interaction）：允许双指缩放 / 点击区域翻页 / 长按保存图片 / 音量键翻页 /
 *     （音量键翻页开启时）反转音量键 / 翻页·滚动速度
 *   图片显示（manga_config_images）：滚动动画 / 图片淡入 / 自动页面背景色 /（非自动时）背景色 /
 *     灰度模式 / 墨水屏模式 /（墨水屏开启时）墨水屏阈值
 *   预加载与缓存（manga_config_cache）：预加载当前章图片 / 自动离线缓存 /
 *     （自动离线缓存开启时）共用提示 + 向后·向前预下载 / 下载与缓存（跳下载缓存页）
 *
 * 取值表与默认值照抄上游（值都是整型存盘）：
 *   scrollMode 1..5 = 从左到右 | 从右到左 | 从上到下 | 条漫 | 条漫（间隔）
 *     （MangaScrollMode: PAGE_LEFT_TO_RIGHT=1 / PAGE_RIGHT_TO_LEFT=2 / PAGE_TOP_TO_BOTTOM=3 / WEBTOON=4 / WEBTOON_WITH_GAP=5）
 *   pageScaleType 0..5、widePageMode 0..3、zoomStartPosition 0..3、doublePageMode 0..2（MangaDoublePageMode.OFF=0）
 *   autoPageSpeed 1..15 默认 3、eInkThreshold 0..255 默认 150、webtoonSidePaddingDp 0..45
 *   预下载的两项是**阅读设置**（ReadSettings.preDownloadNum/Prev），不是 MangaSettings：上游走 reading gateway，
 *   这里同样拆成 SettingsGateways.read.update，别写进 manga。
 *   灰度与墨水屏互斥：上游打开一个会把另一个关掉，这里照抄。
 *
 * 与上游的差异：
 *   1) 「背景色」上游打开 ColorPickerSheet；色板与取色器未移植，这里保留行并显示当前色值，点击提示未移植（不硬编颜色值）。
 *   2) 「翻译」组上游依赖 MangaTranslationGateway + AI 数据层（automaticTranslation / ai_config），两者都未就绪，
 *      本页暂不渲染该组；对应 2 条搜索项（manga.manga_translation_automatic_global / manga.ai_config）因此也不入索引，
 *      待 AI 数据层落地再补齐（PORTING.md 有记录）。
 */
@Component
export struct MangaConfigScreen {
  onBack: () => void = () => {};
  /** 上游 onOpenCacheSettings：跳到「下载与缓存」页 */
  onOpenCacheSettings: () => void = () => {};

  /** MangaScrollMode.kt */
  private static readonly SCROLL_LTR: number = 1;
  private static readonly SCROLL_RTL: number = 2;
  private static readonly SCROLL_TOP_TO_BOTTOM: number = 3;
  private static readonly SCROLL_WEBTOON: number = 4;
  private static readonly SCROLL_WEBTOON_GAP: number = 5;
  /** MangaPageConfig.kt MangaDoublePageMode */
  private static readonly DOUBLE_PAGE_OFF: number = 0;

  @State private settings: MangaSettings = SettingsGateways.manga.currentSettings;
  /** 上游 state.nextChapters / previousChapters（来自 ReadSettings） */
  @State private nextChapters: number = 0;
  @State private previousChapters: number = 0;
  @State private pickerVisible: boolean = false;
  @State private pickerInitial: number = 0xFF000000;

  aboutToAppear(): void {
    this.reload();
  }

  private reload(): void {
    this.settings = SettingsGateways.manga.currentSettings;
    const read = SettingsGateways.read.currentSettings;
    this.nextChapters = read.preDownloadNum;
    this.previousChapters = read.preDownloadNumPrev;
  }

  private save(transform: (settings: MangaSettings) => MangaSettings): void {
    SettingsGateways.manga.update(transform);
    this.reload();
  }

  private isWebtoon(): boolean {
    return this.settings.scrollMode === MangaConfigScreen.SCROLL_WEBTOON ||
      this.settings.scrollMode === MangaConfigScreen.SCROLL_WEBTOON_GAP;
  }

  private isHorizontal(): boolean {
    return this.settings.scrollMode === MangaConfigScreen.SCROLL_LTR ||
      this.settings.scrollMode === MangaConfigScreen.SCROLL_RTL;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  /** 上游把 Int 值以字符串交给 DropdownListSettingItem，这里保持一致 */
  private intValues(from: number, to: number): string[] {
    const values: string[] = [];
    for (let value: number = from; value <= to; value++) {
      values.push(value.toString());
    }
    return values;
  }

  private numberText(value: number): string {
    return Math.round(value).toString();
  }

  /** 上游 AccentColorButton 显示的当前背景色（ARGB 整型；与封面页同一套色值格式） */
  private backgroundColorText(): string {
    return ColorUtils.toHex(this.settings.background);
  }

  /** 取色器浮层：挂在 SettingsPage 上，不改页面布局 */
  @Builder
  colorPickerOverlay() {
    ColorPickerSheet({
      show: this.pickerVisible,
      initialColor: this.pickerInitial,
      surfaceColor: SettingsTheme.surfaceLow(),
      onSurfaceColor: SettingsTheme.text(),
      accentColor: SettingsTheme.accent(),
      containerColor: SettingsTheme.container(),
      outlineVariantColor: SettingsTheme.outline(),
      errorColor: SettingsTheme.danger(),
      onDismiss: () => {
        this.pickerVisible = false;
      },
      onColorSelected: (argb: number) => {
        this.save((current: MangaSettings): MangaSettings => {
          const next: MangaSettings = current.clone();
          next.background = argb;
          return next;
        });
      }
    })
  }

  build() {
    Column() {
    SettingsPage({ title: '漫画设置', onBack: () => { this.onBack(); } }) {
      SettingsGroup() {
        SwitchSettingItem({
          title: '漫画浏览',
          checked: this.settings.showMangaUi,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.showMangaUi = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '阅读布局' }) {
        DropdownSettingItem({
          title: '默认阅读方式',
          description: '未单独设置的漫画生效',
          selectedValue: this.settings.scrollMode.toString(),
          displayEntries: ['从左到右', '从右到左', '从上到下', '条漫', '条漫（间隔）'],
          entryValues: ['1', '2', '3', '4', '5'],
          onValueChange: (value: string) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.scrollMode = Number.parseInt(value, 10);
              return next;
            });
          }
        })
        if (this.isWebtoon()) {
          SliderSettingItem({
            title: '默认条漫留白',
            value: this.settings.webtoonSidePaddingDp,
            defaultValue: 0,
            min: 0,
            max: 45,
            step: 1,
            formatValue: (value: number): string => this.numberText(value),
            onValueChange: (value: number) => {
              this.save((current: MangaSettings): MangaSettings => {
                const next: MangaSettings = current.clone();
                next.webtoonSidePaddingDp = Math.round(value);
                return next;
              });
            }
          })
        } else {
          DropdownSettingItem({
            title: '页面缩放模式',
            selectedValue: this.settings.pageScaleType.toString(),
            displayEntries: ['适应屏幕', '拉伸', '适应宽度', '适应高度', '原始尺寸', '智能适应'],
            entryValues: ['0', '1', '2', '3', '4', '5'],
            onValueChange: (value: string) => {
              this.save((current: MangaSettings): MangaSettings => {
                const next: MangaSettings = current.clone();
                next.pageScaleType = Number.parseInt(value, 10);
                return next;
              });
            }
          })
          DropdownSettingItem({
            title: '宽页处理',
            selectedValue: this.settings.widePageMode.toString(),
            displayEntries: ['普通适应', '适应宽度', '旋转后适应', '拆分为左右半页'],
            entryValues: ['0', '1', '2', '3'],
            onValueChange: (value: string) => {
              this.save((current: MangaSettings): MangaSettings => {
                const next: MangaSettings = current.clone();
                next.widePageMode = Number.parseInt(value, 10);
                return next;
              });
            }
          })
          if (this.isHorizontal()) {
            DropdownSettingItem({
              title: '缩放起始位置',
              selectedValue: this.settings.zoomStartPosition.toString(),
              displayEntries: ['自动', '左侧', '右侧', '居中'],
              entryValues: this.intValues(0, 3),
              onValueChange: (value: string) => {
                this.save((current: MangaSettings): MangaSettings => {
                  const next: MangaSettings = current.clone();
                  next.zoomStartPosition = Number.parseInt(value, 10);
                  return next;
                });
              }
            })
            DropdownSettingItem({
              title: '双页模式',
              selectedValue: this.settings.doublePageMode.toString(),
              displayEntries: ['关闭', '仅横屏', '始终'],
              entryValues: this.intValues(0, 2),
              onValueChange: (value: string) => {
                this.save((current: MangaSettings): MangaSettings => {
                  const next: MangaSettings = current.clone();
                  next.doublePageMode = Number.parseInt(value, 10);
                  return next;
                });
              }
            })
            if (this.settings.doublePageMode !== MangaConfigScreen.DOUBLE_PAGE_OFF) {
              SwitchSettingItem({
                title: '章节封面保持单页',
                checked: this.settings.doublePageCoverSingle,
                onCheckedChange: (value: boolean) => {
                  this.save((current: MangaSettings): MangaSettings => {
                    const next: MangaSettings = current.clone();
                    next.doublePageCoverSingle = value;
                    return next;
                  });
                }
              })
              SwitchSettingItem({
                title: '反转双页顺序',
                checked: this.settings.doublePageInvert,
                onCheckedChange: (value: boolean) => {
                  this.save((current: MangaSettings): MangaSettings => {
                    const next: MangaSettings = current.clone();
                    next.doublePageInvert = value;
                    return next;
                  });
                }
              })
              SwitchSettingItem({
                title: '双页错位一页',
                checked: this.settings.doublePageShift,
                onCheckedChange: (value: boolean) => {
                  this.save((current: MangaSettings): MangaSettings => {
                    const next: MangaSettings = current.clone();
                    next.doublePageShift = value;
                    return next;
                  });
                }
              })
            }
          }
        }
        SwitchSettingItem({
          title: '隐藏章节首尾提示',
          checked: this.settings.hideTitle,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.hideTitle = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '阅读操作' }) {
        SwitchSettingItem({
          title: '允许双指缩放',
          checked: !this.settings.disableMangaScale,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.disableMangaScale = !value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '点击区域翻页',
          checked: !this.settings.disableClickScroll,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.disableClickScroll = !value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '长按保存图片',
          checked: this.settings.longClick,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.longClick = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '音量键翻页',
          checked: this.settings.volumeKeyPage,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.volumeKeyPage = value;
              return next;
            });
          }
        })
        if (this.settings.volumeKeyPage) {
          SwitchSettingItem({
            title: '反转音量键',
            checked: this.settings.reverseVolumeKeyPage,
            onCheckedChange: (value: boolean) => {
              this.save((current: MangaSettings): MangaSettings => {
                const next: MangaSettings = current.clone();
                next.reverseVolumeKeyPage = value;
                return next;
              });
            }
          })
        }
        SliderSettingItem({
          title: '翻页/滚动速度',
          value: this.settings.autoPageSpeed,
          defaultValue: 3,
          min: 1,
          max: 15,
          step: 1,
          formatValue: (value: number): string => this.numberText(value),
          onValueChange: (value: number) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.autoPageSpeed = Math.round(value);
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '图片显示' }) {
        SwitchSettingItem({
          title: '滚动动画',
          checked: !this.settings.disableMangaScrollAnimation,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.disableMangaScrollAnimation = !value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '图片淡入',
          checked: !this.settings.disableMangaCrossFade,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.disableMangaCrossFade = !value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '自动页面背景色',
          checked: this.settings.autoBackground,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.autoBackground = value;
              return next;
            });
          }
        })
        if (!this.settings.autoBackground) {
          ClickableSettingItem({
            title: '背景色',
            option: this.backgroundColorText(),
            onClickAction: () => {
              // 上游 ColorPickerSheet(show, initialColor = settings.background, ...)
              this.pickerInitial = this.settings.background;
              this.pickerVisible = true;
            }
          })
        }
        SwitchSettingItem({
          title: '灰度模式',
          checked: this.settings.enableGray,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.enableGray = value;
              // 上游：打开灰度时把墨水屏关掉（两者互斥）
              next.enableEInk = value ? false : next.enableEInk;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '墨水屏模式',
          checked: this.settings.enableEInk,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.enableEInk = value;
              next.enableGray = value ? false : next.enableGray;
              return next;
            });
          }
        })
        if (this.settings.enableEInk) {
          SliderSettingItem({
            title: '墨水屏阈值',
            value: this.settings.eInkThreshold,
            defaultValue: 150,
            min: 0,
            max: 255,
            step: 1,
            formatValue: (value: number): string => this.numberText(value),
            onValueChange: (value: number) => {
              this.save((current: MangaSettings): MangaSettings => {
                const next: MangaSettings = current.clone();
                next.eInkThreshold = Math.round(value);
                return next;
              });
            }
          })
        }
      }

      SettingsGroup({ title: '预加载与缓存' }) {
        SwitchSettingItem({
          title: '预加载当前章图片',
          checked: this.settings.preDownloadNum > 0,
          onCheckedChange: (value: boolean) => {
            // 上游：开启时置 10、关闭时置 0（不是 1/0）
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.preDownloadNum = value ? 10 : 0;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '自动离线缓存',
          checked: this.settings.autoOfflineCache,
          onCheckedChange: (value: boolean) => {
            this.save((current: MangaSettings): MangaSettings => {
              const next: MangaSettings = current.clone();
              next.autoOfflineCache = value;
              return next;
            });
          }
        })
        if (this.settings.autoOfflineCache) {
          SettingsHintText({ text: '章节数量与正文阅读共用' })
          SliderSettingItem({
            title: '向后预下载',
            value: this.nextChapters,
            defaultValue: 0,
            min: 0,
            max: 100,
            step: 1,
            formatValue: (value: number): string => this.numberText(value),
            onValueChange: (value: number) => {
              // 上游走 reading gateway，并 coerceIn(0, 100)
              SettingsGateways.read.update((current: ReadSettings): ReadSettings => {
                const next: ReadSettings = current.clone();
                next.preDownloadNum = Math.min(Math.max(Math.round(value), 0), 100);
                return next;
              });
              this.reload();
            }
          })
          SliderSettingItem({
            title: '向前预下载',
            value: this.previousChapters,
            defaultValue: 0,
            min: 0,
            max: 100,
            step: 1,
            formatValue: (value: number): string => this.numberText(value),
            onValueChange: (value: number) => {
              SettingsGateways.read.update((current: ReadSettings): ReadSettings => {
                const next: ReadSettings = current.clone();
                next.preDownloadNumPrev = Math.min(Math.max(Math.round(value), 0), 100);
                return next;
              });
              this.reload();
            }
          })
        }
        ClickableSettingItem({
          title: '下载与缓存',
          onClickAction: () => {
            this.onOpenCacheSettings();
          }
        })
      }
      }
    }
    .width('100%')
    .height('100%')
    .overlay(this.colorPickerOverlay())
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const MANGA_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('manga.show_manga_ui', '漫画浏览', '', ''),
  new SettingSpec('manga.manga_config_default_mode', '默认阅读方式', '阅读布局', '未单独设置的漫画生效'),
  new SettingSpec('manga.manga_config_default_padding', '默认条漫留白', '阅读布局', ''),
  new SettingSpec('manga.manga_reader_scale_type', '页面缩放模式', '阅读布局', ''),
  new SettingSpec('manga.manga_reader_wide_page', '宽页处理', '阅读布局', ''),
  new SettingSpec('manga.manga_reader_zoom_start', '缩放起始位置', '阅读布局', ''),
  new SettingSpec('manga.manga_reader_double_page', '双页模式', '阅读布局', ''),
  new SettingSpec('manga.manga_reader_double_page_cover_single', '章节封面保持单页', '阅读布局', ''),
  new SettingSpec('manga.manga_reader_double_page_invert', '反转双页顺序', '阅读布局', ''),
  new SettingSpec('manga.manga_reader_double_page_shift', '双页错位一页', '阅读布局', ''),
  new SettingSpec('manga.manga_reader_hide_edge_prompt', '隐藏章节首尾提示', '阅读布局', ''),
  new SettingSpec('manga.manga_reader_pinch_zoom', '允许双指缩放', '阅读操作', ''),
  new SettingSpec('manga.manga_reader_tap_turn', '点击区域翻页', '阅读操作', ''),
  new SettingSpec('manga.manga_reader_long_press_save', '长按保存图片', '阅读操作', ''),
  new SettingSpec('manga.manga_reader_volume_page', '音量键翻页', '阅读操作', ''),
  new SettingSpec('manga.manga_reader_reverse_volume', '反转音量键', '阅读操作', ''),
  new SettingSpec('manga.manga_reader_auto_speed', '翻页/滚动速度', '阅读操作', ''),
  new SettingSpec('manga.manga_reader_scroll_animation', '滚动动画', '图片显示', ''),
  new SettingSpec('manga.manga_reader_image_fade', '图片淡入', '图片显示', ''),
  new SettingSpec('manga.manga_reader_auto_background', '自动页面背景色', '图片显示', ''),
  new SettingSpec('manga.background_color', '背景色', '图片显示', ''),
  new SettingSpec('manga.manga_reader_grayscale', '灰度模式', '图片显示', ''),
  new SettingSpec('manga.manga_reader_eink', '墨水屏模式', '图片显示', ''),
  new SettingSpec('manga.manga_reader_eink_threshold', '墨水屏阈值', '图片显示', ''),
  new SettingSpec('manga.manga_reader_preload_chapter', '预加载当前章图片', '预加载与缓存', ''),
  new SettingSpec('manga.manga_reader_auto_offline_cache', '自动离线缓存', '预加载与缓存', ''),
  new SettingSpec('manga.pre_download', '向后预下载', '预加载与缓存', ''),
  new SettingSpec('manga.pre_download_prev', '向前预下载', '预加载与缓存', ''),
  new SettingSpec('manga.download_cache_config', '下载与缓存', '预加载与缓存', ''),
];
