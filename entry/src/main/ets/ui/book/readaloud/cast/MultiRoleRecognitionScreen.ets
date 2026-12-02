/**
 * 多角色识别（朗读角色标记符号）。上游：ui/book/readaloud/cast/MultiRoleRecognitionScreen.kt（157 行，pin 2e2c63c）。
 *
 * 校验与存储全在 feature/reader/core/cast/CastSyntaxStore.ets（4 键 cast_prefs + validate/save/reset/preview），
 * 本屏只做「取当前值 → 编辑 → 调 save/reset/preview → 渲染结果与提示」，不含状态机与校验逻辑。
 *
 * 组件映射：
 *   AppScaffold + 顶栏（返回 / 标题）        → 页内顶栏 Row
 *   SymbolTextField × 4（OutlinedTextField） → TextInput × 4
 *   SymbolHint（提示条）                     → 说明文字块
 *   TextButton(restore_default)              → 「恢复默认」按钮
 *   预览文本（R.string.cast_syntax_preview）  → Text（CastSyntaxStore.preview 返回纯文本）
 *
 * 功能点：
 *   [x] 1. 四位符号编辑（开始标记 / 结束标记 / 池开始 / 池结束）
 *   [x] 2. 保存：CastSyntaxStore.save(config) → ValidationError；失败时盘上不变（Store 内先校验后写）
 *   [x] 3. 校验提示按上游顺序：EMPTY / TOO_LONG（>4 字符）/ DUPLICATED
 *   [x] 4. 恢复默认：CastSyntaxStore.reset()（回到 << >> （ ））
 *   [x] 5. 预览：CastSyntaxStore.preview(config)，纯文本标记样例（如「<<张三>>（男青年）」）
 *   [x] 6. 生效时机提示：保存后下一章生效（上游 cast_syntax_applies_next_chapter）
 */
import { CastSyntaxStore, Config, ValidationError } from '../../../../feature/reader/core/cast/CastSyntaxStore';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../../theme/HosTokens';
import { Logger } from '../../../../utils/AppLog';

@Component
export struct MultiRoleRecognitionScreen {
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

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  /** 上游 ValidationError → 提示文案（顺序与 Store.validate 一致：空 → 超长 → 重复） */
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

  private async save(): Promise<void> {
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      const error: ValidationError = await CastSyntaxStore.save(this.currentConfig());
      if (error !== ValidationError.NONE) {
        this.hint = this.messageOf(error);
        this.toast(this.hint);
        // 失败时盘上不变：重新读回 Store 里的现值，避免面板停留在非法值上
        this.reloadFromStore();
        return;
      }
      this.hint = '已保存，下一章生效';
      this.toast(this.hint);
      this.reloadFromStore();
    } catch (err) {
      Logger.error('MultiRoleRecognitionScreen.save failed: ' + (err as Error).message);
      this.toast('保存失败：' + (err as Error).message);
    } finally {
      this.saving = false;
    }
  }

  private async restoreDefault(): Promise<void> {
    try {
      const error: ValidationError = await CastSyntaxStore.reset();
      if (error !== ValidationError.NONE) {
        this.hint = this.messageOf(error);
        this.toast(this.hint);
        return;
      }
      this.hint = '已恢复默认符号';
      this.reloadFromStore();
    } catch (err) {
      Logger.error('MultiRoleRecognitionScreen.reset failed: ' + (err as Error).message);
      this.toast('恢复默认失败：' + (err as Error).message);
    }
  }

  @Builder
  symbolField(title: string, value: string, onChangeAction: (next: string) => void) {
    Column() {
      Text(title)
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
        .width('100%')
      TextInput({ text: value })
        .fontSize(HosType.body2)
        .fontColor(HosColors.textPrimary)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .maxLength(CastSyntaxStore.MAX_SYMBOL_CHARS)
        .width('100%')
        .height(HosSizes.mediumButton)
        .margin({ top: HosSpacing.xs })
        .onChange((next: string) => {
          onChangeAction(next);
          this.refreshPreview();
        })
    }
    .width('100%')
    .margin({ bottom: HosSpacing.md })
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .height(HosSizes.topBarHeight)
          .padding({ left: HosSpacing.lg, right: HosSpacing.sm })
          .onClick(() => {
            this.onBack();
          })
        Text('多角色识别')
          .fontSize(HosType.subtitle1)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
        Blank().width(HosSizes.touchTarget)
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(HosColors.background)

      Scroll() {
        Column() {
          Text('朗读时用下面四个符号标记「谁在说话」与「音色池」，例如 <<张三>>（男青年）。')
            .fontSize(HosType.caption)
            .fontColor(HosColors.textSecondary)
            .width('100%')
            .margin({ bottom: HosSpacing.lg })

          this.symbolField('开始标记', this.markStart, (next: string): void => {
            this.markStart = next;
          })
          this.symbolField('结束标记', this.markEnd, (next: string): void => {
            this.markEnd = next;
          })
          this.symbolField('池开始', this.poolStart, (next: string): void => {
            this.poolStart = next;
          })
          this.symbolField('池结束', this.poolEnd, (next: string): void => {
            this.poolEnd = next;
          })

          Column() {
            Text('预览')
              .fontSize(HosType.caption)
              .fontColor(HosColors.textSecondary)
              .width('100%')
            Text(this.previewText.length > 0 ? this.previewText : '（当前符号无法组成样例）')
              .fontSize(HosType.body2)
              .fontColor(HosColors.textPrimary)
              .width('100%')
              .padding(HosSpacing.md)
              .backgroundColor(HosColors.componentNormal)
              .borderRadius(HosRadius.card)
              .margin({ top: HosSpacing.xs })
          }
          .width('100%')
          .margin({ bottom: HosSpacing.lg })

          if (this.hint.length > 0) {
            Text(this.hint)
              .fontSize(HosType.caption)
              .fontColor(HosColors.textSecondary)
              .width('100%')
              .margin({ bottom: HosSpacing.md })
          }

          Row({ space: HosSpacing.md }) {
            Text('保存')
              .fontSize(HosType.body2)
              .fontColor(HosColors.onEmphasize)
              .height(HosSizes.mediumButton)
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
              .backgroundColor(HosColors.emphasize)
              .borderRadius(HosRadius.button)
              .onClick(() => {
                this.save();
              })
            Text('恢复默认')
              .fontSize(HosType.body2)
              .fontColor(HosColors.textPrimary)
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

          Text('保存后下一章生效（当前章已切好的分段不变）。')
            .fontSize(HosType.caption)
            .fontColor(HosColors.textSecondary)
            .width('100%')
            .margin({ top: HosSpacing.md })
        }
        .width('100%')
        .padding(HosSpacing.lg)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
