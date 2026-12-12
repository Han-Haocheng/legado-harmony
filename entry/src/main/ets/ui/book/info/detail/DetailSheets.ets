import { BookGroup } from '../../../../data/entities/BookGroup';
import { BookSource } from '../../../../data/entities/BookSource';
import { SearchBook } from '../../../../service/source/schedule/SourceScheduler';
import {
  BookInfoIntent,
  BookInfoIntentKind,
  ChangeSourceMigrationOptions
} from '../BookInfoContract';
import { HosSpacing } from '../../../../theme/HosTokens';
import { DetailTheme } from './theme/detailTheme';

/**
 * 详情页底部面板集（单层 bindSheet 内容，规格 §4.4「操作面板」）。
 * 上游：ui/book/info/BookInfoSheets.kt（297 行）+ ShelfDeleteSheet.kt（182 行）。
 *   GroupSelectSheet  → DetailGroupSheet
 *   ChangeCoverSheet  → DetailCoverSheet
 *   ChangeSourceSheet → DetailSourceSheet（单源搜索 → 选条目 → 替换/新增，重做版）
 *   ShelfDeleteSheet  → DetailShelfDeleteSheet
 * 面板不碰数据层：搜索经 onSearch 回调回 ViewModel，选中后回填 BookInfoIntent。
 */

/** 上游 GroupSelectSheet：单选分组 + 确认 */
@Component
export struct DetailGroupSheet {
  @Prop groups: BookGroup[] = [];
  @Prop currentGroup: number = 0;
  @State selected: number = 0;
  onConfirm: (groupId: number) => void = () => {};

  aboutToAppear(): void {
    this.selected = this.currentGroup;
  }

  @Builder
  groupRow(groupId: number, label: string) {
    Row() {
      Text(label)
        .fontSize(DetailTheme.rowTitle)
        .fontColor(this.selected === groupId ? DetailTheme.accent : DetailTheme.text)
        .layoutWeight(1)
      if (this.selected === groupId) {
        Text('已选')
          .fontSize(DetailTheme.rowCaption)
          .fontColor(DetailTheme.accent)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .accessibilityText('分组 ' + label)
    .onClick(() => {
      this.selected = groupId;
    })
  }

  build() {
    Column() {
      Row() {
        Text('选择分组')
          .fontSize(DetailTheme.sheetTitle)
          .fontWeight(FontWeight.Medium)
          .fontColor(DetailTheme.text)
          .layoutWeight(1)
          .textAlign(TextAlign.Start)
        Text('确定')
          .fontSize(DetailTheme.headSub)
          .fontColor(DetailTheme.accent)
          .padding(HosSpacing.sm)
          .accessibilityText('确定选择分组')
          .onClick(() => {
            this.onConfirm(this.selected);
          })
      }
      .width('100%')
      .padding({ bottom: HosSpacing.sm })

      List() {
        ListItem() {
          this.groupRow(0, '无分组')
        }
        ForEach(this.groups, (group: BookGroup) => {
          ListItem() {
            this.groupRow(group.groupId, group.groupName)
          }
        }, (group: BookGroup) => group.groupId.toString())
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .padding({ left: HosSpacing.xl, right: HosSpacing.xl, top: HosSpacing.sm, bottom: HosSpacing.xxl })
  }
}

/**
 * 换封面面板。与上游 ChangeCoverSheet 的差异（能力边界，非遗漏）：上游是「用全部启用书源
 * 并发搜同名书，封面拼成九宫格任选」，跨源搜书面板未移植；先给两条确定路径：恢复书源封面、
 * 手填/粘贴封面地址并预览。
 */
@Component
export struct DetailCoverSheet {
  @Prop currentCover: string = '';
  @State draftCover: string = '';
  onSelect: (coverUrl: string) => void = () => {};

  aboutToAppear(): void {
    this.draftCover = this.currentCover;
  }

  private previewSource(): string {
    if (this.draftCover.startsWith('http')) {
      return this.draftCover;
    }
    return '';
  }

  build() {
    Column({ space: HosSpacing.md }) {
      Text('更换封面')
        .fontSize(DetailTheme.sheetTitle)
        .fontWeight(FontWeight.Medium)
        .fontColor(DetailTheme.text)
        .width('100%')
        .textAlign(TextAlign.Start)
      Text('上游是用启用中的书源搜同名书、把封面拼成网格任选（ChangeCoverSheet）；跨源搜书面板还没移植，这里先支持填封面地址与恢复默认。')
        .fontSize(DetailTheme.rowCaption)
        .fontColor(DetailTheme.subText)
        .width('100%')
        .textAlign(TextAlign.Start)

      if (this.previewSource().length > 0) {
        Image(this.previewSource())
          .width(112)
          .height(157)
          .borderRadius(DetailTheme.cardRadius)
          .objectFit(ImageFit.Cover)
          .alt('')
      }

      TextInput({ placeholder: '封面图片地址（http/https）', text: this.draftCover })
        .height(44)
        .onChange((value: string) => {
          this.draftCover = value;
        })

      Row({ space: HosSpacing.md }) {
        Button('恢复书源封面')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(DetailTheme.card)
          .fontColor(DetailTheme.text)
          .onClick(() => {
            this.onSelect('');
          })
        Button('使用这个地址')
          .layoutWeight(1)
          .height(42)
          .enabled(this.draftCover.trim().length > 0)
          .onClick(() => {
            this.onSelect(this.draftCover.trim());
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: HosSpacing.xl, right: HosSpacing.xl, top: HosSpacing.lg, bottom: HosSpacing.xxl })
  }
}

/**
 * 换源面板。流程：输入关键字（默认书名）→ 逐个书源搜索（上游是并发流式，这里按需单源搜索，
 * 避免一次打满所有源）→ 选中一条结果 → 勾选迁移项 → 「替换本书」或「作为新书加入」。
 * 目标源的详情与目录解析在 ViewModel 里做（replaceWithSource / addSourceAsNewBook）。
 */
@Component
export struct DetailSourceSheet {
  @Prop sources: BookSource[] = [];
  @Prop initialKeyword: string = '';
  @State keyword: string = '';
  @State searchingUrl: string = '';
  @State results: SearchBook[] = [];
  @State resultSourceUrl: string = '';
  @State error: string = '';
  @State pickedIndex: number = -1;
  @State migrateProgress: boolean = true;
  @State migrateChapters: boolean = true;
  @State migrateCover: boolean = true;
  @State migrateGroup: boolean = true;
  @State migrateCategory: boolean = true;
  @State migrateRemark: boolean = true;
  @State migrateAuthor: boolean = true;
  @State migrateReadConfig: boolean = true;

  onSearch: (sourceUrl: string, keyword: string) => Promise<SearchBook[]> =
    () => Promise.resolve(new Array<SearchBook>());
  onReplace: (intent: BookInfoIntent) => void = () => {};
  onAddAsNewBook: (intent: BookInfoIntent) => void = () => {};

  aboutToAppear(): void {
    this.keyword = this.initialKeyword;
  }

  private async runSearch(source: BookSource): Promise<void> {
    const key: string = this.keyword.trim();
    if (key.length === 0 || this.searchingUrl.length > 0) {
      return;
    }
    this.searchingUrl = source.bookSourceUrl;
    this.error = '';
    this.results = [];
    this.pickedIndex = -1;
    try {
      const hits: SearchBook[] = await this.onSearch(source.bookSourceUrl, key);
      this.results = hits;
      this.resultSourceUrl = source.bookSourceUrl;
      if (hits.length === 0) {
        this.error = '这个书源没有搜到《' + key + '》';
      }
    } catch (err) {
      this.error = '搜索失败：' + (err as Error).message;
    } finally {
      this.searchingUrl = '';
    }
  }

  private buildIntent(kind: BookInfoIntentKind): BookInfoIntent {
    const hit: SearchBook = this.results[this.pickedIndex];
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = kind;
    intent.sourceUrl = this.resultSourceUrl;
    intent.searchBookUrl = hit.bookUrl;
    intent.searchBookName = hit.name;
    intent.searchBookAuthor = hit.author;
    intent.searchBookKind = hit.kind;
    intent.searchBookIntro = hit.intro;
    intent.searchBookCover = hit.coverUrl;
    intent.searchBookLastChapter = hit.lastChapter;
    intent.searchBookWordCount = hit.wordCount;
    intent.options = this.options();
    return intent;
  }

  private options(): ChangeSourceMigrationOptions {
    const options: ChangeSourceMigrationOptions = new ChangeSourceMigrationOptions();
    options.migrateReadingProgress = this.migrateProgress;
    options.migrateChapters = this.migrateChapters;
    options.migrateCover = this.migrateCover;
    options.migrateGroup = this.migrateGroup;
    options.migrateCategory = this.migrateCategory;
    options.migrateRemark = this.migrateRemark;
    options.migrateAuthor = this.migrateAuthor;
    options.migrateReadConfig = this.migrateReadConfig;
    return options;
  }

  @Builder
  optionRow(label: string, checked: boolean, onToggle: (value: boolean) => void) {
    Row() {
      Text(label)
        .fontSize(DetailTheme.rowTitle)
        .fontColor(DetailTheme.text)
        .layoutWeight(1)
        .textAlign(TextAlign.Start)
      Toggle({ type: ToggleType.Switch, isOn: checked })
        .accessibilityText(label)
        .onChange((isOn: boolean) => {
          if (isOn !== checked) {
            onToggle(isOn);
          }
        })
    }
    .width('100%')
    .constraintSize({ minHeight: 40 })
  }

  build() {
    Column({ space: HosSpacing.md }) {
      Text('换源')
        .fontSize(DetailTheme.sheetTitle)
        .fontWeight(FontWeight.Medium)
        .fontColor(DetailTheme.text)
        .width('100%')
        .textAlign(TextAlign.Start)

      TextInput({ placeholder: '书名或关键字', text: this.keyword })
        .constraintSize({ minHeight: 40 })
        .onChange((value: string) => {
          this.keyword = value;
        })

      if (this.error.length > 0) {
        Text(this.error)
          .fontSize(DetailTheme.rowCaption)
          .fontColor(DetailTheme.danger)
          .width('100%')
          .textAlign(TextAlign.Start)
      }

      List() {
        ForEach(this.sources, (source: BookSource) => {
          ListItem() {
            Row() {
              Column({ space: HosSpacing.xs }) {
                Text(source.bookSourceName.length > 0 ? source.bookSourceName : source.bookSourceUrl)
                  .fontSize(DetailTheme.rowTitle)
                  .fontColor(DetailTheme.text)
                  .width('100%')
                  .textAlign(TextAlign.Start)
                Text(source.bookSourceGroup === null ? '未分组' : source.bookSourceGroup)
                  .fontSize(DetailTheme.rowCaption)
                  .fontColor(DetailTheme.subText)
                  .width('100%')
                  .textAlign(TextAlign.Start)
              }
              .layoutWeight(1)

              Text(this.searchingUrl === source.bookSourceUrl ? '搜索中…' : '搜索')
                .fontSize(DetailTheme.rowTitle)
                .fontColor(DetailTheme.accent)
                .padding(HosSpacing.sm)
                .accessibilityText('在 ' + source.bookSourceName + ' 搜索')
                .onClick(() => {
                  this.runSearch(source);
                })
            }
            .width('100%')
            .height(52)
          }
        }, (source: BookSource) => source.bookSourceUrl)
      }
      .height(this.results.length === 0 ? 160 : 120)
      .width('100%')

      if (this.results.length > 0) {
        Text('搜索结果（' + this.results.length.toString() + ' 条）')
          .fontSize(DetailTheme.rowCaption)
          .fontColor(DetailTheme.subText)
          .width('100%')
          .textAlign(TextAlign.Start)
        List() {
          ForEach(this.results, (hit: SearchBook, index: number) => {
            ListItem() {
              Column({ space: HosSpacing.xs }) {
                Text(hit.name)
                  .fontSize(DetailTheme.rowTitle)
                  .fontColor(this.pickedIndex === index ? DetailTheme.accent : DetailTheme.text)
                  .width('100%')
                  .textAlign(TextAlign.Start)
                Text(hit.author + (hit.lastChapter.length > 0 ? ' · ' + hit.lastChapter : ''))
                  .fontSize(DetailTheme.rowCaption)
                  .fontColor(DetailTheme.subText)
                  .width('100%')
                  .textAlign(TextAlign.Start)
              }
              .width('100%')
              .padding({
                top: HosSpacing.xs,
                bottom: HosSpacing.xs
              })
              .accessibilityText(hit.name + ' ' + hit.author)
              .onClick(() => {
                this.pickedIndex = index;
              })
            }
          }, (hit: SearchBook, index: number) => hit.bookUrl + '#' + index.toString())
        }
        .height(120)
        .width('100%')

        this.optionRow('迁移阅读进度', this.migrateProgress, (value: boolean) => {
          this.migrateProgress = value;
        })
        this.optionRow('迁移目录', this.migrateChapters, (value: boolean) => {
          this.migrateChapters = value;
        })
        this.optionRow('迁移封面', this.migrateCover, (value: boolean) => {
          this.migrateCover = value;
        })
        this.optionRow('迁移分组', this.migrateGroup, (value: boolean) => {
          this.migrateGroup = value;
        })
        this.optionRow('迁移分类', this.migrateCategory, (value: boolean) => {
          this.migrateCategory = value;
        })
        this.optionRow('迁移备注', this.migrateRemark, (value: boolean) => {
          this.migrateRemark = value;
        })
        this.optionRow('迁移作者', this.migrateAuthor, (value: boolean) => {
          this.migrateAuthor = value;
        })
        this.optionRow('迁移阅读设置', this.migrateReadConfig, (value: boolean) => {
          this.migrateReadConfig = value;
        })

        Row({ space: HosSpacing.md }) {
          Button('作为新书加入')
            .layoutWeight(1)
            .height(42)
            .backgroundColor(DetailTheme.card)
            .fontColor(DetailTheme.text)
            .enabled(this.pickedIndex >= 0)
            .onClick(() => {
              const intent: BookInfoIntent = this.buildIntent(BookInfoIntentKind.ADD_SOURCE_AS_NEW_BOOK);
              this.onAddAsNewBook(intent);
            })
          Button('替换本书')
            .layoutWeight(1)
            .height(42)
            .enabled(this.pickedIndex >= 0)
            .onClick(() => {
              const intent: BookInfoIntent = this.buildIntent(BookInfoIntentKind.REPLACE_WITH_SOURCE);
              this.onReplace(intent);
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: HosSpacing.xl, right: HosSpacing.xl, top: HosSpacing.md, bottom: HosSpacing.xxl })
  }
}

/**
 * 已入架书籍的删除面板。上游：ui/book/info/ShelfDeleteSheet.kt（182 行）。
 * 上游这一页还列出「同一部作品的其他副本」供切换/防误删；冲突用例未移植，
 * 这里保留删除确认与「保留原件」语义（deleteOriginal 载荷随 SHELF_DELETE_CONFIRM 上抛）。
 */
@Component
export struct DetailShelfDeleteSheet {
  @Prop bookName: string = '';
  @Prop deleteOriginal: boolean = false;
  onConfirm: (deleteOriginal: boolean) => void = () => {};
  onDismiss: () => void = () => {};

  build() {
    Column({ space: HosSpacing.md }) {
      Text('从书架删除')
        .fontSize(DetailTheme.sheetTitle)
        .fontWeight(FontWeight.Medium)
        .fontColor(DetailTheme.text)
        .width('100%')
        .textAlign(TextAlign.Start)
      Text('《' + this.bookName + '》会从书架移除，章节缓存一并清除。（上游还会列出同一作品的其他副本供切换，冲突用例未移植。）')
        .fontSize(DetailTheme.rowCaption)
        .fontColor(DetailTheme.subText)
        .width('100%')
        .textAlign(TextAlign.Start)
      Row({ space: HosSpacing.md }) {
        Button('取消')
          .layoutWeight(1)
          .constraintSize({ minHeight: 44 })
          .backgroundColor(DetailTheme.card)
          .fontColor(DetailTheme.text)
          .onClick(() => {
            this.onDismiss();
          })
        Button('删除')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(DetailTheme.danger)
          .fontColor(DetailTheme.text)
          .onClick(() => {
            this.onConfirm(this.deleteOriginal);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: HosSpacing.xl, right: HosSpacing.xl, top: HosSpacing.lg, bottom: HosSpacing.xxl })
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

function previewGroups(): BookGroup[] {
  const a: BookGroup = new BookGroup();
  a.groupId = 1;
  a.groupName = '默认分组';
  const b: BookGroup = new BookGroup();
  b.groupId = 2;
  b.groupName = '追更中';
  return [a, b];
}

function previewSources(): BookSource[] {
  const s: BookSource = new BookSource();
  s.bookSourceUrl = 'https://example-source.test';
  s.bookSourceName = '示例书源';
  s.bookSourceGroup = '默认';
  return [s];
}

@Preview({ title: 'DetailGroupSheet', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct DetailGroupSheetPreview {
  build() {
    Column() {
      DetailGroupSheet({ groups: previewGroups(), currentGroup: 1, onConfirm: () => {} })
    }
    .backgroundColor(DetailTheme.card)
  }
}

@Preview({ title: 'DetailCoverSheet', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct DetailCoverSheetPreview {
  build() {
    Column() {
      DetailCoverSheet({ currentCover: '', onSelect: () => {} })
    }
    .backgroundColor(DetailTheme.card)
  }
}

@Preview({ title: 'DetailSourceSheet', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct DetailSourceSheetPreview {
  build() {
    Column() {
      DetailSourceSheet({
        sources: previewSources(),
        initialKeyword: '诡秘之主',
        onSearch: () => Promise.resolve(new Array<SearchBook>()),
        onReplace: () => {},
        onAddAsNewBook: () => {}
      })
    }
    .backgroundColor(DetailTheme.card)
  }
}

@Preview({ title: 'DetailShelfDeleteSheet', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct DetailShelfDeleteSheetPreview {
  build() {
    Column() {
      DetailShelfDeleteSheet({ bookName: '诡秘之主', deleteOriginal: false, onConfirm: () => {}, onDismiss: () => {} })
    }
    .backgroundColor(DetailTheme.card)
  }
}
