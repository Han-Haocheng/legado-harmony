// DEBUG-ONLY —— issue #361 W0 设备探针（别名 debug 页，无任何 UI 入口，不接主路径）。
//
// 要回答：MeasureUtils.getParagraphs(styledString, { constraintWidth })[0].getLineCount()
//         是否等于 Text 组件实排行数（TextController.getLayoutManager().getLineCount()）。
//
// 启动（零触控）：hdc shell aa start -a LayoutProbeAbility -b io.legato.kazusa
// 抓取：          hdc shell hilog -x | grep LayoutProbe
//
// 口径来源（本仓正文渲染口径；不复制渲染实现，只按同一组参数构造）：
//   entry/src/main/ets/view/ReaderView.ets:2323-2332（正文 Text 属性链）
//   entry/src/main/ets/view/ReaderView.ets:1728-1758（分页侧 px 换算：fontSizePx=textSize*density，
//     lineHeightPx=fontSizePx*(lineSpacingExtra/10)，paragraphSpacingPx=lineHeightPx*(paragraphSpacing/10)，
//     letterSpacingPx=letterSpacing*fontSizePx，contentWidthPx=viewportWidthPx-(paddingL+paddingR)*density）
//   entry/src/main/ets/help/config/ReadBookConfig.ets（textSize / lineSpacingExtra / letterSpacing / paragraphSpacing 默认值）
//
// 单位换算式（探针逐档实测并打进日志）：
//   vp->px : px = UIContext.vp2px(vp)  = vp * densityPixels
//   fp->px : px = UIContext.fp2px(fp)  = fp * densityPixels * fontScale（fontScale 由系统/应用字号档位决定）
//   Text 侧 .fontSize(number) / .letterSpacing(number) 的数字单位是 fp；
//   StyledString 侧用 LengthMetrics.fp() 显式声明同一 fp 值，constraintWidth 用 LengthMetrics.px() 显式声明 px。
//   本页把 Text 的约束宽度设为 (容器宽 vp) * density 的 px 值，保证两侧约束宽度逐 px 相同。

import { LengthMetrics, UIContext, display } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { common } from '@kit.AbilityKit';
import { taskpool } from '@kit.ArkTS';
import { ReadBookConfig } from '../help/config/ReadBookConfig';

const TAG: string = 'LayoutProbe';
const DOMAIN: number = 0x0000;

function plog(msg: string): void {
  hilog.info(DOMAIN, TAG, '%{public}s', msg);
}

function perr(msg: string): void {
  hilog.error(DOMAIN, TAG, '%{public}s', msg);
}

function errText(err: Object): string {
  const e: Error = err as Error;
  const name: string = e.name === undefined ? 'Error' : e.name;
  const msg: string = e.message === undefined ? '' : e.message;
  return name + ': ' + msg;
}

/** taskpool 子线程探针 1：只证明 worker 线程可起来（子线程无 UIContext） */
@Concurrent
function offThreadEcho(text: string): string {
  return 'worker-alive len=' + text.length.toString();
}

/** taskpool 子线程探针 2：把 UIContext 送进子线程后真的调一次测量入口，取抛出的错误名/信息 */
@Concurrent
function offThreadWithUi(payload: Object): string {
  const ui: UIContext = payload as UIContext;
  try {
    const ms = ui.getMeasureUtils();
    return 'getMeasureUtils returned ' + (ms !== undefined).toString();
  } catch (err) {
    const e: Error = err as Error;
    return 'getMeasureUtils threw name=' + e.name + ' msg=' + e.message;
  }
}

interface ProbeGroup {
  name: string;
  text: string;
}

@Entry
@Component
struct LayoutMeasureProbe {
  private cfg: ReadBookConfig = new ReadBookConfig();
  @State private contentWVp: number = 300;
  private groups: ProbeGroup[] = [];
  private controllers: TextController[] = [];
  private started: boolean = false;

  aboutToAppear(): void {
    this.groups = LayoutMeasureProbe.buildGroups();
    for (let i: number = 0; i < this.groups.length; i++) {
      this.controllers.push(new TextController());
    }
    plog('probe start groups=' + this.groups.length.toString() + ' contentWVp=' + this.contentWVp.toString());
  }

  private static buildGroups(): ProbeGroup[] {
    const cn: string = '这是用来验证段落行数一致性的纯中文长文本内容，读者翻页时每一页的行数必须与分页器算出来的完全一致，' +
      '否则会出现半页空白或者文字被截断的情况。这一段没有任何英文与标点，用来单独观察汉字的断行行为是否与排版引擎一致。';
    const mixed: string = 'HarmonyOS ArkTS 段落测量 getParagraphs 与 Text 组件实排对拍，mixed 中文与 English words 交替出现，' +
      'WordBreakStrategy 在两种文字边界上的取态可能不同，这一段专门覆盖中英混排的断行位置。';
    const punct: string = '「引号开头的段落、顿号、破折号——省略号……括号（）与书名号《红楼梦》都放在行首行尾，' +
      '标点符号不应该被拆到下一行，也不应该改变整段的行数。这一段的开头与结尾都是标点。」' +
      '后续正文继续填充，保证长度足以折出多行。';
    const longEn: string = 'SupercalifragilisticexpialidociousAndAnExtremelyLongUnbreakableEnglishTokenUsedForLineBreakTesting0123456789 ' +
      'The quick brown fox jumps over the lazy dog while the paragraph measurement API decides where to break lines ' +
      'and how many lines the whole paragraph occupies at the given constraint width.';
    const emoji: string = '😀👨‍👩‍👧‍👦👍🏽🏳️‍🌈 表情符号与零宽连接符组合在测量时不应被拆断，' +
      'FamilyEmoji 由多码位拼接而成，若按码位切分会破坏字形，这一段用于观察行数是否与实排一致，' +
      '并且覆盖 Emoji 与中文混排的断行。';
    const list: ProbeGroup[] = [];
    list.push({ name: 'cn', text: cn });
    list.push({ name: 'mixed', text: mixed });
    list.push({ name: 'punct', text: punct });
    list.push({ name: 'longEn', text: longEn });
    list.push({ name: 'emoji', text: emoji });
    return list;
  }

  private wait(ms: number): Promise<void> {
    return new Promise<void>((resolve: (value: void) => void) => {
      setTimeout(() => {
        resolve();
      }, ms);
    });
  }

  private lineHeightFp(): number {
    // ReaderView.lineHeightVp(): fontSizePx * (lineSpacingExtra / 10) / density = textSize * (lineSpacingExtra / 10)
    return this.cfg.textSize * (this.cfg.lineSpacingExtra / 10);
  }

  /**
   * 与渲染侧逐项同源的 StyledString 样式：字号 fp / 字距 fp / 行高 fp / 段距 px。
   * measurePass、线程探针、失效探针共用这一份，避免探针内部两套口径。
   */
  private baseStyles(text: string): StyleOptions[] {
    const len: number = text.length;
    const density: number = this.getUIContext().vp2px(1);
    const fontSizePx: number = this.cfg.textSize * density;
    const paragraphSpacingPx: number = fontSizePx * (this.cfg.lineSpacingExtra / 10) * (this.cfg.paragraphSpacing / 10);
    const styles: StyleOptions[] = [];
    styles.push({
      start: 0, length: len, styledKey: StyledStringKey.FONT,
      styledValue: new TextStyle({ fontSize: LengthMetrics.fp(this.cfg.textSize), fontWeight: 400 })
    });
    styles.push({
      start: 0, length: len, styledKey: StyledStringKey.LETTER_SPACING,
      styledValue: new LetterSpacingStyle(LengthMetrics.fp(this.cfg.letterSpacing))
    });
    styles.push({
      start: 0, length: len, styledKey: StyledStringKey.LINE_HEIGHT,
      styledValue: new LineHeightStyle(LengthMetrics.fp(this.lineHeightFp()))
    });
    styles.push({
      start: 0, length: len, styledKey: StyledStringKey.PARAGRAPH_STYLE,
      styledValue: new ParagraphStyle({ paragraphSpacing: LengthMetrics.px(paragraphSpacingPx) })
    });
    return styles;
  }

  private gpOf(ss: StyledString, constraintPx: number): number {
    try {
      const ps = this.getUIContext().getMeasureUtils().getParagraphs(ss, {
        constraintWidth: LengthMetrics.px(constraintPx)
      });
      return ps.length > 0 ? ps[0].getLineCount() : -1;
    } catch (err) {
      perr('gpOf failed: ' + errText(err));
      return -1;
    }
  }

  /** 测：getParagraphs 行数；排：Text 实排行数。两侧字号/字距/行高/对齐/约束宽度逐项同源。 */
  private measurePass(label: string): void {
    const ui: UIContext = this.getUIContext();
    const density: number = ui.vp2px(1);
    const constraintPx: number = ui.vp2px(this.contentWVp);
    const fontSizeFp: number = this.cfg.textSize;
    const fontSizePx: number = fontSizeFp * density;
    const lineHeightFp: number = this.lineHeightFp();
    const lineHeightPx: number = fontSizePx * (this.cfg.lineSpacingExtra / 10);
    const paragraphSpacingPx: number = lineHeightPx * (this.cfg.paragraphSpacing / 10);
    const letterSpacingFp: number = this.cfg.letterSpacing;
    const letterSpacingPx: number = letterSpacingFp * fontSizePx;
    let sc: number = -1;
    try {
      sc = display.getDefaultDisplaySync().scaledDensity;
    } catch (err) {
      sc = -1;
    }
    plog('pass=' + label + ' density=' + density.toString() + ' scaledDensity=' + sc.toString() +
      ' fp2px(' + fontSizeFp.toString() + ')=' + ui.fp2px(fontSizeFp).toString() +
      ' fp*density=' + fontSizePx.toString() + ' constraintPx=' + constraintPx.toString() +
      ' letterSpacingFp=' + letterSpacingFp.toString() + ' letterSpacingPx_readerFormula=' + letterSpacingPx.toString() +
      ' lineHeightFp=' + lineHeightFp.toString() + ' lineHeightPx=' + lineHeightPx.toString() +
      ' paragraphSpacingPx=' + paragraphSpacingPx.toString());
    for (let i: number = 0; i < this.groups.length; i++) {
      const g: ProbeGroup = this.groups[i];
      let gp: number = -1;
      let gpErr: string = '';
      try {
        const styled: StyledString = new StyledString(g.text, this.baseStyles(g.text));
        const ps = ui.getMeasureUtils().getParagraphs(styled, {
          constraintWidth: LengthMetrics.px(constraintPx)
        });
        gp = ps.length > 0 ? ps[0].getLineCount() : -1;
      } catch (err) {
        gpErr = errText(err);
      }
      let txt: number = -1;
      let txtErr: string = '';
      try {
        txt = this.controllers[i].getLayoutManager().getLineCount();
      } catch (err) {
        txtErr = errText(err);
      }
      const delta: number = (gp >= 0 && txt >= 0) ? (gp - txt) : -999;
      plog('pass=' + label + ' group=' + g.name + ' len=' + g.text.length.toString() +
        ' gp=' + gp.toString() + ' txt=' + txt.toString() + ' delta=' + delta.toString() +
        (gpErr.length > 0 ? ' gpErr=' + gpErr : '') + (txtErr.length > 0 ? ' txtErr=' + txtErr : ''));
    }
  }

  /** 宽度扫档：同一字体档位下换内容宽，确认 Δ=0 不是某一个宽度的巧合 */
  private async runWidthPasses(): Promise<void> {
    const widths: number[] = [300, 220, 360];
    for (let i: number = 0; i < widths.length; i++) {
      this.contentWVp = widths[i];
      await this.wait(700);
      this.measurePass('w=' + widths[i].toString());
    }
    this.contentWVp = 300;
    await this.wait(700);
  }

  /** (a) px<->fp 换算逐档对拍：改应用字号缩放，看 Δ 是否仍为 0、fp2px 与 fp*density 何时分叉 */
  private async runScalePasses(): Promise<void> {
    const appCtx: common.ApplicationContext | null = this.appContext();
    const scales: number[] = [1.0, 0.85, 1.15, 1.3, 1.0];
    for (let i: number = 0; i < scales.length; i++) {
      const s: number = scales[i];
      if (appCtx !== null) {
        try {
          appCtx.setFontSizeScale(s);
          plog('setFontSizeScale ok scale=' + s.toString());
        } catch (err) {
          perr('setFontSizeScale failed scale=' + s.toString() + ' err=' + errText(err));
        }
      }
      await this.wait(1500);
      this.measurePass('scale=' + s.toString());
    }
  }

  /** (c) 字号档位变化后，同一个 StyledString 实例的 getLineCount 是否自动失效 */
  private async runInvalidationPass(): Promise<void> {
    const ui: UIContext = this.getUIContext();
    const text: string = this.groups[0].text;
    const constraintPx: number = ui.vp2px(this.contentWVp);
    const styles: StyleOptions[] = this.baseStyles(text);
    const cached: StyledString = new StyledString(text, styles);
    const fresh0: StyledString = new StyledString(text, styles);
    const c0: number = this.gpOf(cached, constraintPx);
    const f0: number = this.gpOf(fresh0, constraintPx);
    plog('invalidate before scale=1.0 cachedGp=' + c0.toString() + ' freshGp=' + f0.toString());
    const appCtx: common.ApplicationContext | null = this.appContext();
    if (appCtx !== null) {
      try {
        appCtx.setFontSizeScale(1.3);
        plog('invalidate setFontSizeScale ok scale=1.3');
      } catch (err) {
        perr('invalidate setFontSizeScale failed err=' + errText(err));
      }
    }
    await this.wait(1500);
    const c1: number = this.gpOf(cached, constraintPx);
    const fresh1: StyledString = new StyledString(text, styles);
    const f1: number = this.gpOf(fresh1, constraintPx);
    let txt1: number = -1;
    try {
      txt1 = this.controllers[0].getLayoutManager().getLineCount();
    } catch (err) {
      perr('invalidate getLayoutManager failed: ' + errText(err));
    }
    plog('invalidate after scale=1.3 cachedGp=' + c1.toString() + ' freshGp=' + f1.toString() +
      ' txt=' + txt1.toString() + ' cachedFreshDelta=' + (c1 - f1).toString());
    if (appCtx !== null) {
      try {
        appCtx.setFontSizeScale(1.0);
      } catch (err) {
        perr('invalidate reset failed: ' + errText(err));
      }
    }
    await this.wait(800);
  }

  /** (b) 线程：UI 线程异步回调（setTimeout / microtask）与 taskpool 子线程 */
  private async runThreadPass(): Promise<void> {
    const ui: UIContext = this.getUIContext();
    const text: string = this.groups[0].text;
    const constraintPx: number = ui.vp2px(this.contentWVp);
    const ss: StyledString = new StyledString(text, this.baseStyles(text));
    setTimeout(() => {
      plog('thread=ui-setTimeout gp=' + this.gpOf(ss, constraintPx).toString());
    }, 0);
    Promise.resolve().then(() => {
      plog('thread=ui-microtask gp=' + this.gpOf(ss, constraintPx).toString());
    });
    try {
      const r: Object = await taskpool.execute(new taskpool.Task(offThreadEcho, text));
      plog('thread=taskpool-plain result=' + (r as string));
    } catch (err) {
      perr('thread=taskpool-plain err=' + errText(err));
    }
    try {
      const r2: Object = await taskpool.execute(new taskpool.Task(offThreadWithUi, ui));
      plog('thread=taskpool-uicontext result=' + (r2 as string));
    } catch (err) {
      perr('thread=taskpool-uicontext err=' + errText(err));
    }
  }

  private appContext(): common.ApplicationContext | null {
    try {
      const host: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      return host.getApplicationContext();
    } catch (err) {
      perr('getApplicationContext failed: ' + errText(err));
      return null;
    }
  }

  private async runAll(): Promise<void> {
    try {
      await this.runWidthPasses();
      await this.runThreadPass();
      await this.runScalePasses();
      await this.runInvalidationPass();
      plog('probe done');
    } catch (err) {
      perr('runAll failed: ' + errText(err));
    }
  }

  build() {
    Scroll() {
      Column({ space: 8 }) {
        Text('LayoutProbe #361')
          .fontSize(14)
          .fontColor('#888888')
        ForEach(this.groups, (g: ProbeGroup, i: number) => {
          Text(g.text, { controller: this.controllers[i] })
            .width('100%')
            .fontSize(this.cfg.textSize)
            .lineHeight(this.lineHeightFp())
            .letterSpacing(this.cfg.letterSpacing)
            .textAlign(TextAlign.JUSTIFY)
            .fontWeight(400)
            .fontColor('#3E3D3B')
        }, (g: ProbeGroup) => g.name)
      }
      .width(this.contentWVp)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .onAppear(() => {
      if (this.started) {
        return;
      }
      this.started = true;
      setTimeout(() => {
        this.runAll();
      }, 2000);
    })
  }
}
