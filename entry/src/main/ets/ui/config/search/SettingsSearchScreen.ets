import { ConfigNav, ConfigRoutes } from '../ConfigNav';
import { SettingsSearchJump } from '../../widget/components/SearchableSetting';
import { ClickableSettingItem, SettingsGroup, SettingsPage, SettingsTheme } from '../components/SettingItems';
import { HosFontScale } from '../../theme/HosTokens';
import { SettingSearchEntry, SettingsSearchMatcher } from './SettingSpec';
import { SettingsSearchCatalog } from './SettingsSearchCatalog';

/**
 * 搜索设置项。
 * Kotlin 源: feature/settings/search/SettingsSearchScreen.kt（173 行）+ SettingsSearchViewModel.kt（62 行）
 *            + SearchableSettingsList.kt（130 行，本端由各屏的扁平列表直接承担，不需要额外一层）
 *
 * 行为对齐上游：
 *   - 顶栏标题 settings_search_title（搜索设置项），下方是搜索框，占位 settings_search_scope（搜索全部设置）；
 *   - 输入为空时显示 settings_search_prompt（输入名称或关键词，查找设置项），
 *     有输入但没有命中显示 settings_search_empty（没有找到匹配的设置项），
 *     否则显示 settings_search_count（%1$d 项结果）；
 *   - 每条结果显示标题 + path（页面 › 分组或仅页面）+ 说明；
 *   - 点结果：已移植页 → 直接进该页（上游 MainRouteSettingsTarget → 目标页 + 高亮定位）；
 *     未移植页 → 进占位页并显示该屏的上游文件路径（上游是直接跳到实现页）。
 *
 * 与上游的差异（记录，不是改进）：上游点中后会给目标行做 bringIntoView + 高亮闪烁（SettingSearchTarget.kt），
 * 鸿蒙端还没做「滚到该行并闪一下」，现在只做页面级跳转，高亮留 TODO。
 */
@Component
export struct SettingsSearchScreen {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  onBack: () => void = () => {};
  @State private query: string = '';
  @State private results: SettingSearchEntry[] = [];
  /** 索引只在首次进入时构建一次（上游 remember(index) 同义） */
  private entries: SettingSearchEntry[] = [];

  aboutToAppear(): void {
    this.entries = SettingsSearchCatalog.entries(this.getUIContext());
    this.results = SettingsSearchMatcher.search(this.entries, this.query);
  }

  private onQueryChanged(value: string): void {
    this.query = value;
    this.results = SettingsSearchMatcher.search(this.entries, value);
  }

  private statusText(): string {
    if (this.query.trim().length === 0) {
      return '输入名称或关键词，查找设置项';
    }
    if (this.results.length === 0) {
      return '没有找到匹配的设置项';
    }
    return this.results.length.toString() + ' 项结果';
  }

  private open(entry: SettingSearchEntry): void {
    // 未移植页统一是 PENDING 路由：把页面标题与上游文件带过去，由 ConfigHost 渲染占位页
    if (entry.route === ConfigRoutes.PENDING) {
      const page = SettingsSearchCatalog.pageOfRoute(entry.route);
      if (page !== null) {
        ConfigNav.openPending(page.title, page.upstreamFile);
        return;
      }
    }
    // 把「要定位的设置项 id」发给目标页（ui/widget 的 SettingsSearchJump 只读这条请求，
    // id 空间复用 SettingSpec.id；没人 request 时目标页读到空串、不响应）。
    SettingsSearchJump.request(entry.id);
    ConfigNav.push(entry.route);
  }

  build() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(28)
          .fontColor(SettingsTheme.text())
          .width(48)
          .height(48)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.onBack();
          })
        Text('搜索设置项')
          .fontSize(HosFontScale.px(20))
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Row()
          .width(48)
          .height(48)
      }
      .width('100%')
      .height(56)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 4, right: 4 })

      Row() {
        TextInput({ text: this.query, placeholder: '搜索全部设置' })
          .layoutWeight(1)
          .height(44)
          .fontSize(HosFontScale.px(15))
          .caretColor(SettingsTheme.accent())
          .backgroundColor(SettingsTheme.container())
          // 同卡片：浅色档底色与页面同为 #ffffff，用 0.5vp 描边让它可见（Lead 裁决 2 同口径）
          .border({ width: 0.5, color: SettingsTheme.outline() })
          .borderRadius(22)
          .padding({ left: 16, right: 16 })
          .onChange((value: string) => {
            this.onQueryChanged(value);
          })
        if (this.query.length > 0) {
          Text('✕')
            .fontSize(16)
            .fontColor(SettingsTheme.subText())
            .width(36)
            .height(44)
            .textAlign(TextAlign.Center)
            .accessibilityText('清空搜索')
            .onClick(() => {
              this.onQueryChanged('');
            })
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 4, bottom: 8 })

      Text(this.statusText())
        .fontSize(HosFontScale.px(12))
        .fontColor(SettingsTheme.subText())
        .width('100%')
        .padding({ left: 20, right: 20, top: 4, bottom: 8 })

      Scroll() {
        Column() {
          SettingsGroup() {
            ForEach(this.results, (entry: SettingSearchEntry) => {
              ClickableSettingItem({
                title: entry.title,
                description: entry.description,
                option: entry.path,
                onClickAction: () => {
                  this.open(entry);
                }
              })
            }, (entry: SettingSearchEntry) => entry.id)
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
