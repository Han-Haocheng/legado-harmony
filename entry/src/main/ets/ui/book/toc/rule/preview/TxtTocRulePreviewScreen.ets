/**
 * TXT 目录规则预览。上游：ui/book/toc/rule/preview/TxtTocRulePreviewScreen.kt（483 行）
 *   + TxtTocRulePreviewViewModel.kt（273 行）+ TxtTocRulePreviewContract.kt。
 *
 * 组件映射（docs/ui-baseline.md；2026-12-13 #183 视图纪律重写）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar → 顶栏行（返回钮 48vp 热区 + 左对齐页名，官方二级页构成）
 *   SearchBar / TextInput（条件显示）           → TextInput 行（HosTokens 令牌）
 *   LazyVerticalGrid（2 列）/ LazyColumn        → Grid + GridItem / List + ListItem（切换）
 *   GlassCard + RulePreviewCard                → Column 卡片（HosRadius.grid / HosColors.surface）
 *   AppModalBottomSheet（章节预览）             → bindSheet 半模态（dragBar）
 *   RuleEditSheet（名称/章节规则/示例/卷规则）  → bindSheet 半模态编辑（保存后重算本条）
 *   AppCircularProgressIndicator / toastOnUi   → 提示行 / promptAction toast（AppToast 唯一出口）
 *
 * 功能点（对齐上游 preview VM intent 面，含上游 273 行 VM 的行为）：
 *   [x] 1. 列出全部 TXT 目录规则（含未计算占位：totalCount=-1 = 尚未算，0 = 算过且 0 章）
 *   [x] 2. 逐条规则对本书正文试算章数（computeChaptersLazy：编译失败 = 0，不崩）
 *   [x] 3. 网格 / 列表两种布局切换（isGridLayout）
 *   [x] 4. 规则名 / 规则内容 / 示例搜索过滤（filterRules：query contains ignoreCase）
 *   [x] 5. 点击规则卡片：选中 + 打开章节预览弹层（SelectRule + OpenSheet）
 *   [x] 6. 章节弹层：命中章节标题列表（上限 500，计数不设上限）+「应用」+「编辑」
 *   [x] 7. 应用规则：写 book.tocUrl 并落库（BookDao.update）——重分章数据动作就绪，
 *          目录刷新的菜单侧接线由 reader-complete 车道承接（台账「REFRESH_TOC 死枚举」登记）
 *   [x] 8. 编辑规则（名称/章节规则/示例/卷规则）并 upsert 落库（findById 判新旧 → insert/update）
 *   [x] 9. 当前规则标记（selectedRule = currentTocRegex || book.tocUrl，高亮描边）
 *   [x] 10. 保存后立即重算该条并保持高亮（saveRuleAndRefresh）
 *   [-] 11. 全文件流式扫描（上游 512KB 块流式）：本批不做（量力登记），一次性读入（上限 32MB），
 *          超限只预览前 32MB 并明确提示；规则命中数因此可能小于真实值（大文件）
 *
 * 语义偏差（如实标注，非上游语义）：
 *   · 卷规则（volumeRule）：上游在本页只存字段、不参与预览（TxtTocRuleSelector 同口径），本端一致。
 *   · 正则方言：用 utils/JavaRegexCompat.compileRuleRegex（Java 正则 → JS RegExp 适配）；
 *     编译失败视为无效规则（0 章），与上游 onInvalidPattern 的「记日志、继续下一条」一致。
 *   · 上游 computeChaptersLazy 逐条异步回填；本端同步循环（正文已整读入内存，逐条试算快），
 *     完成后一次性 setState——行为等价（列表最终呈现一致），计算期无渐进更新。
 *
 * 数据：AppModule.book（BookDao）+ AppModule.txtTocRuleRepository（真实仓储）；正文来自
 *   book.bookUrl 指向的本地文件。不新造数据层；规则管理动作落在管理页（ROUTE_TXT_TOC_RULE）。
 */
import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { AppModule } from '../../../../../di/AppModule';
import { Book } from '../../../../../data/entities/Book';
import { TxtTocRule } from '../../../../../data/entities/TxtTocRule';
import { compileRuleRegex } from '../../../../../utils/JavaRegexCompat';
import { DefaultData } from '../../../../../help/DefaultData';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../../../theme/HosTokens';
import { Logger } from '../../../../../utils/AppLog';
import { AppToast } from '../../../../common';

const MAX_READ_BYTES: number = 32 * 1024 * 1024;
const MAX_TITLES: number = 500;
/** 布局模式：1 = 网格（上游默认 isGridLayout=true），0 = 列表 */
const LAYOUT_GRID: number = 1;
const LAYOUT_LIST: number = 0;
/** 半模态内容模式：0 关 / 1 章节列表 / 2 编辑规则 */
const SHEET_NONE: number = 0;
const SHEET_CHAPTERS: number = 1;
const SHEET_EDIT: number = 2;

/** 单条规则的预览结果（对应上游 TocRulePreviewItem：rule + totalCount + titles） */
class RulePreviewItem {
  readonly rule: TxtTocRule;
  /** -1 = 尚未计算（占位），>=0 = 已算章数 */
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
  @State private layout: number = LAYOUT_GRID;
  @State private selectedRule: string = '';
  @State private sheetMode: number = SHEET_NONE;
  @State private sheetIndex: number = -1;
  @State private editId: number = 0;
  @State private editName: string = '';
  @State private editChapterRule: string = '';
  @State private editExample: string = '';
  @State private editVolumeRule: string = '';
  @State private editError: string = '';
  @State private truncated: boolean = false;
  @State private errorText: string = '';

  private book: Book | null = null;
  private text: string = '';

  aboutToAppear(): void {
    this.load();
  }

  /** 上游 init(bookUrl, currentTocRegex) → loadRules：取书、取全量规则、置占位、逐条试算 */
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
      // 上游 getAllRules：表空时退 DefaultData.txtTocRules；本端同款「空表落内置」兜底，
      // 保证预览页在从未打开过 TXT 书时也自可用（与 TxtFileAdapter.ensureDefaultTocRules 同语义）。
      let rules: TxtTocRule[] = await AppModule.txtTocRuleRepository.all();
      if (rules.length === 0) {
        const defaults: TxtTocRule[] = DefaultData.txtTocRules();
        for (let i = 0; i < defaults.length; i++) {
          await AppModule.txtTocRuleRepository.insert([defaults[i]]);
        }
        rules = defaults;
      }
      // 上游占位：book 存在时 totalCount=-1 = 尚未计算
      const items: RulePreviewItem[] = [];
      for (let i = 0; i < rules.length; i++) {
        items.push(new RulePreviewItem(rules[i], -1, []));
      }
      this.items = items;
      this.loading = false;
      // computeChaptersLazy：逐条试算（上游异步回填，本端同步循环后一次性落 state）
      const computed: RulePreviewItem[] = [];
      for (let i = 0; i < items.length; i++) {
        computed.push(this.previewOf(items[i].rule));
      }
      this.items = computed;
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

  /** 上游 computePreview：编译规则正则，扫正文取命中章节标题（上限 MAX_TITLES，计数不设上限） */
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

  /** 上游 filterRules：query 空返回全量，否则 name/chapterRule/example contains ignoreCase */
  private filtered(): RulePreviewItem[] {
    const keyword: string = this.searchQuery.trim().toLowerCase();
    if (keyword.length === 0) {
      return this.items;
    }
    const out: RulePreviewItem[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const item: RulePreviewItem = this.items[i];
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

  private countText(item: RulePreviewItem): string {
    if (item.chapterCount < 0) {
      return '…';
    }
    return item.chapterCount.toString() + ' 章';
  }

  private openSheet(item: RulePreviewItem): void {
    this.selectedRule = item.rule.chapterRule;
    this.sheetIndex = this.items.indexOf(item);
    this.sheetMode = SHEET_CHAPTERS;
  }

  private openEdit(rule: TxtTocRule): void {
    this.editId = rule.id;
    this.editName = rule.name;
    this.editChapterRule = rule.chapterRule;
    this.editExample = rule.example === null ? '' : rule.example;
    this.editVolumeRule = rule.volumeRule;
    this.editError = '';
    this.sheetMode = SHEET_EDIT;
  }

  /** 上游 ApplyRule：写 book.tocUrl 落库；重分章 = 重新 parseChapters（数据动作就绪，菜单接线归 reader-complete） */
  private async applyRule(rule: TxtTocRule): Promise<void> {
    const book: Book | null = this.book;
    if (book === null) {
      return;
    }
    try {
      book.tocUrl = rule.chapterRule;
      await AppModule.book.update([book]);
      this.selectedRule = rule.chapterRule;
      AppToast.show('已应用规则：' + rule.name + '（回目录页重新解析后生效）');
      this.sheetMode = SHEET_NONE;
      this.onApplied();
    } catch (error) {
      AppToast.show('应用失败：' + (error as Error).message);
    }
  }

  /** 上游 saveRuleAndRefresh：findById 判新旧 → update/insert；成功后只重算本条并保持高亮 */
  private async saveEdit(): Promise<void> {
    const name: string = this.editName.trim();
    const chapterRule: string = this.editChapterRule.trim();
    if (name.length === 0 || chapterRule.length === 0) {
      this.editError = '名称与章节规则不能为空';
      return;
    }
    if (compileRuleRegex(chapterRule) === null) {
      this.editError = '规则正则无法编译';
      return;
    }
    const rule: TxtTocRule = new TxtTocRule(this.editId, name, chapterRule, this.editVolumeRule.trim(),
      this.editExample.trim().length > 0 ? this.editExample.trim() : null, -1, true);
    try {
      const existing: TxtTocRule | null = await AppModule.txtTocRuleRepository.findById(rule.id);
      if (existing !== null) {
        await AppModule.txtTocRuleRepository.update([rule]);
      } else {
        await AppModule.txtTocRuleRepository.insert([rule]);
      }
      this.sheetMode = SHEET_NONE;
      AppToast.show('已保存：' + rule.name);
      // saveRuleAndRefresh：替换该条并重算
      const index: number = this.items.findIndex((item: RulePreviewItem): boolean => item.rule.id === rule.id);
      const refreshed: RulePreviewItem = this.previewOf(rule);
      if (index >= 0) {
        const next: RulePreviewItem[] = this.items.slice();
        next[index] = refreshed;
        this.items = next;
      } else {
        this.items = this.items.concat([refreshed]);
      }
      this.selectedRule = rule.chapterRule;
    } catch (error) {
      AppToast.show('保存失败：' + (error as Error).message);
    }
  }

  // ------------------------------------------------------------ 视图

  @Builder
  toolbarRow() {
    Row() {
      Text(this.layout === LAYOUT_GRID ? '列表布局' : '网格布局')
        .fontSize(HosType.body3)
        .fontColor(HosColors.emphasize)
        .padding({ left: HosSpacing.sm, right: HosSpacing.sm, top: HosSpacing.xs, bottom: HosSpacing.xs })
        .onClick(() => {
          this.layout = this.layout === LAYOUT_GRID ? LAYOUT_LIST : LAYOUT_GRID;
        })
      Text('管理')
        .fontSize(HosType.body3)
        .fontColor(HosColors.emphasize)
        .padding({ left: HosSpacing.sm, right: HosSpacing.sm, top: HosSpacing.xs, bottom: HosSpacing.xs })
        .onClick(() => {
          this.onOpenManage();
        })
    }
    .width('100%')
    .justifyContent(FlexAlign.End)
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.xs })
  }

  @Builder
  searchRow() {
    TextInput({ text: $$this.searchQuery, placeholder: '搜索规则名称 / 正则 / 示例' })
      .width('100%')
      .constraintSize({ minHeight: HosSizes.mediumButton })
      .fontSize(HosType.subtitle2)
      .margin({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.xs })
      .backgroundColor(HosColors.surfaceContainerLow)
      .borderRadius(HosRadius.button)
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
  }

  @Builder
  ruleCard(item: RulePreviewItem) {
    Column() {
      Row() {
        Text(item.rule.name)
          .fontSize(HosType.subtitle2)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(this.countText(item))
          .fontSize(HosType.caption)
          .fontColor(HosColors.emphasize)
          .padding({ left: HosSpacing.sm, right: HosSpacing.sm, top: 2, bottom: 2 })
          .borderRadius(HosRadius.icon)
          .backgroundColor(HosColors.surfaceContainerLow)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      if (item.rule.example !== null && item.rule.example.length > 0) {
        Text(item.rule.example)
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: HosSpacing.xs })
      }
      Text(item.rule.chapterRule)
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: HosSpacing.xs })
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(HosSpacing.sm)
    .borderRadius(HosRadius.grid)
    .backgroundColor(HosColors.surface)
    .border({
      width: item.rule.chapterRule === this.selectedRule ? 1.5 : 0.5,
      color: item.rule.chapterRule === this.selectedRule ? HosColors.emphasize : HosColors.separator
    })
    .onClick(() => {
      this.openSheet(item);
    })
  }

  @Builder
  gridArea() {
    Grid() {
      ForEach(this.filtered(), (item: RulePreviewItem) => {
        GridItem() {
          this.ruleCard(item)
        }
      }, (item: RulePreviewItem): string => item.rule.id.toString() + '|' + item.chapterCount.toString())
    }
    .columnsTemplate('1fr 1fr')
    .columnsGap(HosSpacing.sm)
    .rowsGap(HosSpacing.sm)
    .width('100%')
    .layoutWeight(1)
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
  }

  @Builder
  listArea() {
    List() {
      ForEach(this.filtered(), (item: RulePreviewItem) => {
        ListItem() {
          this.ruleCard(item)
        }
        .margin({ bottom: HosSpacing.sm })
      }, (item: RulePreviewItem): string => item.rule.id.toString() + '|' + item.chapterCount.toString())
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
    .scrollBar(BarState.Off)
  }

  @Builder
  chapterSheet() {
    Column() {
      Row() {
        Text(this.sheetItem() === null ? '' : (this.sheetItem() as RulePreviewItem).rule.name)
          .fontSize(HosType.body1)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
        Text('编辑')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .padding(HosSpacing.sm)
          .onClick(() => {
            const item: RulePreviewItem | null = this.sheetItem();
            if (item !== null) {
              this.openEdit(item.rule);
            }
          })
        Text('应用')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .padding(HosSpacing.sm)
          .onClick(() => {
            const item: RulePreviewItem | null = this.sheetItem();
            if (item !== null) {
              this.applyRule(item.rule);
            }
          })
      }
      .width('100%')
      .padding({ left: HosSpacing.md, right: HosSpacing.xs, bottom: HosSpacing.xs })
      if (this.sheetItem() === null || (this.sheetItem() as RulePreviewItem).titles.length === 0) {
        Text('这条规则在本书没有命中章节。')
          .fontSize(HosType.body3)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding(HosSpacing.md)
      } else {
        List() {
          ForEach((this.sheetItem() as RulePreviewItem).titles, (title: string, index: number) => {
            ListItem() {
              Row() {
                Text((index + 1).toString())
                  .fontSize(HosType.caption)
                  .fontColor(HosColors.textSecondary)
                  .width(HosSizes.mediumButton)
                  .textAlign(TextAlign.End)
                Text(title)
                  .fontSize(HosType.body2)
                  .fontColor(HosColors.textPrimary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                  .margin({ left: HosSpacing.sm })
              }
              .width('100%')
              .padding({ top: HosSpacing.sm, bottom: HosSpacing.sm, right: HosSpacing.sm })
            }
          }, (title: string, index: number): string => index.toString() + title)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
      }
      if (this.truncated) {
        Text('文件超过 32MB，只预览了前 32MB（章数可能偏小）。')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textTertiary)
          .width('100%')
          .padding({ left: HosSpacing.md, right: HosSpacing.md, bottom: HosSpacing.sm })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  editSheetContent() {
    Column() {
      Text('编辑目录规则')
        .fontSize(HosType.dialogTitle)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
        .width('100%')
      TextInput({ text: $$this.editName, placeholder: '规则名称' })
        .width('100%')
        .constraintSize({ minHeight: HosSizes.mediumButton })
        .margin({ top: HosSpacing.md })
      TextInput({ text: $$this.editChapterRule, placeholder: '章节规则（正则）' })
        .width('100%')
        .constraintSize({ minHeight: HosSizes.mediumButton })
        .margin({ top: HosSpacing.sm })
      TextInput({ text: $$this.editVolumeRule, placeholder: '卷规则（可选）' })
        .width('100%')
        .constraintSize({ minHeight: HosSizes.mediumButton })
        .margin({ top: HosSpacing.sm })
      TextArea({ text: $$this.editExample, placeholder: '示例文本' })
        .width('100%')
        .constraintSize({ minHeight: 90 })
        .margin({ top: HosSpacing.sm })
      if (this.editError.length > 0) {
        Text(this.editError)
          .fontSize(HosType.body3)
          .fontColor(HosColors.warning)
          .width('100%')
          .margin({ top: HosSpacing.sm })
      }
      Row() {
        Text('取消')
          .fontSize(HosType.subtitle2)
          .fontColor(HosColors.textSecondary)
          .padding(HosSpacing.sm)
          .onClick(() => {
            this.sheetMode = SHEET_NONE;
          })
        Blank()
        Text('保存')
          .fontSize(HosType.subtitle2)
          .fontColor(HosColors.emphasize)
          .padding(HosSpacing.sm)
          .onClick(() => {
            this.saveEdit();
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .margin({ top: HosSpacing.sm })
    }
    .width('100%')
    .padding(HosSpacing.lg)
  }

  build() {
    Stack() {
      Column() {
        Row() {
          Row() {
            Text('返回')
              .fontSize(HosType.body2)
              .fontColor(HosColors.emphasize)
          }
          .width(HosSizes.appBarButton)
          .height(HosSizes.appBarButton)
          .alignItems(VerticalAlign.Center)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.onBack();
          })
          Text('选择目录规则')
            .fontSize(HosType.title3)
            .fontWeight(FontWeight.Medium)
            .fontColor(HosColors.textPrimary)
            .layoutWeight(1)
          Row()
            .width(HosSizes.appBarButton)
            .height(HosSizes.appBarButton)
        }
        .width('100%')
        .constraintSize({ minHeight: HosSizes.topBarHeight })
        .alignItems(VerticalAlign.Center)
        .padding({ left: HosSpacing.xs, right: HosSpacing.xs })
        this.toolbarRow()
        this.searchRow()
        if (this.loading) {
          Column() {
            Text('正在试算全部规则…')
              .fontSize(HosType.body2)
              .fontColor(HosColors.textSecondary)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.errorText.length > 0) {
          Column() {
            Text(this.errorText)
              .fontSize(HosType.body2)
              .fontColor(HosColors.textSecondary)
              .textAlign(TextAlign.Center)
              .padding(HosSpacing.xxl)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.layout === LAYOUT_GRID) {
          this.gridArea()
        } else {
          this.listArea()
        }
        Text('每张卡片是「该规则对本书正文的试算结果」。点开卡片可看命中章节并直接应用；规则正则以 Java 方言编译，编译失败按 0 章处理。')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.xs, bottom: HosSpacing.sm })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
    .bindSheet(this.sheetMode === SHEET_CHAPTERS, this.chapterSheet(), {
      height: 600,
      dragBar: true,
      showClose: false,
      onDisappear: (): void => {
        if (this.sheetMode === SHEET_CHAPTERS) {
          this.sheetMode = SHEET_NONE;
        }
      }
    })
    .bindSheet(this.sheetMode === SHEET_EDIT, this.editSheetContent(), {
      height: 480,
      dragBar: true,
      showClose: false,
      onDisappear: (): void => {
        if (this.sheetMode === SHEET_EDIT) {
          this.sheetMode = SHEET_NONE;
        }
      }
    })
  }
}