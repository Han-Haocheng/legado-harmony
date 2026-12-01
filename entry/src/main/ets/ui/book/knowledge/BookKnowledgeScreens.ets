import { common } from '@kit.AbilityKit';
import { BookKnowledgeEntry } from '../../../data/entities/BookKnowledgeEntry';
import { Logger } from '../../../utils/AppLog';
import { KnowledgeDaoSource } from './KnowledgeDataSource';
import {
  KnowledgeDetailUiState,
  KnowledgeEntryUi,
  KnowledgeJson,
  KnowledgeListUiState,
  KnowledgeType,
  randomUuid,
  SOURCE_USER,
  toIntOrNull,
} from './KnowledgeModels';
import { KnowledgeEditField, KnowledgeEmpty, KnowledgeHeader, KnowledgeTagEditor } from './KnowledgeSharedComponents';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';

/**
 * 知识条目列表 + 详情。
 *
 * 上游：
 *   ui/book/knowledge/BookKnowledgeListScreen.kt（170 行）+ BookKnowledgeListViewModel.kt（100 行）
 *   ui/book/knowledge/BookKnowledgeDetailScreen.kt（230 行）+ BookKnowledgeDetailViewModel.kt（208 行）
 *   ui/book/knowledge/BookKnowledgeListContract.kt（68 行）
 *
 * 行为逐条对齐上游 ViewModel：
 *   - 列表：类型过滤（全部/世界规则/地点/势力/物品/术语/时间线/风格/主题），读 searchKnowledgeEntries(limit 50)，
 *     条目摘要取 content 前 100 字；
 *   - 详情：按 entryId 在 searchKnowledgeEntries(limit 200) 里找（上游就是这么找的，没有单条查询），
 *     标题空报「标题不能为空」，保存写 upsertKnowledgeEntry（新建 id 用随机 uuid、source=user、confidence=1、
 *     createdAt 保留、updatedAt=now），删除走 deleteKnowledgeEntry 后返回上一页。
 *   - 关键词：JSON 字符串数组 <-> chip 列表，新增去重、删除按索引。
 */
@Component
export struct BookKnowledgeListScreen {
  @State uiState: KnowledgeListUiState = new KnowledgeListUiState();
  @State busy: boolean = false;

  bookUrl: string = '';
  onBack: () => void = () => {};
  onOpenDetail: (entryId: string) => void = () => {};

  private source: KnowledgeDaoSource = new KnowledgeDaoSource();

  aboutToAppear(): void {
    this.uiState.bookUrl = this.bookUrl;
    this.reload();
  }

  private async reload(): Promise<void> {
    this.busy = true;
    try {
      const type: string | null = this.uiState.typeFilter.length === 0 ? null : this.uiState.typeFilter;
      const entries: BookKnowledgeEntry[] = await this.source.searchKnowledgeEntries(
        this.uiState.bookUrl, '', type, null, 50);
      const items: KnowledgeEntryUi[] = [];
      for (const entry of entries) {
        const item: KnowledgeEntryUi = new KnowledgeEntryUi();
        item.id = entry.id;
        item.type = entry.type;
        item.title = entry.title;
        item.summary = entry.content.length > 100 ? entry.content.substring(0, 100) : entry.content;
        item.source = entry.source;
        items.push(item);
      }
      this.uiState.isLoading = false;
      this.uiState.entries = items;
    } catch (err) {
      Logger.error('BookKnowledgeListScreen.reload failed: ' + (err as Error).message);
      this.toast('加载知识列表失败');
    } finally {
      this.busy = false;
    }
  }

  private toast(message: ResourceStr): void {
    const context: common.Context | undefined = this.getUIContext().getHostContext();
    let text: string = '';
    if (typeof message === 'string') {
      text = message as string;
    } else if (context !== undefined) {
      text = context.resourceManager.getStringSync((message as Resource).id);
    }
    this.getUIContext().getPromptAction().showToast({ message: text, duration: 2000 });
  }

  private setFilter(type: string): void {
    this.uiState.typeFilter = type;
    this.reload();
  }

  @Builder
  filterChip(label: string, type: string) {
    Button(label)
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 30 })
      .margin({ right: 6, bottom: 6 })
      .backgroundColor(this.uiState.typeFilter === type ? HosColors.emphasize : HosColors.componentNormal)
      .fontColor(this.uiState.typeFilter === type ? HosColors.onEmphasize : HosColors.textTertiary)
      .onClick(() => {
        this.setFilter(type);
      })
  }

  build() {
    Column() {
      KnowledgeHeader({
        title: $r('app.string.knowledge_list'),
        actionLabel: '新增知识',
        onBack: () => {
          this.onBack();
        },
        onAction: () => {
          this.onOpenDetail('');
        }
      })

      Flex({ wrap: FlexWrap.Wrap }) {
        this.filterChip('全部', '')
        ForEach(KnowledgeType.options(), (type: string) => {
          this.filterChip(KnowledgeType.label(type), type)
        }, (type: string) => type)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 4, bottom: 4 })

      if (this.uiState.entries.length === 0 && !this.busy) {
        KnowledgeEmpty({ text: $r('app.string.knowledge_empty_hint') })
      } else {
        List() {
          ForEach(this.uiState.entries, (item: KnowledgeEntryUi) => {
            ListItem() {
              Column() {
                Row() {
                  Text(item.title)
                    .fontSize(HosType.subtitle1)
                    .fontColor(HosColors.textPrimary)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(KnowledgeType.label(item.type))
                    .fontSize(HosType.caption)
                    .fontColor(HosColors.emphasize)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .backgroundColor(HosColors.selectionContainer)
                    .borderRadius(HosRadius.grid)
                }
                .width('100%')

                Text(item.summary)
                  .fontSize(HosType.body3)
                  .fontColor(HosColors.textSecondary)
                  .margin({ top: 4 })
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }
              .width('100%')
              .padding(14)
              .backgroundColor(HosColors.surface)
              .borderRadius(HosRadius.card)
              .margin({ left: 12, right: 12, top: 6 })
              .alignItems(HorizontalAlign.Start)
              .onClick(() => {
                this.onOpenDetail(item.id);
              })
            }
          }, (item: KnowledgeEntryUi) => item.id)
        }
        .layoutWeight(1)
        .width('100%')
      }

      if (this.busy) {
        Column() {
          LoadingProgress()
            .width(32)
            .height(32)
            .color(HosColors.emphasize)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}

@Component
export struct BookKnowledgeDetailScreen {
  @State uiState: KnowledgeDetailUiState = new KnowledgeDetailUiState();
  @State busy: boolean = false;

  bookUrl: string = '';
  entryId: string = '';
  onBack: () => void = () => {};

  private source: KnowledgeDaoSource = new KnowledgeDaoSource();
  private currentEntry: BookKnowledgeEntry | null = null;

  aboutToAppear(): void {
    this.uiState.bookUrl = this.bookUrl;
    this.uiState.entryId = this.entryId;
    this.load();
  }

  private async load(): Promise<void> {
    if (this.uiState.entryId.length === 0) {
      return;
    }
    this.busy = true;
    try {
      const entries: BookKnowledgeEntry[] = await this.source.searchKnowledgeEntries(
        this.uiState.bookUrl, '', null, null, 200);
      let found: BookKnowledgeEntry | null = null;
      for (const entry of entries) {
        if (entry.id === this.uiState.entryId) {
          found = entry;
          break;
        }
      }
      this.currentEntry = found;
      if (found !== null) {
        this.uiState.type = found.type;
        this.uiState.title = found.title;
        this.uiState.content = found.content;
        this.uiState.keywords = KnowledgeJson.toStringList(found.keywordsJson);
        this.uiState.scopeStartChapter = found.scopeStartChapter === null
          ? '' : found.scopeStartChapter.toString();
        this.uiState.scopeEndChapter = found.scopeEndChapter === null
          ? '' : found.scopeEndChapter.toString();
        this.uiState.priority = found.priority;
      } else {
        this.toast($r('app.string.knowledge_not_found'));
      }
      this.uiState.isLoading = false;
    } catch (err) {
      Logger.error('BookKnowledgeDetailScreen.load failed: ' + (err as Error).message);
      this.toast('加载知识条目失败');
    } finally {
      this.busy = false;
    }
  }

  private toast(message: ResourceStr): void {
    const context: common.Context | undefined = this.getUIContext().getHostContext();
    let text: string = '';
    if (typeof message === 'string') {
      text = message as string;
    } else if (context !== undefined) {
      text = context.resourceManager.getStringSync((message as Resource).id);
    }
    this.getUIContext().getPromptAction().showToast({ message: text, duration: 2000 });
  }

  private async save(): Promise<void> {
    const title: string = this.uiState.title.trim();
    if (title.length === 0) {
      this.toast($r('app.string.knowledge_title_empty'));
      return;
    }
    this.busy = true;
    try {
      const now: number = Date.now();
      const existing: BookKnowledgeEntry | null = this.currentEntry;
      const entry: BookKnowledgeEntry = new BookKnowledgeEntry();
      entry.id = existing !== null ? existing.id
        : (this.uiState.entryId.length > 0 ? this.uiState.entryId : randomUuid());
      entry.bookUrl = this.uiState.bookUrl;
      entry.type = this.uiState.type;
      entry.title = title;
      entry.keywordsJson = KnowledgeJson.fromStringList(this.uiState.keywords);
      entry.content = this.uiState.content.trim();
      entry.scopeStartChapter = toIntOrNull(this.uiState.scopeStartChapter);
      entry.scopeEndChapter = toIntOrNull(this.uiState.scopeEndChapter);
      entry.priority = this.uiState.priority;
      entry.source = existing !== null ? existing.source : SOURCE_USER;
      entry.confidence = existing !== null ? existing.confidence : 1;
      entry.schemaVersion = existing !== null ? existing.schemaVersion : 1;
      entry.createdAt = existing !== null ? existing.createdAt : now;
      entry.updatedAt = now;
      await this.source.upsertKnowledgeEntry(entry);
      this.currentEntry = entry;
      this.uiState.entryId = entry.id;
      this.toast($r('app.string.knowledge_saved'));
    } catch (err) {
      Logger.error('BookKnowledgeDetailScreen.save failed: ' + (err as Error).message);
      this.toast('保存失败');
    } finally {
      this.busy = false;
    }
  }

  private async delete(): Promise<void> {
    if (this.currentEntry === null) {
      return;
    }
    this.busy = true;
    try {
      await this.source.deleteKnowledgeEntry(this.currentEntry.id);
      this.toast('已删除');
      this.onBack();
    } catch (err) {
      Logger.error('BookKnowledgeDetailScreen.delete failed: ' + (err as Error).message);
      this.toast('删除失败');
    } finally {
      this.busy = false;
    }
  }

  private confirmDelete(): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除知识条目？',
      message: '删除后无法恢复。',
      autoCancel: true,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {
        }
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: HosColors.warning,
        action: () => {
          this.delete();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  @Builder
  typeChip(label: string, type: string) {
    Button(label)
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 30 })
      .margin({ right: 6, bottom: 6 })
      .backgroundColor(this.uiState.type === type ? HosColors.emphasize : HosColors.componentNormal)
      .fontColor(this.uiState.type === type ? HosColors.onEmphasize : HosColors.textTertiary)
      .onClick(() => {
        this.uiState.type = type;
      })
  }

  build() {
    Column() {
      KnowledgeHeader({
        title: this.uiState.entryId.length > 0 ? '知识详情' : '新增知识',
        actionLabel: '保存',
        onBack: () => {
          this.onBack();
        },
        onAction: () => {
          this.save();
        }
      })

      Scroll() {
        Column() {
          Text($r('app.string.knowledge_type'))
            .fontSize(HosType.caption)
            .fontColor(HosColors.textSecondary)
            .width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(KnowledgeType.options(), (type: string) => {
              this.typeChip(KnowledgeType.label(type), type)
            }, (type: string) => type)
          }
          .width('100%')
          .margin({ top: 6 })

          KnowledgeEditField({
            label: $r('app.string.knowledge_title'),
            value: this.uiState.title,
            placeholder: '输入标题',
            onChange: (value: string) => {
              this.uiState.title = value;
            }
          })
          KnowledgeEditField({
            label: $r('app.string.knowledge_content'),
            value: this.uiState.content,
            placeholder: '输入内容',
            multiline: true,
            onChange: (value: string) => {
              this.uiState.content = value;
            }
          })

          KnowledgeTagEditor({
            title: '关键词',
            tags: this.uiState.keywords,
            onAddTag: (tag: string) => {
              if (this.uiState.keywords.indexOf(tag) < 0) {
                this.uiState.keywords = this.uiState.keywords.concat([tag]);
              }
            },
            onRemoveTag: (index: number) => {
              const next: string[] = this.uiState.keywords.slice();
              next.splice(index, 1);
              this.uiState.keywords = next;
            }
          })

          Row() {
            Column() {
              KnowledgeEditField({
                label: $r('app.string.knowledge_scope_start'),
                value: this.uiState.scopeStartChapter,
                placeholder: '空 = 不限',
                onChange: (value: string) => {
                  this.uiState.scopeStartChapter = value;
                }
              })
            }
            .layoutWeight(1)

            Column() {
              KnowledgeEditField({
                label: $r('app.string.knowledge_scope_end'),
                value: this.uiState.scopeEndChapter,
                placeholder: '空 = 不限',
                onChange: (value: string) => {
                  this.uiState.scopeEndChapter = value;
                }
              })
            }
            .layoutWeight(1)
            .margin({ left: 8 })
          }
          .width('100%')

          KnowledgeEditField({
            label: '优先级（数字越大越靠前）',
            value: this.uiState.priority.toString(),
            placeholder: '0',
            onChange: (value: string) => {
              const parsed: number | null = toIntOrNull(value);
              this.uiState.priority = parsed === null ? 0 : parsed;
            }
          })

          if (this.uiState.entryId.length > 0) {
            Button('删除知识条目')
              .width('100%')
              .constraintSize({ minHeight: 44 })
              .fontSize(HosType.body2)
              .backgroundColor(HosColors.dangerContainer)
              .fontColor(HosColors.warning)
              .margin({ top: 16, bottom: 24 })
              .onClick(() => {
                this.confirmDelete();
              })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 24 })
      }
      .layoutWeight(1)

      if (this.busy) {
        Column() {
          LoadingProgress()
            .width(32)
            .height(32)
            .color(HosColors.emphasize)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
