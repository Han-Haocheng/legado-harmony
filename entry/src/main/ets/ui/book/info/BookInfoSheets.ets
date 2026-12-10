import { BookGroup } from '../../../data/entities/BookGroup';
import { BookSource } from '../../../data/entities/BookSource';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';
import {
  BookInfoIntent,
  BookInfoIntentKind,
  ChangeSourceMigrationOptions
} from './BookInfoContract';
import { HosColors, HosType } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 详情页底部面板。上游：ui/book/info/BookInfoSheets.kt（297 行）
 *   GroupSelectSheet  → BookInfoGroupSheet
 *   ChangeCoverSheet  → BookInfoCoverSheet
 *   ChangeSourceSheet → BookInfoSourceSheet（真正的换源面板在共享组件
 *                       ui/widget/components/changeSource/ChangeSourceSheet.kt（27KB），
 *                       本波次按「单源搜索 → 选条目 → 替换/新增」重做一版，见组件头注释）
 *   ShelfDeleteSheet  → BookInfoShelfDeleteSheet（上游 ui/book/info/ShelfDeleteSheet.kt）
 *
 * 面板本身不碰数据层：搜索通过 onSearch 回调回到 ViewModel，选中后回填 BookInfoIntent。
 */

/** 上游 GroupSelectSheet：单选分组 + 确认 */
@Component
export struct BookInfoGroupSheet {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop groups: BookGroup[] = [];
  @Prop currentGroup: number = 0;
  @State selected: number = 0;
  onConfirm: (groupId: number) => void = () => {};
  onDismiss: () => void = () => {};

  aboutToAppear(): void {
    this.selected = this.currentGroup;
  }

  build() {
    Column() {
      Row() {
        Text('选择分组')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
        Text('确定')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .padding(8)
          .accessibilityText('确定选择分组')
          .onClick(() => {
            this.onConfirm(this.selected);
          })
      }
      .width('100%')
      .padding({ bottom: 8 })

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
    .padding({ left: 20, right: 20, top: 8, bottom: 24 })
  }

  @Builder
  groupRow(groupId: number, label: string) {
    Row() {
      Text(label)
        .fontSize(HosType.subtitle1)
        .fontColor(this.selected === groupId ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).onSurface)
        .layoutWeight(1)
      if (this.selected === groupId) {
        Text('已选')
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .accessibilityText('分组 ' + label)
    .onClick(() => {
      this.selected = groupId;
    })
  }
}

/**
 * 换封面面板。
 *
 * 与上游 ChangeCoverSheet 的差异（本端能力边界，不是遗漏）：上游是「用全部启用书源并发搜同名书，
 * 把命中书的封面拼成九宫格任选」，需要跨源并发的搜书面板（ui/book/changesource 那套还在排队）。
 * 本波次先给两条确定可用的路径：恢复书源封面（清空自定义封面）、手填/粘贴封面地址并预览。
 */
@Component
export struct BookInfoCoverSheet {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop currentCover: string = '';
  @Prop bookName: string = '';
  @State draftCover: string = '';
  onSelect: (coverUrl: string) => void = () => {};
  onDismiss: () => void = () => {};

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
    Column({ space: KitTheme.spacing.md }) {
      Text('更换封面')
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .width('100%')
      Text('上游是用启用中的书源搜同名书、把封面拼成网格任选（ChangeCoverSheet）；'
        + '跨源搜书面板还没移植，这里先支持填封面地址与恢复默认。')
        .fontSize(HosType.body3)
        .fontColor(KitTheme.scheme(this.kitRevision).outline)
        .width('100%')

      if (this.previewSource().length > 0) {
        Image(this.previewSource())
          .width(112)
          .height(157)
          .borderRadius(KitTheme.radius.md)
          .objectFit(ImageFit.Cover)
          .alt('')
      }

      TextInput({ placeholder: '封面图片地址（http/https）', text: this.draftCover })
        .height(44)
        .onChange((value: string) => {
          this.draftCover = value;
        })

      Row({ space: KitTheme.spacing.md }) {
        Button('恢复书源封面')
          .layoutWeight(1)
          .height(42)
          .backgroundColor(HosColors.componentNormal)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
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
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }
}

/**
 * 换源面板。
 *
 * 流程：输入关键字（默认书名）→ 逐个书源搜索（上游是并发流式，这里按需单源搜索，
 * 避免一次打满所有源）→ 选中一条结果 → 勾选迁移项 → 「替换本书」或「作为新书加入」。
 * 目标源的详情与目录解析在 ViewModel 里做（replaceWithSource / addSourceAsNewBook）。
 */
@Component
export struct BookInfoSourceSheet {
  @StorageProp('md3.revision') kitRevision: number = 0;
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
  onDismiss: () => void = () => {};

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
        .fontSize(HosType.body2)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .layoutWeight(1)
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
    Column({ space: KitTheme.spacing.md }) {
      Text('换源')
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .width('100%')

      TextInput({ placeholder: '书名或关键字', text: this.keyword })
        .constraintSize({ minHeight: 40 })
        .onChange((value: string) => {
          this.keyword = value;
        })

      if (this.error.length > 0) {
        Text(this.error)
          .fontSize(HosType.body3)
          .fontColor(HosColors.warning)
          .width('100%')
      }

      List() {
        ForEach(this.sources, (source: BookSource) => {
          ListItem() {
            Row() {
              Column({ space: KitTheme.spacing.xs }) {
                Text(source.bookSourceName.length > 0 ? source.bookSourceName : source.bookSourceUrl)
                  .fontSize(HosType.body2)
                  .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
                  .width('100%')
                  .textAlign(TextAlign.Start)
                Text(source.bookSourceGroup === null ? '未分组' : source.bookSourceGroup)
                  .fontSize(HosType.caption)
                  .fontColor(KitTheme.scheme(this.kitRevision).outline)
                  .width('100%')
                  .textAlign(TextAlign.Start)
              }
              .layoutWeight(1)

              Text(this.searchingUrl === source.bookSourceUrl ? '搜索中…' : '搜索')
                .fontSize(HosType.body2)
                .fontColor(KitTheme.scheme(this.kitRevision).primary)
                .padding(8)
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
          .fontSize(HosType.body3)
          .fontColor(KitTheme.scheme(this.kitRevision).outline)
          .width('100%')
        List() {
          ForEach(this.results, (hit: SearchBook, index: number) => {
            ListItem() {
              Column({ space: KitTheme.spacing.xs }) {
                Text(hit.name)
                  .fontSize(HosType.body2)
                  .fontColor(this.pickedIndex === index ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).onSurface)
                  .width('100%')
                  .textAlign(TextAlign.Start)
                Text(hit.author + (hit.lastChapter.length > 0 ? ' · ' + hit.lastChapter : ''))
                  .fontSize(HosType.caption)
                  .fontColor(KitTheme.scheme(this.kitRevision).outline)
                  .width('100%')
                  .textAlign(TextAlign.Start)
              }
              .width('100%')
              .padding({ top: 6, bottom: 6 })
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

        Row({ space: KitTheme.spacing.md }) {
          Button('作为新书加入')
            .layoutWeight(1)
            .height(42)
            .backgroundColor(HosColors.componentNormal)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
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
    .padding({ left: 20, right: 20, top: 12, bottom: 24 })
  }
}

/**
 * 已入架书籍的删除面板。上游：ui/book/info/ShelfDeleteSheet.kt（182 行）
 *
 * 上游这一页还列出「同一部作品的其他副本」（书架冲突用例）供切换/防止误删；
 * 冲突用例未移植，这里只保留删除确认与「保留原件」说明，并在文案里说清这一点。
 */
@Component
export struct BookInfoShelfDeleteSheet {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop bookName: string = '';
  @Prop deleteOriginal: boolean = false;
  onConfirm: (deleteOriginal: boolean) => void = () => {};
  onDismiss: () => void = () => {};

  build() {
    Column({ space: KitTheme.spacing.md }) {
      Text('从书架删除')
        .fontSize(HosType.title4)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
        .width('100%')
      Text('《' + this.bookName + '》会从书架移除，章节缓存一并清除。'
        + '（上游还会列出同一作品的其他副本供切换，冲突用例未移植。）')
        .fontSize(HosType.body3)
        .fontColor(KitTheme.scheme(this.kitRevision).outline)
        .width('100%')
      Row({ space: KitTheme.spacing.md }) {
        Button('取消')
          .layoutWeight(1)
          .constraintSize({ minHeight: 44 })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .onClick(() => {
            this.onDismiss();
          })
        Button('删除')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(HosColors.warning)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .onClick(() => {
            this.onConfirm(this.deleteOriginal);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }
}
