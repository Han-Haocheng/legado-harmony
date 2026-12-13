/**
 * 崩溃报告页。上游：ui/about/CrashReportScreen.kt（115 行）+ CrashReportActivity.kt。
 *
 * 组件映射（docs/ui-baseline.md §4）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar → SettingsPage（标题「崩溃日志」，返回键 = 关闭）
 *   BugReport 图标 + 标题文案              → Text（字符图标 + 文案）
 *   SelectionContainer + 双向滚动          → Scroll（纵向）+ 等宽 Text，可长按选中
 *   ConfirmDismissButtonsRow              → Row 两个按钮（重启应用 / 复制文本）
 *   Snackbar                              → AppToast.show
 *
 * 功能点清单：
 *   [x] 1. 展示崩溃文本（errorText），空串时显示「没有崩溃信息」占位
 *   [x] 2. 等宽字体、保留原始换行
 *   [x] 3. 复制文本到系统剪贴板（pasteboard）
 *   [x] 4. 空文本时「复制文本」不可用（与上游 confirmEnabled = errorText.isNotBlank 一致）
 *   [x] 5. 关闭（返回 / 左上返回键都回退一层）
 *   [x] 6. 重启入口保留（点击给出原因）
 *   [ ] 7. 重启应用：不可用（见下）
 *   [ ] 8. 崩溃时自动拉起本页：不可用（见下）
 *
 * 不可用（如实标注）：
 *   · 重启应用：鸿蒙未提供「重启自身应用」的公开 API。terminateSelf() 只结束当前 Ability 进程、
 *     不会重新拉起（需用户手动重开），所以不做假重启；点击只 toast 说明，不调用 terminateSelf，
 *     以免丢失当前上下文。上游 onRestart 在 CrashReportActivity 里是 ProcessPhoenix 式重启。
 *   · 自动拉起：上游由 help/CrashHandler.kt:118 在未捕获异常时启动 CrashReportActivity；
 *     本端没有崩溃捕获器（grep -rn CrashHandler entry/src/main/ets 0 命中），因此本页只能由
 *     路由参数 errorText 进入（当前无自然入口，见回报）。
 *
 * 数据：无数据层依赖；errorText 由路由参数（MainNavKey.CrashReportParam.errorText）传入。
 */
import { pasteboard } from '@kit.BasicServicesKit';
import { HosFontPx, HosRadius, HosSpacing } from '../theme/HosTokens';
import { SettingsPage, SettingsTheme, AppToast } from '../common';

@Component
export struct CrashReportScreen {
  /** 上游 CrashReportScreen(errorText) —— 崩溃堆栈原文 */
  @Prop errorText: string = '';
  onClose: () => void = () => {};
  /** 上游 onRestart：交给宿主决定（本端无自重启能力，宿主可只做关闭） */
  onRestart: () => void = () => {};


  private async copyText(): Promise<void> {
    if (this.errorText.trim().length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData =
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.errorText);
      await pasteboard.getSystemPasteboard().setData(data);
      AppToast.show('已复制崩溃信息');
    } catch (error) {
      AppToast.show('复制失败：' + (error as Error).message);
    }
  }

  private restart(): void {
    AppToast.show('重启应用不可用：鸿蒙未提供自重启接口，请手动重新打开应用');
    this.onRestart();
  }

  build() {
    Column() {
      SettingsPage({ title: '崩溃日志', onBack: () => { this.onClose(); } }) {
        Column() {
          Text('💥')
            .fontSize(HosFontPx.display)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 8, bottom: 8 })
          Text('应用遇到了问题')
            .fontSize(HosFontPx.title4)
            .fontWeight(FontWeight.Medium)
            .fontColor(SettingsTheme.text())
            .width('100%')
            .textAlign(TextAlign.Start)
          Text('把下面的信息复制给开发者，能帮助定位问题。')
            .fontSize(HosFontPx.body3)
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .margin({ top: 4, bottom: 10 })

          Scroll() {
            Text(this.errorText.trim().length === 0 ? '没有崩溃信息' : this.errorText)
              .fontSize(HosFontPx.body3)
              .fontColor(SettingsTheme.text())
              .fontFamily('monospace')
              .width('100%')
              .padding(HosSpacing.sm)
          }
          .scrollBar(BarState.Auto)
          .width('100%')
          .height(420)
          .backgroundColor(SettingsTheme.surfaceLow())
          .borderRadius(HosRadius.grid)

          Row() {
            Text('重启应用')
              .fontSize(HosFontPx.subtitle2)
              .fontColor(SettingsTheme.text())
              .constraintSize({ minHeight: 40 })
              .padding({ left: 18, right: 18 })
              .textAlign(TextAlign.Center)
              .borderRadius(HosRadius.button)
              .border({ width: 1, color: SettingsTheme.outline() })
              .onClick(() => {
                this.restart();
              })
            Text('复制文本')
              .fontSize(HosFontPx.subtitle2)
              .fontColor(SettingsTheme.accent())
              .constraintSize({ minHeight: 40 })
              .padding({ left: 18, right: 18 })
              .textAlign(TextAlign.Center)
              .borderRadius(HosRadius.button)
              .border({ width: 1, color: this.errorText.trim().length === 0
                ? SettingsTheme.outline() : SettingsTheme.accent() })
              .opacity(this.errorText.trim().length === 0 ? 0.45 : 1)
              .margin({ left: 12 })
              .onClick(() => {
                this.copyText();
              })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .margin({ top: 14, bottom: 8 })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
    }
    .width('100%')
    .height('100%')
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

@Preview({ title: 'CrashReportScreen', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct CrashReportScreenPreview {
  build() {
    Column() {
      CrashReportScreen({
        errorText: 'Fatal Exception: java.lang.NullPointerException\n  at io.legado.app.ui.about.CrashReportScreen.onCrash(CrashReportScreen.kt:42)\n  at io.legado.app.help.CrashHandler.uncaughtException(CrashHandler.kt:118)',
        onClose: (): void => {
        },
        onRestart: (): void => {
        }
      })
    }
    .backgroundColor(SettingsTheme.surfaceLow())
  }
}