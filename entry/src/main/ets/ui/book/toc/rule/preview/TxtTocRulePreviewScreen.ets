/**
 * TXT 目录规则预览。上游：ui/book/toc/rule/preview/TxtTocRulePreviewScreen.kt（483 行）
 *   + TxtTocRulePreviewViewModel.kt + TxtTocRulePreviewContract.kt。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar（搜索 / 布局 / 管理）→ SettingsPage + 顶栏动作行
 *   SearchBar（bottomContent）                                  → TextInput（条件显示）
 *   LazyVerticalGrid（2 列）/ LazyColumn                         → Grid / List（切换）
 *   GlassCard + RulePreviewCard（名称 / 示例 / 章数徽标）        → Column 卡片
 *   AppModalBottomSheet（章节预览）                              → bindSheet
 *   RuleEditSheet（名称 / 章节规则 / 示例 / 卷规则）             → 页内浮层 + TextInput × 4
 *   AppCircularProgressIndicator / toastOnUi                     → 加载态 / promptAction
 *
 * 功能点清单：
 *   [x] 1. 列出全部 TXT 目录规则（名称 / 示例 / 命中章数）
 *   [x] 2. 逐条规则对本书正文试算章数（规则正则编译失败 = 0，不崩）
 *   [x] 3. 网格 / 列表两种布局切换
 *   [x] 4. 规则名 / 规则内容搜索过滤
 *   [x] 5. 点击规则：选中 + 打开章节预览弹层
 *   [x] 6. 章节弹层：命中章节标题列表 + 「应用」+「编辑」
 *   [x] 7. 应用规则：写 book.tocUrl 并落库（BookDao.update）
 *   [x] 8. 编辑规则（名称/章节规则/示例/卷规则）并 upsert 落库
 *   [x] 9. 当前规则标记（与 book.tocUrl 相同的规则高亮）
 *   [ ] 10. 规则管理的完整编辑页：不可用（本页只做 upsert，重排/批量启用/删除走打开的管理页）
 *   [ ] 11. 全文件流式扫描：部分不可用（见下）
 *
 * 不可用 / 语义偏差（如实标注）：
 *   · 流式扫描：上游按 512KB 块边读边扫、支持任意大小 TXT；本端一次性读入内存（上限 32MB），
 *     超过上限时只预览前 32MB 并明确提示，不静默截断。规则命中数因此可能小于真实值（大文件）。
 *   · 卷规则（volumeRule）：上游在本页只存字段、不参与预览（TxtTocRuleSelector 同口径），本端一致。
 *   · 「管理」入口：跳到既有 TXT 目录规则管理页（ROUTE_TXT_TOC_RULE），本页不重复实现管理动作。
 *   · 正则方言：用 utils/JavaRegexCompat.compileRuleRegex（Java 正则 → JS RegExp 适配）；
 *     编译失败视为无效规则（0 章），与上游 onInvalidPattern 的「记日志、继续下一条」一致。
 *
 * 数据：AppModule.txtTocRuleRepository（真实仓储，内置规则 + 用户规则）、AppModule.book（BookDao）、
 *   正文来自 book.bookUrl 指向的本地文件。不新造数据层。
 */
import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { AppModule } from '../../../../../di/AppModule';
import { Book } from '../../../../../data/entities/Book';
import { TxtTocRule } from '../../../../../data/entities/TxtTocRule';
import { compileRuleRegex } from '../../../../../utils/JavaRegexCompat';
import { HosColors } from '../../../../../ui/theme/HosTokens';
import { SettingsHintText, SettingsPage, SettingsTheme } from '../../../../config/components/SettingItems';
import { Logger } from '../../../../../utils/AppLog';
import { HosFontPx, HosRadius, HosSpacing } from '../../../../theme/HosTokens';

const MAX_READ_BYTES: number = 32 * 1024 * 1024;
const MAX_TITLES: number = 500;

class RulePreviewItem {
  readonly rule: TxtTocRule;
  readonly chapterCount: number;
  readonly titles: string[];

  constructor(rule: TxtTocRule, chapterCount: number, titles: string[]) {
    this.rule = rule;
    this.chapterCount = chapterCount;
    this.titles = titles;
  }
}

@Component
export struct TxtTocRulePreviewScreen {
  @Prop bookUrl: string = '';
  /** 上游 currentTocRegex：当前已生效的规则（高亮用） */
  @Prop currentTocRegex: string = '';
  onBack: () => void = () => {};
  onApplied: () => void = () => {};
  onOpenManage: () => void = () => {};

  @State private loading: boolean = true;
  @State private items: RulePreviewItem[] = [];
  @State private searchQuery: string = '';
  @State private showSearch: boolean = false;
  @State private gridLayout: boolean = true;
  @State private selectedRule: string = '';
  @State private sheetVisible: boolean = false;
  @State private sheetIndex: number = -1;
  @State private editVisible: boolean = false;
  @State private editId: number = 0;
  @State private editName: string = '';
  @State private editChapterRule: string = '';
  @State private editExample: string = '';
  @State private editVolumeRule: string = '';
  @State private errorText: string = '';

  private book: Book | null = null;
  private text: string = '';
  private truncated: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      const book: Book | null = await AppModule.book.getBook(this.bookUrl);
      if (book === null) {
        this.errorText = '找不到这本书：' + this.bookUrl;
        this.loading = false;
        return;
      }
      this.book = book;
      this.selectedRule = this.currentTocRegex.length > 0 ? this.currentTocRegex : book.tocUrl;
      this.text = await this.readText(book);
      const rules: TxtTocRule[] = await AppModule.txtTocRuleRepository.all();
      const items: RulePreviewItem[] = [];
      for (const rule of rules) {
        if (!rule.enable) {
          continue;
        }
        items.push(this.previewOf(rule));
      }
      this.items = items;
      this.loading = false;
    } catch (error) {
      this.loading = false;
      this.errorText = '读取失败：' + (error as Error).message;
      Logger.error('TxtTocRulePreviewScreen.load failed: ' + (error as Error).message);
    }
  }

  private async readText(book: Book): Promise<string> {
    const file = await fileIo.open(book.bookUrl, fileIo.OpenMode.READ_ONLY);
    try {
      const stat = await fileIo.stat(file.fd);
      const size: number = Math.min(stat.size, MAX_READ_BYTES);
      this.truncated = stat.size > MAX_READ_BYTES;
      if (size <= 0) {
        return '';
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const read: number = await fileIo.read(file.fd, buffer, { offset: 0, length: size });
      const bytes: Uint8Array = new Uint8Array(buffer.slice(0, read));
      const charset: string = book.charset === null || book.charset.length === 0 ? 'utf-8' : book.charset;
      try {
        return util.TextDecoder.create(charset).decodeToString(bytes);
      } catch (decodeError) {
        Logger.warn('TxtTocRulePreviewScreen charset ' + charset + ' failed, fallback utf-8');
        return util.TextDecoder.create('utf-8').decodeToString(bytes);
      }
    } finally {
      await fileIo.close(file);
    }
  }

  /** 试算：编译规则正则，扫正文取命中章节标题（上限 MAX_TITLES，计数不设上限） */
  private previewOf(rule: TxtTocRule): RulePreviewItem {
    const pattern: RegExp | null = compileRuleRegex(rule.chapterRule);
    if (pattern === null) {
      return new RulePreviewItem(rule, 0, []);
    }
    const titles: string[] = [];
    let count: number = 0;
    try {
      pattern.lastIndex = 0;
      let match = pattern.exec(this.text);
      while (match !== null) {
        const title: string = match[0].trim();
        if (title.length > 0) {
          count++;
          if (titles.length < MAX_TITLES) {
            titles.push(title);
          }
        }
        if (match.index === pattern.lastIndex) {
          pattern.lastIndex = pattern.lastIndex + 1;
        }
        if (count > 100000) {
          break;
        }
        match = pattern.exec(this.text);
      }
    } catch (error) {
      Logger.warn('TxtTocRulePreviewScreen preview failed: ' + (error as Error).message);
      return new RulePreviewItem(rule, 0, []);
    }
    return new RulePreviewItem(rule, count, titles);
  }

  private filtered(): RulePreviewItem[] {
    const keyword: string = this.searchQuery.trim().toLowerCase();
    if (keyword.length === 0) {
      return this.items;
    }
    const out: RulePreviewItem[] = [];
    for (const item of this.items) {
      const hay: string = (item.rule.name + ' ' + item.rule.chapterRule + ' '
        + (item.rule.example === null ? '' : item.rule.example)).toLowerCase();
      if (hay.indexOf(keyword) >= 0) {
        out.push(item);
      }
    }
    return out;
  }

  private sheetItem(): RulePreviewItem | null {
    if (this.sheetIndex < 0 || this.sheetIndex >= this.items.length) {
      return null;
    }
    return this.items[this.sheetIndex];
  }

  private openSheet(item: RulePreviewItem): void {
    this.selectedRule = item.rule.chapterRule;
    this.sheetIndex = this.items.indexOf(item);
    this.sheetVisible = true;
  }

  private openEdit(rule: TxtTocRule): void {
    this.editId = rule.id;
    this.editName = rule.name;
    this.editChapterRule = rule.chapterRule;
    this.editExample = rule.example === null ? '' : rule.example;
    this.editVolumeRule = rule.volumeRule;
    this.editVisible = true;
  }

  private async applyRule(rule: TxtTocRule): Promise<void> {
    const book: Book | null = this.book;
    if (book === null) {
      return;
    }
    try {
      book.tocUrl = rule.chapterRule;
      await AppModule.book.update([book]);
      this.selectedRule = rule.chapterRule;
      this.toast('已应用规则：' + rule.name);
      this.sheetVisible = false;
      this.onApplied();
    } catch (error) {
      this.toast('应用失败：' + (error as Error).message);
    }
  }

  private async saveEdit(): Promise<void> {
    if (this.editChapterRule.trim().length === 0) {
      this.toast('章节规则不能为空');
      return;
    }
    const rule: TxtTocRule = new TxtTocRule(this.editId, this.editName, this.editChapterRule,
      this.editVolumeRule, this.editExample, -1, true);
    try {
      await AppModule.txtTocRuleRepository.insert([rule]);
      this.editVisible = false;
      this.toast('已保存，正在重算…');
      await this.load();
    } catch (error) {
      this.toast('保存失败：' + (error as Error).message);
    }
  }

  // ------------------------------------------------------------ 视图

  @Builder
  ruleCard(item: RulePreviewItem) {
    Column() {
      Row() {
        Text(item.rule.name)
          .fontSize(HosFontPx.subtitle2)
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(item.chapterCount.toString() + ' 章')
          .fontSize(HosFontPx.caption)
          .fontColor(SettingsTheme.accent())
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .borderRadius(HosRadius.icon)
          .backgroundColor(SettingsTheme.surfaceLow())
      }
      .width('100%')
      if (item.rule.example !== null && item.rule.example.length > 0) {
        Text(item.rule.example)
          .fontSize(HosFontPx.caption)
          .fontColor(SettingsTheme.subText())
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 4 })
      }
      Text(item.rule.chapterRule)
        .fontSize(HosFontPx.caption)
        .fontColor(SettingsTheme.subText())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 4 })
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(HosSpacing.sm)
    .borderRadius(HosRadius.grid)
    .backgroundColor(SettingsTheme.container())
    .border({
      width: item.rule.chapterRule === this.selectedRule ? 1.5 : 0.5,
      color: item.rule.chapterRule === this.selectedRule
        ? SettingsTheme.accent() : SettingsTheme.outline()
    })
    .onClick(() => {
      this.openSheet(item);
    })
  }

  @Builder
  chapterSheet() {
    Column() {
      Row() {
        Text(this.sheetItem() === null ? '' : (this.sheetItem() as RulePreviewItem).rule.name)
          .fontSize(HosFontPx.body1)
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .layoutWeight(1)
        Text('编辑')
          .fontSize(HosFontPx.body3)
          .fontColor(SettingsTheme.accent())
          .padding(HosSpacing.sm)
          .onClick(() => {
            const item: RulePreviewItem | null = this.sheetItem();
            if (item !== null) {
              this.sheetVisible = false;
              this.openEdit(item.rule);
            }
          })
        Text('应用')
          .fontSize(HosFontPx.body3)
          .fontColor(SettingsTheme.accent())
          .padding(HosSpacing.sm)
          .onClick(() => {
            const item: RulePreviewItem | null = this.sheetItem();
            if (item !== null) {
              this.applyRule(item.rule);
            }
          })
      }
      .width('100%')
      .padding({ left: 8, right: 4, bottom: 4 })

      if (this.sheetItem() === null || (this.sheetItem() as RulePreviewItem).titles.length === 0) {
        SettingsHintText({ text: '这条规则在本书没有命中章节。' })
      } else {
        List() {
          ForEach((this.sheetItem() as RulePreviewItem).titles, (title: string, index: number) => {
            ListItem() {
              Row() {
                Text((index + 1).toString())
                  .fontSize(HosFontPx.caption)
                  .fontColor(SettingsTheme.subText())
                  .width(40)
                  .textAlign(TextAlign.End)
                Text(title)
                  .fontSize(HosFontPx.body3)
                  .fontColor(SettingsTheme.text())
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                  .margin({ left: 8 })
              }
              .width('100%')
              .padding({ top: 8, bottom: 8, right: 8 })
            }
          }, (title: string, index: number) => index.toString() + title)
        }
        .layoutWeight(1)
        .width('100%')
      }
      if (this.truncated) {
        SettingsHintText({ text: '文件超过 32MB，只预览了前 32MB（章数可能偏小）。' })
      }
    }
    .width('100%')
    .height('100%')
    .padding(HosSpacing.md)
  }

  @Builder
  editOverlay() {
    Column() {
      Column() {
        Text('编辑目录规则')
          .fontSize(HosFontPx.body1)
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .width('100%')
        TextInput({ text: $$this.editName, placeholder: '规则名称' })
          .width('100%')
          .height(40)
          .margin({ top: 10 })
          .onChange((value: string) => {
            this.editName = value;
          })
        TextInput({ text: $$this.editChapterRule, placeholder: '章节规则（正则）' })
          .width('100%')
          .height(40)
          .margin({ top: 8 })
          .onChange((value: string) => {
            this.editChapterRule = value;
          })
        TextInput({ text: $$this.editVolumeRule, placeholder: '卷规则（可选）' })
          .width('100%')
          .height(40)
          .margin({ top: 8 })
          .onChange((value: string) => {
            this.editVolumeRule = value;
          })
        TextArea({ text: $$this.editExample, placeholder: '示例文本' })
          .width('100%')
          .height(90)
          .margin({ top: 8 })
          .onChange((value: string) => {
            this.editExample = value;
          })
        Row() {
          Text('取消')
            .fontSize(HosFontPx.subtitle2)
            .fontColor(SettingsTheme.subText())
            .padding(HosSpacing.sm)
            .onClick(() => {
              this.editVisible = false;
            })
          Text('保存')
            .fontSize(HosFontPx.subtitle2)
            .fontColor(SettingsTheme.accent())
            .padding(HosSpacing.sm)
            .onClick(() => {
              this.saveEdit();
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
        .margin({ top: 6 })
      }
      .width('90%')
      .padding(HosSpacing.lg)
      .borderRadius(HosRadius.smallButton)
      .backgroundColor(SettingsTheme.container())
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(HosColors.maskLight)
  }

  build() {
    Stack() {
      Column() {
        SettingsPage({ title: '选择目录规则', onBack: () => { this.onBack(); } }) {
          Column() {
            Row() {
              Text(this.showSearch ? '收起搜索' : '搜索')
                .fontSize(HosFontPx.body3)
                .fontColor(SettingsTheme.accent())
                .padding(HosSpacing.sm)
                .onClick(() => {
                  this.showSearch = !this.showSearch;
                  if (!this.showSearch) {
                    this.searchQuery = '';
                  }
                })
              Text(this.gridLayout ? '列表布局' : '网格布局')
                .fontSize(HosFontPx.body3)
                .fontColor(SettingsTheme.accent())
                .padding(HosSpacing.sm)
                .onClick(() => {
                  this.gridLayout = !this.gridLayout;
                })
              Text('管理')
                .fontSize(HosFontPx.body3)
                .fontColor(SettingsTheme.accent())
                .padding(HosSpacing.sm)
                .onClick(() => {
                  this.onOpenManage();
                })
            }
            .width('100%')
            .padding({ left: 12, right: 12 })

            if (this.showSearch) {
              TextInput({ text: $$this.searchQuery, placeholder: '搜索规则名称 / 正则' })
                .height(38)
                .fontSize(HosFontPx.subtitle2)
                .margin({ left: 16, right: 16, bottom: 6 })
                .backgroundColor(SettingsTheme.surfaceLow())
                .borderRadius(HosRadius.button)
                .padding({ left: 14, right: 14 })
                .onChange((value: string) => {
                  this.searchQuery = value;
                })
            }

            if (this.loading) {
              SettingsHintText({ text: '正在试算全部规则…' })
            } else if (this.errorText.length > 0) {
              SettingsHintText({ text: this.errorText })
            } else if (this.gridLayout) {
              Grid() {
                ForEach(this.filtered(), (item: RulePreviewItem) => {
                  GridItem() {
                    this.ruleCard(item)
                  }
                  .margin({ bottom: 8 })
                }, (item: RulePreviewItem) => item.rule.id.toString())
              }
              .columnsTemplate('1fr 1fr')
              .columnsGap(8)
              .rowsGap(0)
              .width('100%')
              .height(520)
              .padding({ left: 16, right: 16 })
            } else {
              List() {
                ForEach(this.filtered(), (item: RulePreviewItem) => {
                  ListItem() {
                    this.ruleCard(item)
                  }
                  .margin({ bottom: 6 })
                }, (item: RulePreviewItem) => item.rule.id.toString())
              }
              .width('100%')
              .height(520)
              .padding({ left: 16, right: 16 })
            }

            SettingsHintText({
              text: '每张卡片是「该规则对本书正文的试算结果」。点开卡片可看命中章节并直接应用；'
                + '规则正则以 Java 方言编译，编译失败按 0 章处理。'
            })
          }
          .width('100%')
        }
      }
      .width('100%')
      .height('100%')

      if (this.editVisible) {
        this.editOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.sheetVisible, this.chapterSheet(), {
      height: 600,
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.sheetVisible = false;
      }
    })
  }
}
