import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { pasteboard, BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { AppModule } from '../../../di/AppModule';
import { BookSourceImport, BookSourceImportResult } from '../../../service/BookSourceImport';
import { HttpHelper } from '../../../help/http/HttpHelper';
import { newCallResponseBody, text } from '../../../help/http/OkHttpUtils';
import { ResponseBody } from '../../../help/http/ResponseBody';
import { RequestBuilder } from '../../../help/http/Request';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { HosColors, HosSpacing, HosSizes, HosType } from '../../theme/HosTokens';
import { Logger } from '../../../utils/AppLog';

/** 上游 #requestWithoutUA 后缀：去尾后把 User-Agent 头置为 "null"（BookSourceViewModel.kt:465-469） */
const REQUEST_WITHOUT_UA_SUFFIX: string = '#requestWithoutUA';
/** 本地文件防呆上限：书源包常在数 MB 内，64MB 以外的文件按异常拒绝 */
const MAX_IMPORT_BYTES: number = 64 * 1024 * 1024;

/**
 * 书源导入弹层（issue #296：#281 移除书源管理页后导入 UI 无入口的回归修复）。
 *
 * 上游语义对照（UPSTREAM.lock pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）：
 *   - 入口 = ui/book/source/manage/BookSourceScreen.kt 顶栏 ⋮ 下拉（:533-553）：
 *     :537-547 本地文件（OpenDocument，application/json,text/plain,text/*）、
 *     :548-550 二维码（QrCodeResult launcher :232-234）、:551-553 网址（SourceInputDialog :254-258）。
 *     BookImportActivity 在 pin 仓库全历史不存在（git log --all 0 命中）；四路径中的
 *     剪贴板是主仓 legado BookImportActivity 语义，pin 已并入「网址导入」文本框（可直接粘贴）。
 *   - 输入分发 = BookSourceViewModel.importSources（:459-476）：绝对 URL → HTTP 取文本
 *     （「#requestWithoutUA」后缀去尾并把 UA 置 null），否则整体按源 JSON 文本。
 *   - 解析 = parseImportSources（:509-537）：JSON 数组直解；单对象（含 sourceUrls 递归）；
 *     其余报格式错误。本端最小链只做「数组 + 单对象包装」（BookSourceImport.parse 只收数组）。
 *   - 落库 = saveImportedSources（:570-604，预览勾选 + 保留名称/分组/启用三开关）。
 *     本端最小链不做预览与三开关（service/BookSourceImport.ets 头注既有有意差异：
 *     备份恢复 = 以包内容为准整行覆盖），导入即落库 + 一行汇总反馈；预览面归 #295 裁决 b) 另立卡。
 *
 * 四路径实现（与 service/BookSourceImport 唯一解析/写入链对接，禁第二份）：
 *   ① 网址：TextInput → OkHttpUtils.newCallResponseBody + text（#requestWithoutUA 同上游）；
 *   ② 剪贴板：pasteboard SystemPasteboard.getDataSync().getPrimaryText()
 *      （@ohos.pasteboard.d.ts:254/1302/720）；
 *   ③ 扫码：@kit.ScanKit scanBarcode.startScanForResult（系统扫码 UI 相机权限预授权，
 *      @hms.core.scan.scanBarcode.d.ts:14-15；ScanResult.originalValue :198；
 *      模拟器无摄像头 → 运行期报错，未验证项见 PR）；
 *   ④ 本地文件：DocumentViewPicker + fileIo 读文本（service/BackupService.importFromFile:174-195 同款形态）。
 *
 * 导入成功由宿主（FindScreen）关弹层、给反馈并经 MainNavigator.requestSourcesRefresh()
 * 广播发现/订阅页签重读库（#190 既有通道，等价上游 FlowEventBus 书源刷新事件）。
 */
@Component
export struct BookSourceImportSheet {
  /** 导入成功回调：summary 为 BookSourceImportResult.summary() 一行摘要（新增 X · 更新 Y …） */
  onImportFinished: (summary: string) => void = (_summary: string): void => {
  };
  /** 一次导入进行中：防重复触发，四个入口按钮统一置灰 */
  @State importing: boolean = false;
  /** 网址输入框内容 */
  @State importUrl: string = '';

  private abilityContext(): common.UIAbilityContext | undefined {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      return undefined;
    }
    return host as common.UIAbilityContext;
  }

  /** 四路径共同落点：绝对 URL → 取文本，否则整体按源 JSON 文本；再走唯一解析/写入链 importText */
  private async importInput(input: string): Promise<void> {
    const trimmed: string = input.trim();
    if (trimmed.length === 0) {
      ShellFeedback.show(this.getUIContext(), '内容为空');
      return;
    }
    if (this.importing) {
      return;
    }
    this.importing = true;
    try {
      let sourceText: string;
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        sourceText = await this.fetchSourceText(trimmed);
      } else {
        sourceText = trimmed;
      }
      const result: BookSourceImportResult =
        await BookSourceImport.importText(this.normalizeSingleObject(sourceText), AppModule.bookSources);
      this.onImportFinished(result.summary());
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      Logger.error('BookSourceImportSheet 导入失败: ' + e.message);
      ShellFeedback.show(this.getUIContext(), '导入失败：' + e.message);
    } finally {
      this.importing = false;
    }
  }

  /** 上游 importSources 的 URL 分支：#requestWithoutUA 后缀去尾 + UA 置 null，否则普通 GET */
  private async fetchSourceText(input: string): Promise<string> {
    let url: string = input;
    let withoutUa: boolean = false;
    if (url.endsWith(REQUEST_WITHOUT_UA_SUFFIX)) {
      withoutUa = true;
      url = url.substring(0, url.length - REQUEST_WITHOUT_UA_SUFFIX.length);
    }
    const body: ResponseBody = await newCallResponseBody(HttpHelper.okHttpClient(), 0,
      (b: RequestBuilder) => {
        b.url(url);
        b.get();
        if (withoutUa) {
          b.addHeader('User-Agent', 'null');
        }
      });
    return text(body, null);
  }

  /** 上游 parseImportSources:528 单对象分支的等价物：'{…}' 文本包成数组再 parse（parse 只收数组） */
  private normalizeSingleObject(sourceText: string): string {
    const trimmed: string = sourceText.trim();
    if (trimmed.length > 0 && trimmed.charAt(0) === '{') {
      return '[' + trimmed + ']';
    }
    return sourceText;
  }

  /** ② 剪贴板路径（主仓 BookImportActivity 语义；pin 里并入网址文本框，这里保持独立项） */
  private async importFromClipboard(): Promise<void> {
    const data: pasteboard.PasteData = pasteboard.getSystemPasteboard().getDataSync();
    const content: string = data.getPrimaryText();
    if (content === null || content.trim().length === 0) {
      ShellFeedback.show(this.getUIContext(), '剪贴板没有内容');
      return;
    }
    await this.importInput(content);
  }

  /** ③ 扫码路径：系统扫码 UI（相机权限系统级预授权）；模拟器无摄像头时运行期报错 */
  private async importByScan(): Promise<void> {
    const host: common.UIAbilityContext | undefined = this.abilityContext();
    if (host === undefined) {
      ShellFeedback.show(this.getUIContext(), '拿不到应用上下文，无法扫码');
      return;
    }
    const options: scanBarcode.ScanOptions = { scanTypes: [scanCore.ScanType.QR_CODE] };
    try {
      const result: scanBarcode.ScanResult = await scanBarcode.startScanForResult(host, options);
      await this.importInput(result.originalValue);
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      Logger.error('BookSourceImportSheet 扫码失败: ' + e.code + ' ' + e.message);
      ShellFeedback.show(this.getUIContext(), '扫码失败或已取消');
    }
  }

  /** ④ 本地文件路径：DocumentSelectOptions 单选 json/txt → fileIo 读文本 */
  private async importFromFile(): Promise<void> {
    const host: common.UIAbilityContext | undefined = this.abilityContext();
    if (host === undefined) {
      ShellFeedback.show(this.getUIContext(), '拿不到应用上下文，无法选文件');
      return;
    }
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['书源文件 (.json, .txt)|.json,.txt'];
    const uris: string[] = await new picker.DocumentViewPicker(host).select(options);
    if (uris.length === 0) {
      return;
    }
    const file = await fileIo.open(uris[0], fileIo.OpenMode.READ_ONLY);
    try {
      const stat = await fileIo.stat(file.fd);
      if (stat.size <= 0 || stat.size > MAX_IMPORT_BYTES) {
        throw new Error('书源文件大小异常：' + stat.size.toString());
      }
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      const read: number = await fileIo.read(file.fd, buffer, { offset: 0, length: stat.size });
      const bytes: Uint8Array = new Uint8Array(buffer.slice(0, read));
      const content: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
      await this.importInput(content);
    } finally {
      await fileIo.close(file);
    }
  }

  build() {
    Column({ space: HosSpacing.sm }) {
      Text('导入书源')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
        .width('100%')
      Text('网址 / 剪贴板 / 扫码 / 本地文件；网址与剪贴板内容可以是书源 JSON，也可以是 JSON 直链')
        .fontSize(HosType.body3)
        .fontColor(HosColors.textSecondary)
        .width('100%')
      Row({ space: HosSpacing.sm }) {
        TextInput({ text: this.importUrl, placeholder: '书源 JSON 直链（可带 #requestWithoutUA）' })
          .fontSize(HosType.body2)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
          .constraintSize({ minHeight: HosSizes.smallButton })
          .onChange((value: string) => {
            this.importUrl = value;
          })
        Button('导入')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: HosSizes.smallButton })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .enabled(!this.importing)
          .onClick(() => {
            this.importInput(this.importUrl);
          })
      }
      .width('100%')

      Button('剪贴板导入')
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: HosSizes.smallButton })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(HosColors.textPrimary)
        .enabled(!this.importing)
        .width('100%')
        .onClick(() => {
          this.importFromClipboard();
        })
      Button('扫码导入')
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: HosSizes.smallButton })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(HosColors.textPrimary)
        .enabled(!this.importing)
        .width('100%')
        .onClick(() => {
          this.importByScan();
        })
      Button('本地文件导入')
        .fontSize(HosType.body2)
        .constraintSize({ minHeight: HosSizes.smallButton })
        .backgroundColor(HosColors.componentNormal)
        .fontColor(HosColors.textPrimary)
        .enabled(!this.importing)
        .width('100%')
        .onClick(() => {
          this.importFromFile();
        })
    }
    .padding(HosSpacing.lg)
    .width('100%')
  }
}
