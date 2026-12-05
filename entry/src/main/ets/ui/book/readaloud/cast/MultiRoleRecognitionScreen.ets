/**
 * 多角色识别（朗读角色标记符号）。上游：ui/book/readaloud/cast/MultiRoleRecognitionScreen.kt（157 行，pin 2e2c63c）。
 *
 * 校验与存储全在 feature/reader/core/cast/CastSyntaxStore.ets（4 键 cast_prefs + validate/save/reset/preview），
 * 本屏只做「取当前值 → 编辑 → 调 save/reset/preview → 渲染结果」，不含状态机与校验逻辑。
 *
 * 上游提示语义（供本屏对齐）：
 *   - MultiRoleRecognitionViewModel.kt:64-75：save 返回 NONE 时把 config 写入 UiState 并把 errorRes 清 0；
 *     非 NONE 时只写 errorRes。**没有常驻状态标签**——成功靠一次性提示，失败靠 errorRes。
 *   - MultiRoleRecognitionScreen.kt:73 的 SymbolHint 是功能说明（静态），不是操作结果。
 *   本端因此：hint 只用于「校验失败」文案，任何输入变化即清空；成功只弹一次 toast，并回读 Store 校验确实落盘。
 *
 * 组件映射：AppScaffold+顶栏 → 页内顶栏；SymbolTextField×4 → TextInput×4（带 .id 便于 uitest 定位）；
 *   restore_default 按钮 → 底部固定操作条（在 Scroll 之外，避免被滚动内容挡住点击）；预览 → Text（纯文本）。
 *
 * 功能点：
 *   [x] 1. 四位符号编辑（开始/结束/池开始/池结束）
 *   [x] 2. 保存：save() → ValidationError；成功后再回读 Store 比对，只有「盘上值 == 输入值」才提示已保存
 *   [x] 3. 校验提示：EMPTY / TOO_LONG（>4 字符）/ DUPLICATED，失败时盘上不变
 *   [x] 4. 恢复默认：reset()（回到 << >> （ ））
 *   [x] 5. 预览：preview(config)，纯文本标记样例
 *   [x] 6. 生效时机提示：保存后下一章生效
 */
import { CastSyntaxStore, Config, ValidationError } from '../../../../feature/reader/core/cast/CastSyntaxStore';
import { HosColors, HosRadius, HosSizes, HosType } from '../../../theme/HosTokens';
import { Logger } from '../../../../utils/AppLog';
import { AppToast } from '../../../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct MultiRoleRecognitionScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  onBack: () => void = () => {};

  @State private markStart: string = '';
  @State private markEnd: string = '';
  @State private poolStart: string = '';
  @State private poolEnd: string = '';
  @State private previewText: string = '';
  @State private hint: string = '';
  @State private saving: boolean = false;

  aboutToAppear(): void {
    this.reloadFromStore();
  }

  private reloadFromStore(): void {
    const config: Config = CastSyntaxStore.config();
    this.markStart = config.markStart;
    this.markEnd = config.markEnd;
    this.poolStart = config.poolStart;
    this.poolEnd = config.poolEnd;
    this.refreshPreview();
  }

  private currentConfig(): Config {
    return new Config(this.markStart, this.markEnd, this.poolStart, this.poolEnd);
  }

  private refreshPreview(): void {
    this.previewText = CastSyntaxStore.preview(this.currentConfig());
  }

  /** 输入变化统一走这里：清掉上一次的失败提示（上游 errorRes 在下次动作时被覆盖，无常驻标签） */
  private onSymbolChanged(field: number, next: string): void {
    if (field === 0) {
      this.markStart = next;
    } else if (field === 1) {
      this.markEnd = next;
    } else if (field === 2) {
      this.poolStart = next;
    } else {
      this.poolEnd = next;
    }
    this.hint = '';
    this.refreshPreview();
  }


  /** 上游 ValidationError → 文案（顺序与 Store.validate 一致：空 → 超长 → 重复） */
  private messageOf(error: ValidationError): string {
    if (error === ValidationError.EMPTY) {
      return '符号不能为空';
    }
    if (error === ValidationError.TOO_LONG) {
      return '单个符号最多 ' + CastSyntaxStore.MAX_SYMBOL_CHARS.toString() + ' 个字符';
    }
    if (error === ValidationError.DUPLICATED) {
      return '四个符号不能重复，且池开始/结束不能与包裹符号相同';
    }
    return '';
  }

  /** 回读 Store：成功提示只能建立在「盘上值 == 本次输入」之上 */
  private persistedEquals(config: Config): boolean {
    const now: Config = CastSyntaxStore.config();
    return now.markStart === config.markStart && now.markEnd === config.markEnd
      && now.poolStart === config.poolStart && now.poolEnd === config.poolEnd;
  }

  private async save(): Promise<void> {
    if (this.saving) {
      return;
    }
    this.saving = true;
    const config: Config = this.currentConfig();
    try {
      const error: ValidationError = await CastSyntaxStore.save(config);
      if (error !== ValidationError.NONE) {
        this.hint = this.messageOf(error);
        AppToast.show(this.hint);
        this.reloadFromStore();
        return;
      }
      if (!this.persistedEquals(config)) {
        // 校验通过但盘上不是本次输入：不报成功，直接暴露真实差异
        this.hint = '保存未生效：盘上仍是 ' + CastSyntaxStore.config().markStart;
        AppToast.show(this.hint);
        this.reloadFromStore();
        return;
      }
      this.hint = '';
      AppToast.show('已保存，下一章生效');
      this.reloadFromStore();
    } catch (err) {
      Logger.error('MultiRoleRecognitionScreen.save failed: ' + (err as Error).message);
      AppToast.show('保存失败：' + (err as Error).message);
    } finally {
      this.saving = false;
    }
  }

  private async restoreDefault(): Promise<void> {
    const defaults: Config = new Config();
    try {
      const error: ValidationError = await CastSyntaxStore.reset();
      if (error !== ValidationError.NONE) {
        this.hint = this.messageOf(error);
        AppToast.show(this.hint);
        return;
      }
      if (!this.persistedEquals(defaults)) {
        this.hint = '恢复默认未生效，盘上仍是 ' + CastSyntaxStore.config().markStart;
        AppToast.show(this.hint);
        this.reloadFromStore();
        return;
      }
      this.hint = '';
      AppToast.show('已恢复默认符号');
      this.reloadFromStore();
    } catch (err) {
      Logger.error('MultiRoleRecognitionScreen.reset failed: ' + (err as Error).message);
      AppToast.show('恢复默认失败：' + (err as Error).message);
    }
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.sm })
          .onClick(() => {
            this.onBack();
          })
        Text('多角色识别')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
        Blank().width(HosSizes.touchTarget)
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      Scroll() {
        Column() {
          Text('朗读时用下面四个符号标记「谁在说话」与「音色池」，例如 <<张三>>（男青年）。')
            .fontSize(HosType.caption)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .width('100%')
            .margin({ bottom: KitTheme.spacing.lg })

          // 四个输入一律用 $$ 双向绑定：程序改写 @State（如恢复默认）时输入框显示会跟着变。
          // 早先用 @Builder(value: string) 传快照，恢复默认只改了状态、输入框仍显示旧值。
          Column() {
            Text('开始标记').fontSize(HosType.caption).fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant).width('100%')
            TextInput({ text: $$this.markStart })
              .id('castMarkStart')
              .fontSize(HosType.body2)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
              .backgroundColor(HosColors.textFieldBackground)
              .borderRadius(HosRadius.textField)
              .maxLength(CastSyntaxStore.MAX_SYMBOL_CHARS)
              .width('100%')
              .height(HosSizes.mediumButton)
              .margin({ top: KitTheme.spacing.xs })
              .onChange((next: string) => {
                this.onSymbolChanged(0, next);
              })
          }
          .width('100%')
          .margin({ bottom: KitTheme.spacing.md })

          Column() {
            Text('结束标记').fontSize(HosType.caption).fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant).width('100%')
            TextInput({ text: $$this.markEnd })
              .id('castMarkEnd')
              .fontSize(HosType.body2)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
              .backgroundColor(HosColors.textFieldBackground)
              .borderRadius(HosRadius.textField)
              .maxLength(CastSyntaxStore.MAX_SYMBOL_CHARS)
              .width('100%')
              .height(HosSizes.mediumButton)
              .margin({ top: KitTheme.spacing.xs })
              .onChange((next: string) => {
                this.onSymbolChanged(1, next);
              })
          }
          .width('100%')
          .margin({ bottom: KitTheme.spacing.md })

          Column() {
            Text('池开始').fontSize(HosType.caption).fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant).width('100%')
            TextInput({ text: $$this.poolStart })
              .id('castPoolStart')
              .fontSize(HosType.body2)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
              .backgroundColor(HosColors.textFieldBackground)
              .borderRadius(HosRadius.textField)
              .maxLength(CastSyntaxStore.MAX_SYMBOL_CHARS)
              .width('100%')
              .height(HosSizes.mediumButton)
              .margin({ top: KitTheme.spacing.xs })
              .onChange((next: string) => {
                this.onSymbolChanged(2, next);
              })
          }
          .width('100%')
          .margin({ bottom: KitTheme.spacing.md })

          Column() {
            Text('池结束').fontSize(HosType.caption).fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant).width('100%')
            TextInput({ text: $$this.poolEnd })
              .id('castPoolEnd')
              .fontSize(HosType.body2)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
              .backgroundColor(HosColors.textFieldBackground)
              .borderRadius(HosRadius.textField)
              .maxLength(CastSyntaxStore.MAX_SYMBOL_CHARS)
              .width('100%')
              .height(HosSizes.mediumButton)
              .margin({ top: KitTheme.spacing.xs })
              .onChange((next: string) => {
                this.onSymbolChanged(3, next);
              })
          }
          .width('100%')
          .margin({ bottom: KitTheme.spacing.md })

          Column() {
            Text('预览')
              .fontSize(HosType.caption)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
              .width('100%')
            Text(this.previewText.length > 0 ? this.previewText : '（当前符号无法组成样例）')
              .fontSize(HosType.body2)
              .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
              .width('100%')
              .padding(KitTheme.spacing.md)
              .backgroundColor(HosColors.componentNormal)
              .borderRadius(HosRadius.card)
              .margin({ top: KitTheme.spacing.xs })
          }
          .width('100%')
          .margin({ bottom: KitTheme.spacing.lg })

          Text('保存后下一章生效（当前章已切好的分段不变）。')
            .fontSize(HosType.caption)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .width('100%')
        }
        .width('100%')
        .padding(KitTheme.spacing.lg)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)

      if (this.hint.length > 0) {
        Text(this.hint)
          .fontSize(HosType.caption)
          .fontColor(HosColors.warning)
          .width('100%')
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
      }

      Row({ space: KitTheme.spacing.md }) {
        Text('保存')
          .id('castSave')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
          .height(HosSizes.mediumButton)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .backgroundColor(KitTheme.scheme(this.kitRevision).primary)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.save();
          })
        Text('恢复默认')
          .id('castReset')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .height(HosSizes.mediumButton)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .backgroundColor(HosColors.componentNormal)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.restoreDefault();
          })
      }
      .width('100%')
      .padding(KitTheme.spacing.lg)
      .border({ width: { top: 1 }, color: KitTheme.scheme(this.kitRevision).outlineVariant })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
  }
}