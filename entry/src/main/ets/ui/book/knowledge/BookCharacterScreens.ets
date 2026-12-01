import { common } from '@kit.AbilityKit';
import { BookCharacterEvent } from '../../../data/entities/BookCharacterEvent';
import { BookCharacterProfile } from '../../../data/entities/BookCharacterProfile';
import { BookCharacterRelation } from '../../../data/entities/BookCharacterRelation';
import { Logger } from '../../../utils/AppLog';
import { KnowledgeDaoSource } from './KnowledgeDataSource';
import {
  CharacterDetailUiState,
  CharacterEventUi,
  CharacterListItemUi,
  CharacterListUiState,
  CharacterRelationUi,
  CharacterRole,
  KnowledgeJson,
  NetworkEdgeUi,
  randomUuid,
  SOURCE_USER,
  VoiceAgeBand,
  VoiceGender,
} from './KnowledgeModels';
import {
  KnowledgeEditField,
  KnowledgeEmpty,
  KnowledgeHeader,
  KnowledgeTagEditor,
} from './KnowledgeSharedComponents';
import { HosColors, HosType, HosRadius, HosSpacing } from '../../theme/HosTokens';

/**
 * 人物：列表 + 详情 + 关系网。
 *
 * 上游：
 *   ui/book/knowledge/BookCharacterListScreen.kt（422 行）+ BookCharacterListViewModel.kt（297 行）
 *   ui/book/knowledge/BookCharacterDetailScreen.kt（572 行）+ BookCharacterDetailViewModel.kt（298 行）
 *   ui/book/knowledge/BookCharacterNetworkScreen.kt（423 行）+ BookCharacterNetworkViewModel.kt（288 行）
 *   ui/book/knowledge/BookCharacterListContract.kt（64 行）
 *   ui/book/knowledge/{CharacterAvatarImage,CharacterAvatarSourceSheet,CharacterAvatarCropDialog}.kt（426 行）
 *
 * 行为对齐上游 ViewModel：列表按 role 过滤并按 ROLE_ORDER 排序（主角在前、未分类最后），
 * tags/aliases 用 JSON 字符串数组；详情载入档案 + 事记(30) + 关系(80) + 同书人物名表(80)；
 * 保存要求名字非空，新建 id 随机、source=user、confidence=1、schemaVersion=1、createdAt 保留；
 * 删除可选同时删关系 / 事记（上游 deleteCharacterProfile(deleteRelations, deleteEvents)）。
 *
 * 差异（已在 README 记录）：
 * - 头像：上游可相册选图 + 裁剪（CharacterAvatarCropDialog）；本 SDK 无 ActivityResult 等价物，
 *   这里只保留"图片链接/本地路径"输入与头像展示，选图裁剪入口给未移植提示，不伪造。
 * - 关系网：上游是力导向图（Canvas 绘制 + 拖拽）；这里改为按人物分组的关系列表。
 * - AI 识别人物：上游 IdentifyBookCharactersUseCase + AiArtifact 任务流；AI 子系统未移植，入口给提示。
 */

@Component
export struct BookCharacterListScreen {
  @State uiState: CharacterListUiState = new CharacterListUiState();
  @State busy: boolean = false;

  bookUrl: string = '';
  onBack: () => void = () => {};
  onOpenDetail: (characterId: string) => void = () => {};

  private source: KnowledgeDaoSource = new KnowledgeDaoSource();
  private allProfiles: BookCharacterProfile[] = [];

  aboutToAppear(): void {
    this.uiState.bookUrl = this.bookUrl;
    this.reload();
  }

  private async reload(): Promise<void> {
    this.busy = true;
    try {
      this.allProfiles = await this.source.getCharacterProfiles(this.uiState.bookUrl, 200);
      this.applyFilter();
    } catch (err) {
      Logger.error('BookCharacterListScreen.reload failed: ' + (err as Error).message);
      this.toast('加载人物失败');
    } finally {
      this.busy = false;
    }
  }

  private applyFilter(): void {
    const filter: string = this.uiState.roleFilter;
    const filtered: BookCharacterProfile[] = [];
    for (const profile of this.allProfiles) {
      if (filter.length === 0 || profile.role === filter) {
        filtered.push(profile);
      }
    }
    filtered.sort((a: BookCharacterProfile, b: BookCharacterProfile) =>
      CharacterRole.order(a.role) - CharacterRole.order(b.role));
    const items: CharacterListItemUi[] = [];
    for (const profile of filtered) {
      const item: CharacterListItemUi = new CharacterListItemUi();
      item.id = profile.id;
      item.name = profile.name;
      item.avatarUri = profile.avatarUri === null ? '' : profile.avatarUri;
      item.role = profile.role;
      item.summary = profile.summary;
      item.tags = KnowledgeJson.toStringList(profile.tagsJson).join(', ');
      items.push(item);
    }
    this.uiState.isLoading = false;
    this.uiState.characters = items;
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

  private setRoleFilter(role: string): void {
    this.uiState.roleFilter = role;
    this.applyFilter();
  }

  @Builder
  roleChip(label: string, role: string) {
    Button(label)
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 30 })
      .margin({ right: 6, bottom: 6 })
      .backgroundColor(this.uiState.roleFilter === role ? HosColors.emphasize : HosColors.componentNormal)
      .fontColor(this.uiState.roleFilter === role ? HosColors.onEmphasize : HosColors.textTertiary)
      .onClick(() => {
        this.setRoleFilter(role);
      })
  }

  @Builder
  avatar(item: CharacterListItemUi) {
    if (item.avatarUri.length > 0) {
      Image(item.avatarUri)
        .width(40)
        .height(40)
        .borderRadius(HosRadius.button)
        .objectFit(ImageFit.Cover)
        .backgroundColor(HosColors.componentNormal)
    } else {
      Text(item.name.length > 0 ? item.name.substring(0, 1) : '?')
        .width(40)
        .constraintSize({ minHeight: 40 })
        .borderRadius(HosRadius.button)
        .backgroundColor(HosColors.componentNormal)
        .fontSize(HosType.subtitle1)
        .fontColor(HosColors.textSecondary)
        .textAlign(TextAlign.Center)
    }
  }

  build() {
    Column() {
      KnowledgeHeader({
        title: '人物列表',
        actionLabel: '新增',
        onBack: () => {
          this.onBack();
        },
        onAction: () => {
          this.onOpenDetail('');
        }
      })

      Flex({ wrap: FlexWrap.Wrap }) {
        this.roleChip('全部', '')
        this.roleChip('男主', CharacterRole.MALE_LEAD)
        this.roleChip('女主', CharacterRole.FEMALE_LEAD)
        this.roleChip('男配', CharacterRole.MALE_SUPPORTING)
        this.roleChip('女配', CharacterRole.FEMALE_SUPPORTING)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 4, bottom: 4 })

      if (this.uiState.characters.length === 0 && !this.busy) {
        KnowledgeEmpty({ text: $r('app.string.character_empty_hint') })
      } else {
        List() {
          ForEach(this.uiState.characters, (item: CharacterListItemUi) => {
            ListItem() {
              Row() {
                this.avatar(item)
                Column() {
                  Row() {
                    Text(item.name)
                      .fontSize(HosType.subtitle1)
                      .fontColor(HosColors.textPrimary)
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(CharacterRole.label(item.role))
                      .fontSize(HosType.caption)
                      .fontColor(HosColors.emphasize)
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .backgroundColor(HosColors.selectionContainer)
                      .borderRadius(HosRadius.grid)
                  }
                  .width('100%')

                  if (item.tags.length > 0) {
                    Text(item.tags)
                      .fontSize(HosType.caption)
                      .fontColor(HosColors.textSecondary)
                      .margin({ top: 2 })
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }
                  Text(item.summary.length > 0 ? item.summary : '暂无简介')
                    .fontSize(HosType.caption)
                    .fontColor(item.summary.length > 0 ? HosColors.textSecondary : HosColors.textTertiary)
                    .margin({ top: 2 })
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                .margin({ left: 10 })
              }
              .width('100%')
              .padding(14)
              .backgroundColor(HosColors.surface)
              .borderRadius(HosRadius.card)
              .margin({ left: 12, right: 12, top: 6 })
              .onClick(() => {
                this.onOpenDetail(item.id);
              })
            }
          }, (item: CharacterListItemUi) => item.id)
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
export struct BookCharacterDetailScreen {
  @State uiState: CharacterDetailUiState = new CharacterDetailUiState();
  @State busy: boolean = false;
  @State deleteOptionsVisible: boolean = false;
  @State deleteRelations: boolean = false;
  @State deleteEvents: boolean = false;

  bookUrl: string = '';
  characterId: string = '';
  onBack: () => void = () => {};
  onOpenNetwork: () => void = () => {};

  private source: KnowledgeDaoSource = new KnowledgeDaoSource();
  private currentProfile: BookCharacterProfile | null = null;

  aboutToAppear(): void {
    this.uiState.bookUrl = this.bookUrl;
    this.uiState.characterId = this.characterId;
    this.load();
  }

  private async load(): Promise<void> {
    this.busy = true;
    try {
      let profile: BookCharacterProfile | null = null;
      if (this.uiState.characterId.length > 0) {
        profile = await this.source.getCharacterProfile(this.uiState.bookUrl, this.uiState.characterId);
      }
      this.currentProfile = profile;

      let events: BookCharacterEvent[] = [];
      let relations: BookCharacterRelation[] = [];
      if (profile !== null) {
        events = await this.source.getCharacterEvents(this.uiState.bookUrl, profile.id, null, 30);
        relations = await this.source.getCharacterRelations(this.uiState.bookUrl, profile.id, 80);
      }
      const profiles: BookCharacterProfile[] = await this.source.getCharacterProfiles(
        this.uiState.bookUrl, 80);
      const nameMap: Map<string, string> = new Map<string, string>();
      for (const item of profiles) {
        nameMap.set(item.id, item.name);
      }

      if (profile !== null) {
        this.uiState.characterId = profile.id;
        this.uiState.name = profile.name;
        this.uiState.aliasesText = KnowledgeJson.aliasesToText(profile.aliasesJson);
        this.uiState.avatarUri = profile.avatarUri === null ? '' : profile.avatarUri;
        this.uiState.tags = KnowledgeJson.toStringList(profile.tagsJson);
        this.uiState.role = profile.role;
        this.uiState.voiceGender = profile.voiceGender;
        this.uiState.voicePool = profile.voiceAgeBand;
        this.uiState.personality = profile.personality;
        this.uiState.summary = profile.summary;
      }

      const eventItems: CharacterEventUi[] = [];
      for (const event of events) {
        const item: CharacterEventUi = new CharacterEventUi();
        item.id = event.id;
        const parts: string[] = [];
        if (event.chapterTitle.length > 0) {
          parts.push(event.chapterTitle);
        }
        if (event.eventTimeText.length > 0) {
          parts.push(event.eventTimeText);
        }
        item.title = parts.length > 0 ? parts.join(' · ') : '事记';
        item.content = event.content;
        eventItems.push(item);
      }
      const relationItems: CharacterRelationUi[] = [];
      for (const relation of relations) {
        const item: CharacterRelationUi = new CharacterRelationUi();
        item.id = relation.id;
        item.fromName = nameMap.get(relation.fromCharacterId) ?? '';
        item.toName = nameMap.get(relation.toCharacterId) ?? '';
        item.relationType = relation.relationType;
        item.summary = relation.summary;
        item.attitude = relation.attitude;
        relationItems.push(item);
      }
      this.uiState.events = eventItems;
      this.uiState.relations = relationItems;
      this.uiState.isLoading = false;
    } catch (err) {
      Logger.error('BookCharacterDetailScreen.load failed: ' + (err as Error).message);
      this.toast('加载人物失败');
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
    const name: string = this.uiState.name.trim();
    if (name.length === 0) {
      this.toast($r('app.string.character_name_empty'));
      return;
    }
    this.busy = true;
    try {
      const now: number = Date.now();
      const existing: BookCharacterProfile | null = this.currentProfile;
      const profile: BookCharacterProfile = new BookCharacterProfile();
      profile.id = existing !== null ? existing.id
        : (this.uiState.characterId.length > 0 ? this.uiState.characterId : randomUuid());
      profile.bookUrl = this.uiState.bookUrl;
      profile.name = name;
      profile.aliasesJson = KnowledgeJson.aliasesFromText(this.uiState.aliasesText);
      profile.avatarUri = this.uiState.avatarUri.trim().length > 0 ? this.uiState.avatarUri.trim() : null;
      profile.tagsJson = KnowledgeJson.fromStringList(this.uiState.tags);
      profile.role = this.uiState.role;
      profile.voiceGender = this.uiState.voiceGender;
      profile.voiceAgeBand = this.uiState.voicePool;
      profile.personality = this.uiState.personality.trim();
      profile.summary = this.uiState.summary.trim();
      profile.status = existing !== null ? existing.status : 1;
      profile.source = SOURCE_USER;
      profile.confidence = existing !== null ? existing.confidence : 1;
      profile.schemaVersion = existing !== null ? existing.schemaVersion : 1;
      profile.createdAt = existing !== null ? existing.createdAt : now;
      profile.updatedAt = now;
      await this.source.upsertCharacterProfile(profile);
      this.currentProfile = profile;
      this.uiState.characterId = profile.id;
      this.toast($r('app.string.character_saved'));
    } catch (err) {
      Logger.error('BookCharacterDetailScreen.save failed: ' + (err as Error).message);
      this.toast('保存人物失败');
    } finally {
      this.busy = false;
    }
  }

  private async doDelete(): Promise<void> {
    if (this.currentProfile === null) {
      return;
    }
    this.busy = true;
    try {
      await this.source.deleteCharacterProfile(this.uiState.bookUrl, this.currentProfile.id,
        this.deleteRelations, this.deleteEvents);
      this.toast($r('app.string.character_deleted'));
      this.onBack();
    } catch (err) {
      Logger.error('BookCharacterDetailScreen.delete failed: ' + (err as Error).message);
      this.toast('删除失败');
    } finally {
      this.busy = false;
      this.deleteOptionsVisible = false;
    }
  }

  @Builder
  roleChip(label: string, role: string) {
    Button(label)
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 30 })
      .margin({ right: 6, bottom: 6 })
      .backgroundColor(this.uiState.role === role ? HosColors.emphasize : HosColors.componentNormal)
      .fontColor(this.uiState.role === role ? HosColors.onEmphasize : HosColors.textTertiary)
      .onClick(() => {
        this.uiState.role = role;
      })
  }

  @Builder
  voiceGenderChip(label: string, value: string) {
    Button(label)
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 30 })
      .margin({ right: 6, bottom: 6 })
      .backgroundColor(this.uiState.voiceGender === value ? HosColors.emphasize : HosColors.componentNormal)
      .fontColor(this.uiState.voiceGender === value ? HosColors.onEmphasize : HosColors.textTertiary)
      .onClick(() => {
        this.uiState.voiceGender = value;
      })
  }

  @Builder
  voicePoolChip(label: string, value: string) {
    Button(label)
      .fontSize(HosType.body3)
      .constraintSize({ minHeight: 30 })
      .margin({ right: 6, bottom: 6 })
      .backgroundColor(this.uiState.voicePool === value ? HosColors.emphasize : HosColors.componentNormal)
      .fontColor(this.uiState.voicePool === value ? HosColors.onEmphasize : HosColors.textTertiary)
      .onClick(() => {
        this.uiState.voicePool = value;
      })
  }

  @Builder
  sectionTitle(text: ResourceStr) {
    Text(text)
      .fontSize(HosType.body2)
      .fontWeight(FontWeight.Medium)
      .fontColor(HosColors.textPrimary)
      .width('100%')
      .margin({ top: 16, bottom: 6 })
  }

  @Builder
  deleteSheet() {
    Column() {
      Text('删除此人物资料？')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
        .width('100%')
      Text('除非在下方选择，否则会保留关联数据。')
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
        .width('100%')
        .margin({ top: 4, bottom: 12 })

      Row() {
        Text($r('app.string.character_delete_relations'))
          .fontSize(HosType.body2)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.deleteRelations })
          .onChange((isOn: boolean) => {
            this.deleteRelations = isOn;
          })
      }
      .width('100%')
      .padding({ top: 6, bottom: 6 })

      Row() {
        Text($r('app.string.character_delete_events'))
          .fontSize(HosType.body2)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.deleteEvents })
          .onChange((isOn: boolean) => {
            this.deleteEvents = isOn;
          })
      }
      .width('100%')
      .padding({ top: 6, bottom: 6 })

      Row({ space: HosSpacing.md }) {
        Button($r('app.string.cancel'))
          .layoutWeight(1)
          .height(44)
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .onClick(() => {
            this.deleteOptionsVisible = false;
          })
        Button($r('app.string.delete'))
          .layoutWeight(1)
          .height(44)
          .backgroundColor(HosColors.warning)
          .onClick(() => {
            this.doDelete();
          })
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
  }

  build() {
    Stack() {
      Column() {
        KnowledgeHeader({
          title: this.uiState.characterId.length > 0 ? '人物详情' : '新增人物',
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
              label: $r('app.string.character_name'),
              value: this.uiState.name,
              placeholder: '必填',
              onChange: (value: string) => {
                this.uiState.name = value;
              }
            })
            KnowledgeEditField({
              label: '别名（逗号 / 换行分隔）',
              value: this.uiState.aliasesText,
              placeholder: '例如：小凡, 鬼厉',
              onChange: (value: string) => {
                this.uiState.aliasesText = value;
              }
            })

            this.sectionTitle('头像')
            KnowledgeEditField({
              label: '图片链接 / 本地路径',
              value: this.uiState.avatarUri,
              placeholder: '可留空',
              onChange: (value: string) => {
                this.uiState.avatarUri = value;
              }
            })

            KnowledgeTagEditor({
              title: '标签',
              tags: this.uiState.tags,
              onAddTag: (tag: string) => {
                if (this.uiState.tags.indexOf(tag) < 0) {
                  this.uiState.tags = this.uiState.tags.concat([tag]);
                }
              },
              onRemoveTag: (index: number) => {
                const next: string[] = this.uiState.tags.slice();
                next.splice(index, 1);
                this.uiState.tags = next;
              }
            })

            this.sectionTitle('角色')
            Flex({ wrap: FlexWrap.Wrap }) {
              this.roleChip('男主', CharacterRole.MALE_LEAD)
              this.roleChip('女主', CharacterRole.FEMALE_LEAD)
              this.roleChip('男配', CharacterRole.MALE_SUPPORTING)
              this.roleChip('女配', CharacterRole.FEMALE_SUPPORTING)
              this.roleChip('未分类', '')
            }
            .width('100%')

            this.sectionTitle('声音性别')
            Flex({ wrap: FlexWrap.Wrap }) {
              this.voiceGenderChip('未指定', VoiceGender.UNKNOWN)
              this.voiceGenderChip('男声', VoiceGender.MALE)
              this.voiceGenderChip('女声', VoiceGender.FEMALE)
            }
            .width('100%')

            this.sectionTitle('声音池')
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(VoiceAgeBand.options(), (value: string) => {
                this.voicePoolChip(VoiceAgeBand.label(value), value)
              }, (value: string) => value)
            }
            .width('100%')

            this.sectionTitle($r('app.string.character_personality'))
            KnowledgeEditField({
              label: $r('app.string.character_personality'),
              value: this.uiState.personality,
              placeholder: '可留空',
              multiline: true,
              onChange: (value: string) => {
                this.uiState.personality = value;
              }
            })
            KnowledgeEditField({
              label: $r('app.string.character_summary'),
              value: this.uiState.summary,
              placeholder: '可留空',
              multiline: true,
              onChange: (value: string) => {
                this.uiState.summary = value;
              }
            })

            this.sectionTitle('事记')
            if (this.uiState.events.length === 0) {
              Text($r('app.string.character_events_empty'))
                .fontSize(HosType.caption)
                .fontColor(HosColors.textTertiary)
                .width('100%')
            } else {
              ForEach(this.uiState.events, (event: CharacterEventUi) => {
                Column() {
                  Text(event.title)
                    .fontSize(HosType.caption)
                    .fontColor(HosColors.emphasize)
                    .width('100%')
                  Text(event.content)
                    .fontSize(HosType.body2)
                    .fontColor(HosColors.textPrimary)
                    .margin({ top: 2 })
                    .maxLines(3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }
                .width('100%')
                .padding(12)
                .backgroundColor(HosColors.surface)
                .borderRadius(HosRadius.grid)
                .margin({ bottom: 6 })
                .alignItems(HorizontalAlign.Start)
              }, (event: CharacterEventUi) => event.id)
            }

            this.sectionTitle('人物关系')
            if (this.uiState.relations.length === 0) {
              Text($r('app.string.character_relations_empty'))
                .fontSize(HosType.caption)
                .fontColor(HosColors.textTertiary)
                .width('100%')
            } else {
              ForEach(this.uiState.relations, (relation: CharacterRelationUi) => {
                Row() {
                  Text(relation.fromName + ' → ' + relation.toName)
                    .fontSize(HosType.body2)
                    .fontColor(HosColors.textPrimary)
                    .layoutWeight(1)
                  Text(relation.relationType)
                    .fontSize(HosType.caption)
                    .fontColor(HosColors.emphasize)
                }
                .width('100%')
                .padding(12)
                .backgroundColor(HosColors.surface)
                .borderRadius(HosRadius.grid)
                .margin({ bottom: 6 })
              }, (relation: CharacterRelationUi) => relation.id)
            }

            Row({ space: HosSpacing.md }) {
              Button($r('app.string.character_network'))
                .layoutWeight(1)
                .constraintSize({ minHeight: 40 })
                .fontSize(HosType.body2)
                .backgroundColor(HosColors.componentNormal)
                .fontColor(HosColors.textPrimary)
                .onClick(() => {
                  this.onOpenNetwork();
                })
              Button('删除人物')
                .layoutWeight(1)
                .constraintSize({ minHeight: 40 })
                .fontSize(HosType.body2)
                .backgroundColor(HosColors.dangerContainer)
                .fontColor(HosColors.warning)
                .enabled(this.uiState.characterId.length > 0)
                .onClick(() => {
                  this.deleteOptionsVisible = true;
                })
            }
            .width('100%')
            .margin({ top: 16, bottom: 24 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 24 })
        }
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(HosColors.background)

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
        .backgroundColor(HosColors.maskLight)
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.deleteOptionsVisible, this.deleteSheet(), {
      height: 300,
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.deleteOptionsVisible = false;
      }
    })
  }
}

@Component
export struct BookCharacterNetworkScreen {
  @State edges: NetworkEdgeUi[] = [];
  @State busy: boolean = false;

  bookUrl: string = '';
  onBack: () => void = () => {};

  private source: KnowledgeDaoSource = new KnowledgeDaoSource();

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.busy = true;
    try {
      const relations: BookCharacterRelation[] =
        await this.source.getBookCharacterRelations(this.bookUrl, 200);
      const profiles: BookCharacterProfile[] =
        await this.source.getCharacterProfiles(this.bookUrl, 500);
      const nameMap: Map<string, string> = new Map<string, string>();
      for (const profile of profiles) {
        nameMap.set(profile.id, profile.name);
      }
      const items: NetworkEdgeUi[] = [];
      for (const relation of relations) {
        const item: NetworkEdgeUi = new NetworkEdgeUi();
        item.id = relation.id;
        item.fromName = nameMap.get(relation.fromCharacterId) ?? '未知';
        item.toName = nameMap.get(relation.toCharacterId) ?? '未知';
        item.relationType = relation.relationType;
        item.summary = relation.summary;
        items.push(item);
      }
      this.edges = items;
    } catch (err) {
      Logger.error('BookCharacterNetworkScreen.load failed: ' + (err as Error).message);
      this.getUIContext().getPromptAction().showToast({
        message: '加载关系网失败', duration: 2000
      });
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column() {
      KnowledgeHeader({
        title: $r('app.string.character_network'),
        actionLabel: '',
        onBack: () => {
          this.onBack();
        },
        onAction: () => {
        }
      })

      Text('上游是力导向关系图（Canvas 拖拽）；本端先给关系列表，图布局随渲染波次再补。')
        .fontSize(HosType.caption)
        .fontColor(HosColors.textTertiary)
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 8 })

      if (this.edges.length === 0 && !this.busy) {
        KnowledgeEmpty({ text: $r('app.string.character_relations_empty') })
      } else {
        List() {
          ForEach(this.edges, (edge: NetworkEdgeUi) => {
            ListItem() {
              Column() {
                Row() {
                  Text(edge.fromName)
                    .fontSize(HosType.body2)
                    .fontColor(HosColors.textPrimary)
                  Text(' — ')
                    .fontSize(HosType.body3)
                    .fontColor(HosColors.textTertiary)
                  Text(edge.relationType.length > 0 ? edge.relationType : '关系')
                    .fontSize(HosType.body3)
                    .fontColor(HosColors.emphasize)
                  Text(' → ')
                    .fontSize(HosType.body3)
                    .fontColor(HosColors.textTertiary)
                  Text(edge.toName)
                    .fontSize(HosType.body2)
                    .fontColor(HosColors.textPrimary)
                }
                .width('100%')

                if (edge.summary.length > 0) {
                  Text(edge.summary)
                    .fontSize(HosType.caption)
                    .fontColor(HosColors.textSecondary)
                    .margin({ top: 4 })
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor(HosColors.surface)
              .borderRadius(HosRadius.card)
              .margin({ left: 12, right: 12, top: 6 })
              .alignItems(HorizontalAlign.Start)
            }
          }, (edge: NetworkEdgeUi) => edge.id)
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
