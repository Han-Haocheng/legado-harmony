import { common } from '@kit.AbilityKit';
import { BookCharacterEvent } from '../../../data/entities/BookCharacterEvent';
import { BookCharacterProfile } from '../../../data/entities/BookCharacterProfile';
import { Logger } from '../../../utils/AppLog';
import { KnowledgeDaoSource } from './KnowledgeDataSource';
import {
  EventDetailUiState,
  EventListItemUi,
  EventListUiState,
  randomUuid,
  SOURCE_USER,
  toIntOrNull,
} from './KnowledgeModels';
import { KnowledgeEditField, KnowledgeEmpty, KnowledgeHeader } from './KnowledgeSharedComponents';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';

/**
 * 剧情事件列表 + 详情。
 *
 * 上游：
 *   ui/book/knowledge/BookEventListScreen.kt（175 行）+ BookEventListViewModel.kt（98 行）
 *   ui/book/knowledge/BookEventDetailScreen.kt（128 行）+ BookEventDetailViewModel.kt（175 行）
 *   ui/book/knowledge/BookEventListContract.kt（58 行）
 *
 * 行为对齐上游 ViewModel：
 *   - 列表：getCharacterEvents(characterId = null, maxChapterIndex = null, limit 100) + getCharacterProfiles(200)
 *     组合出角色名；
 *   - 详情：在 getCharacterEvents(limit 200) 里按 id 找（上游同款做法），角色名按下拉表反查；
 *   - 保存：内容不能空；角色名非空时先 getCharacterProfile(bookUrl, 名字)，找不到就新建一个 user 档案再绑定；
 *     upsertCharacterEvent，createdAt 保留、updatedAt = now、source 默认 user。
 */
@Component
export struct BookEventListScreen {
  @State uiState: EventListUiState = new EventListUiState();
  @State busy: boolean = false;

  bookUrl: string = '';
  onBack: () => void = () => {};
  onOpenDetail: (eventId: string) => void = () => {};

  private source: KnowledgeDaoSource = new KnowledgeDaoSource();

  aboutToAppear(): void {
    this.uiState.bookUrl = this.bookUrl;
    this.reload();
  }

  private async reload(): Promise<void> {
    this.busy = true;
    try {
      const events: BookCharacterEvent[] = await this.source.getCharacterEvents(
        this.uiState.bookUrl, null, null, 100);
      const profiles: BookCharacterProfile[] = await this.source.getCharacterProfiles(
        this.uiState.bookUrl, 200);
      const nameMap: Map<string, string> = new Map<string, string>();
      for (const profile of profiles) {
        nameMap.set(profile.id, profile.name);
      }
      const items: EventListItemUi[] = [];
      for (const event of events) {
        const item: EventListItemUi = new EventListItemUi();
        item.id = event.id;
        item.chapterTitle = event.chapterTitle;
        item.eventTimeText = event.eventTimeText;
        item.content = event.content;
        item.importance = event.importance;
        item.characterName = nameMap.get(event.characterId) ?? '';
        items.push(item);
      }
      this.uiState.isLoading = false;
      this.uiState.entries = items;
    } catch (err) {
      Logger.error('BookEventListScreen.reload failed: ' + (err as Error).message);
      this.toast('加载事件列表失败');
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

  private importanceText(value: number): string {
    if (value <= 0) {
      return '';
    }
    let stars: string = '';
    for (let i: number = 0; i < value && i < 5; i++) {
      stars += '★';
    }
    return stars;
  }

  build() {
    Column() {
      KnowledgeHeader({
        title: $r('app.string.event_list'),
        actionLabel: '新增事件',
        onBack: () => {
          this.onBack();
        },
        onAction: () => {
          this.onOpenDetail('');
        }
      })

      if (this.uiState.entries.length === 0 && !this.busy) {
        KnowledgeEmpty({ text: $r('app.string.event_empty_hint') })
      } else {
        List() {
          ForEach(this.uiState.entries, (item: EventListItemUi) => {
            ListItem() {
              Column() {
                Row() {
                  Text(item.characterName.length > 0 ? item.characterName : '未关联人物')
                    .fontSize(HosType.caption)
                    .fontColor(HosColors.emphasize)
                    .layoutWeight(1)
                  Text(this.importanceText(item.importance))
                    .fontSize(HosType.caption)
                    .fontColor(HosColors.alert)
                }
                .width('100%')

                Text(item.content)
                  .fontSize(HosType.body2)
                  .fontColor(HosColors.textPrimary)
                  .margin({ top: 4 })
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')

                Text((item.chapterTitle.length > 0 ? item.chapterTitle : '未关联章节')
                  + (item.eventTimeText.length > 0 ? ' · ' + item.eventTimeText : ''))
                  .fontSize(HosType.caption)
                  .fontColor(HosColors.textSecondary)
                  .margin({ top: 4 })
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
          }, (item: EventListItemUi) => item.id)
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
export struct BookEventDetailScreen {
  @State uiState: EventDetailUiState = new EventDetailUiState();
  @State busy: boolean = false;

  bookUrl: string = '';
  eventId: string = '';
  onBack: () => void = () => {};

  private source: KnowledgeDaoSource = new KnowledgeDaoSource();
  private currentEvent: BookCharacterEvent | null = null;

  aboutToAppear(): void {
    this.uiState.bookUrl = this.bookUrl;
    this.uiState.eventId = this.eventId;
    this.load();
  }

  private async load(): Promise<void> {
    if (this.uiState.eventId.length === 0) {
      return;
    }
    this.busy = true;
    try {
      const events: BookCharacterEvent[] = await this.source.getCharacterEvents(
        this.uiState.bookUrl, null, null, 200);
      let found: BookCharacterEvent | null = null;
      for (const event of events) {
        if (event.id === this.uiState.eventId) {
          found = event;
          break;
        }
      }
      this.currentEvent = found;
      if (found !== null) {
        const profiles: BookCharacterProfile[] = await this.source.getCharacterProfiles(
          this.uiState.bookUrl, 200);
        let characterName: string = '';
        for (const profile of profiles) {
          if (profile.id === found.characterId) {
            characterName = profile.name;
            break;
          }
        }
        this.uiState.characterName = characterName;
        this.uiState.chapterTitle = found.chapterTitle;
        this.uiState.eventTimeText = found.eventTimeText;
        this.uiState.content = found.content;
        this.uiState.importance = found.importance;
      } else {
        this.toast($r('app.string.event_not_found'));
      }
      this.uiState.isLoading = false;
    } catch (err) {
      Logger.error('BookEventDetailScreen.load failed: ' + (err as Error).message);
      this.toast('加载事件失败');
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
    const content: string = this.uiState.content.trim();
    if (content.length === 0) {
      this.toast($r('app.string.event_content_empty'));
      return;
    }
    this.busy = true;
    try {
      const characterName: string = this.uiState.characterName.trim();
      let characterId: string = '';
      if (characterName.length > 0) {
        const existingProfile: BookCharacterProfile | null =
          await this.source.getCharacterProfile(this.uiState.bookUrl, characterName);
        if (existingProfile !== null) {
          characterId = existingProfile.id;
        } else {
          const now: number = Date.now();
          const profile: BookCharacterProfile = new BookCharacterProfile();
          profile.id = randomUuid();
          profile.bookUrl = this.uiState.bookUrl;
          profile.name = characterName;
          profile.source = SOURCE_USER;
          profile.createdAt = now;
          profile.updatedAt = now;
          await this.source.upsertCharacterProfile(profile);
          characterId = profile.id;
        }
      }

      const now: number = Date.now();
      const existing: BookCharacterEvent | null = this.currentEvent;
      const event: BookCharacterEvent = new BookCharacterEvent();
      event.id = existing !== null ? existing.id
        : (this.uiState.eventId.length > 0 ? this.uiState.eventId : randomUuid());
      event.bookUrl = this.uiState.bookUrl;
      event.characterId = characterId;
      event.chapterTitle = this.uiState.chapterTitle.trim();
      event.eventTimeText = this.uiState.eventTimeText.trim();
      event.content = content;
      event.importance = this.uiState.importance;
      event.source = existing !== null ? existing.source : SOURCE_USER;
      event.confidence = existing !== null ? existing.confidence : 1;
      event.schemaVersion = existing !== null ? existing.schemaVersion : 1;
      event.createdAt = existing !== null ? existing.createdAt : now;
      event.updatedAt = now;
      await this.source.upsertCharacterEvent(event);
      this.currentEvent = event;
      this.uiState.eventId = event.id;
      this.toast($r('app.string.knowledge_saved'));
    } catch (err) {
      Logger.error('BookEventDetailScreen.save failed: ' + (err as Error).message);
      this.toast('保存失败');
    } finally {
      this.busy = false;
    }
  }

  @Builder
  importanceChip(value: number) {
    Button(value.toString())
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 30 })
      .width(36)
      .margin({ right: 6 })
      .backgroundColor(this.uiState.importance === value ? HosColors.emphasize : HosColors.componentNormal)
      .fontColor(this.uiState.importance === value ? HosColors.onEmphasize : HosColors.textTertiary)
      .onClick(() => {
        this.uiState.importance = value;
      })
  }

  build() {
    Column() {
      KnowledgeHeader({
        title: this.uiState.eventId.length > 0 ? '事件详情' : '新增事件',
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
          KnowledgeEditField({
            label: '角色名（保存时按名字绑定，找不到会新建人物档案）',
            value: this.uiState.characterName,
            placeholder: '可留空',
            onChange: (value: string) => {
              this.uiState.characterName = value;
            }
          })
          KnowledgeEditField({
            label: $r('app.string.event_chapter_title'),
            value: this.uiState.chapterTitle,
            placeholder: '可留空',
            onChange: (value: string) => {
              this.uiState.chapterTitle = value;
            }
          })
          KnowledgeEditField({
            label: $r('app.string.event_time_text'),
            value: this.uiState.eventTimeText,
            placeholder: '例如：第三章前夕',
            onChange: (value: string) => {
              this.uiState.eventTimeText = value;
            }
          })
          KnowledgeEditField({
            label: $r('app.string.event_content'),
            value: this.uiState.content,
            placeholder: '必填',
            multiline: true,
            onChange: (value: string) => {
              this.uiState.content = value;
            }
          })

          Text('重要度')
            .fontSize(HosType.caption)
            .fontColor(HosColors.textSecondary)
            .width('100%')
          Row() {
            this.importanceChip(0)
            this.importanceChip(1)
            this.importanceChip(2)
            this.importanceChip(3)
            this.importanceChip(4)
            this.importanceChip(5)
          }
          .width('100%')
          .margin({ top: 6, bottom: 24 })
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
