/**
 * 角色列表（多角色朗读的「谁用什么音色」）。
 *
 * 上游对照：
 *   cast/VoicePoolScreen.kt 460 · cast/CastPoolTree.kt 177 · cast/CastPoolWidgets.kt 1,034 的角色行部分
 *   casting/BookVoiceCastingScreen.kt 635 的「角色 -> 音色」手动绑定部分
 *   数据：CastCharacterDao（表 cast_characters）+ ReadAloudVoiceDao（音色与绑定）
 *
 * 本页只做「有后端支撑」的动作：新建角色、绑定/解绑音色、改名、删除、调整顺序。
 * 不做的：多角色识别（AI/规则自动分配，上游 MultiRoleRule/MultiRoleRecognition 共 1,256 行，
 * 依赖未移植的 help/readaloud/cast 与 AI 能力）——页面顶部明确写出这个边界。
 *
 * 绑定语义（与上游一致）：角色行上的 voiceId 是「这个角色用哪个音色」。
 * 朗读侧的多角色音色路由（ReadAloud 的 systemVoiceForCue / 角色音）尚未移植，
 * 所以绑定结果**当前不改变朗读音色**，只落库；页面上必须写清楚，避免用户以为已生效。
 */
import { ReadTheme } from '../../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../../view/Theme';
import { AppModule } from '../../../../di/AppModule';
import { CastCharacterDao } from '../../../../data/dao/CastCharacterDao';
import { ReadAloudVoiceDao } from '../../../../data/dao/ReadAloudVoiceDao';
import { CastCharacter } from '../../../../data/entities/CastCharacter';
import { ReadAloudVoiceEntity } from '../../../../data/entities/ReadAloudVoiceEntity';
import { Logger } from '../../../../utils/AppLog';
import { HosColors, HosType, HosRadius } from '../../../theme/HosTokens';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/** 音色选择面板的可见行。 */
class VoiceChoice {
  id: string = '';
  name: string = '';
  subtitle: string = '';
  selectable: boolean = true;
}

@Component
export struct CastRoleListScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop bookUrl: string = '';
  @State casts: CastCharacter[] = [];
  @State voices: ReadAloudVoiceEntity[] = [];
  @State ready: boolean = false;
  @State loading: boolean = false;
  @State sheetVisible: boolean = false;
  @State bindingCastId: string = '';
  @State newName: string = '';
  @State newPool: string = '';
  onBack: () => void = () => {};

  aboutToAppear(): void {
    this.reload();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }


  private async reload(): Promise<void> {
    const castDao: CastCharacterDao | null = this.castDao();
    const voiceDao: ReadAloudVoiceDao | null = this.voiceDao();
    this.ready = castDao !== null && voiceDao !== null;
    if (!this.ready || this.bookUrl.length === 0) {
      this.casts = [];
      return;
    }
    this.loading = true;
    try {
      if (castDao !== null) {
        this.casts = await castDao.getByBook(this.bookUrl);
      }
      if (voiceDao !== null) {
        this.voices = await voiceDao.getVoices();
      }
    } catch (e) {
      Logger.error('CastRoleList reload: ' + (e as Error).message);
      AppToast.show('角色加载失败');
    }
    this.loading = false;
  }

  private voiceNameOf(voiceId: string): string {
    if (voiceId.length === 0) {
      return '未绑定';
    }
    for (const voice of this.voices) {
      if (voice.id === voiceId) {
        return voice.displayName.length > 0 ? voice.displayName : voice.id;
      }
    }
    return voiceId;
  }

  /** DAO 一律走 AppModule（UI 不 new 实现；未初始化时返回 null，页面显示未接线）。 */
  private castDao(): CastCharacterDao | null {
    try {
      return AppModule.castCharacters;
    } catch (e) {
      return null;
    }
  }

  private voiceDao(): ReadAloudVoiceDao | null {
    try {
      return AppModule.readAloudVoices;
    } catch (e) {
      return null;
    }
  }

  private async createCast(): Promise<void> {
    const dao: CastCharacterDao | null = this.castDao();
    if (dao === null) {
      AppToast.show('数据层未接线（AppModule 未初始化）');
      return;
    }
    const name: string = this.newName.trim();
    if (name.length === 0) {
      AppToast.show('请填写角色名');
      return;
    }
    try {
      const row = new CastCharacter();
      row.id = this.bookUrl + ':' + name + ':' + Date.now().toString();
      row.bookUrl = this.bookUrl;
      row.name = name;
      row.poolLabel = this.newPool.trim();
      row.sortOrder = this.casts.length;
      row.createdAt = Date.now();
      row.updatedAt = Date.now();
      await dao.insertIgnore(row);
      this.newName = '';
      this.newPool = '';
      await this.reload();
      AppToast.show('已创建角色');
    } catch (e) {
      Logger.error('CastRoleList create: ' + (e as Error).message);
      AppToast.show('创建失败');
    }
  }

  private async bindVoice(castId: string, voiceId: string): Promise<void> {
    const dao: CastCharacterDao | null = this.castDao();
    if (dao === null) {
      return;
    }
    try {
      const row: CastCharacter | null = await dao.getById(castId);
      if (row === null) {
        AppToast.show('角色不存在');
        return;
      }
      row.voiceId = voiceId;
      row.updatedAt = Date.now();
      await dao.update(row);
      await this.reload();
      AppToast.show(voiceId.length === 0 ? '已解绑' : '已绑定');
    } catch (e) {
      Logger.error('CastRoleList bind: ' + (e as Error).message);
      AppToast.show('绑定失败');
    }
  }

  private async deleteCast(castId: string): Promise<void> {
    const dao: CastCharacterDao | null = this.castDao();
    if (dao === null) {
      return;
    }
    try {
      await dao.delete(castId);
      await this.reload();
      AppToast.show('已删除');
    } catch (e) {
      Logger.error('CastRoleList delete: ' + (e as Error).message);
      AppToast.show('删除失败');
    }
  }

  private async move(castId: string, delta: number): Promise<void> {
    const dao: CastCharacterDao | null = this.castDao();
    if (dao === null) {
      return;
    }
    try {
      const row: CastCharacter | null = await dao.getById(castId);
      if (row === null) {
        return;
      }
      const next: number = row.sortOrder + delta;
      if (next < 0) {
        return;
      }
      await dao.setSortOrder(castId, next);
      await this.reload();
    } catch (e) {
      Logger.error('CastRoleList move: ' + (e as Error).message);
    }
  }

  private voiceChoices(): VoiceChoice[] {
    const list: VoiceChoice[] = [];
    for (const voice of this.voices) {
      const choice = new VoiceChoice();
      choice.id = voice.id;
      choice.name = voice.displayName.length > 0 ? voice.displayName : voice.id;
      let subtitle: string = voice.engineType;
      if (voice.engineType === 'http') {
        subtitle = 'HTTP 源 ' + voice.engineId;
      } else if (voice.engineType === 'system') {
        subtitle = '系统音色（本 SDK 不可用）';
      }
      if (voice.excluded || !voice.available) {
        subtitle = subtitle + ' · 不可用';
        choice.selectable = false;
      }
      choice.subtitle = subtitle;
      list.push(choice);
    }
    return list;
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 36 })
          .backgroundColor(this.colors().surface)
          .fontColor(this.colors().text)
          .onClick(() => {
            this.onBack();
          })
        Text('角色与音色')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Blank().width(56)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Scroll() {
        Column({ space: KitTheme.spacing.md }) {
          this.boundaryBanner()
          this.createCard()
          this.listCard()
          Blank().height(24)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
    .bindSheet(this.sheetVisible, this.voiceSheet(), {
      height: 480,
      dragBar: true,
      showClose: false,
      onDisappear: () => {
        this.sheetVisible = false;
      }
    })
  }

  @Builder
  boundaryBanner() {
    Column({ space: KitTheme.spacing.xs }) {
      Text('多角色朗读：数据可编辑，朗读侧路由未移植')
        .fontSize(HosType.body3)
        .fontWeight(FontWeight.Medium)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
      Text('角色的音色绑定会写入数据库；当前朗读服务还没有多角色音色路由（上游 help/readaloud/cast 未移植），绑定暂不改变实际发音。')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
      Text('多角色自动识别（规则/AI 分配）也未移植；本页支持手动创建与绑定。')
        .fontSize(HosType.caption)
        .fontColor(KitTheme.scheme(this.kitRevision).error)
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(KitTheme.scheme(this.kitRevision).surfaceContainerLow)
    .borderRadius(KitTheme.radius.md)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  createCard() {
    Column({ space: KitTheme.spacing.sm }) {
      Row() {
        Text('新建角色')
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        if (!this.ready) {
          Text('数据层未接线')
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
        }
      }
      .width('100%')
      TextInput({ placeholder: '角色名（必填）', text: this.newName })
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 36 })
        .enabled(this.ready)
        .onChange((value: string) => {
          this.newName = value;
        })
      TextInput({ placeholder: '声音池标签（可空）', text: this.newPool })
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 36 })
        .enabled(this.ready)
        .onChange((value: string) => {
          this.newPool = value;
        })
      Button('创建')
        .fontSize(HosType.body3)
        .constraintSize({ minHeight: 34 })
        .backgroundColor(this.colors().accent)
        .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
        .enabled(this.ready && this.bookUrl.length > 0)
        .onClick(() => {
          this.createCast();
        })
      if (this.bookUrl.length === 0) {
        Text('未指定书籍：从阅读页进入本页才能编辑角色。')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  listCard() {
    Column({ space: KitTheme.spacing.sm }) {
      Row() {
        Text('角色（' + this.casts.length.toString() + '）')
          .fontSize(HosType.body2)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
        if (this.loading) {
          Text('加载中…')
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
        }
      }
      .width('100%')
      if (this.casts.length === 0) {
        Text(this.ready ? '这本书还没有角色。' : '数据层未接线：AppModule 未初始化')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .width('100%')
      } else {
        ForEach(this.casts, (item: CastCharacter) => {
          Column({ space: KitTheme.spacing.sm }) {
            Row() {
              Column({ space: KitTheme.spacing.xs }) {
                Text(item.name.length > 0 ? item.name : item.id)
                  .fontSize(HosType.body2)
                  .fontColor(this.colors().text)
                Text('音色：' + this.voiceNameOf(item.voiceId)
                  + (item.poolLabel.length > 0 ? ('   池：' + item.poolLabel) : ''))
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text('↑')
                .fontSize(HosType.body2)
                .fontColor(this.colors().subText)
                .padding({ left: 8, right: 8 })
                .onClick(() => {
                  this.move(item.id, -1);
                })
              Text('↓')
                .fontSize(HosType.body2)
                .fontColor(this.colors().subText)
                .padding({ left: 8, right: 8 })
                .onClick(() => {
                  this.move(item.id, 1);
                })
            }
            .width('100%')
            Row({ space: KitTheme.spacing.sm }) {
              Text('绑定音色')
                .fontSize(HosType.caption)
                .fontColor(this.colors().accent)
                .onClick(() => {
                  this.bindingCastId = item.id;
                  this.sheetVisible = true;
                })
              if (item.voiceId.length > 0) {
                Text('解绑')
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
                  .onClick(() => {
                    this.bindVoice(item.id, '');
                  })
              }
              Blank()
              Text('删除')
                .fontSize(HosType.caption)
                .fontColor(HosColors.warning)
                .onClick(() => {
                  this.deleteCast(item.id);
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
          .border({ width: { bottom: 0.5 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
          .alignItems(HorizontalAlign.Start)
        }, (item: CastCharacter) => item.id)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.colors().surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  voiceSheet() {
    Column({ space: KitTheme.spacing.sm }) {
      Text('为角色选择音色')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.colors().text)
        .width('100%')
        .padding({ left: 16, right: 16 })
      Text('系统音色在本 SDK 不可用（没有系统语音合成 API），只能选 HTTP TTS 音色。')
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .width('100%')
        .padding({ left: 16, right: 16 })
      List({ space: KitTheme.spacing.xs }) {
        ForEach(this.voiceChoices(), (item: VoiceChoice) => {
          ListItem() {
            Row() {
              Column({ space: KitTheme.spacing.xs }) {
                Text(item.name)
                  .fontSize(HosType.body2)
                  .fontColor(item.selectable ? this.colors().text : this.colors().subText)
                Text(item.subtitle)
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              if (!item.selectable) {
                Text('不可选')
                  .fontSize(HosType.caption)
                  .fontColor(this.colors().subText)
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .onClick(() => {
              if (!item.selectable) {
                AppToast.show('该音色不可用');
                return;
              }
              this.bindVoice(this.bindingCastId, item.id);
              this.sheetVisible = false;
            })
          }
        }, (item: VoiceChoice) => item.id)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ top: 8 })
    .backgroundColor(this.colors().background)
  }
}