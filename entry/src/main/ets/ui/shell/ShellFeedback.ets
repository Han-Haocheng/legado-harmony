import { HdsSnackBar, SnackBarMessageOptions, SnackBarOperationOptions } from '@kit.UIDesignKit';

/**
 * 全局反馈入口（W1，issue #172 UI 重设计规格 v1 §3.5）。
 *
 * HdsSnackBar 的统一封装：W2/W3 把 71 处 AppToast 收编到这里（本批只建入口，不收编）。
 * 只包一条 message 的最简形态；带操作按钮/图标的高级形态由收编方按
 * SnackBarIconOptions / SnackBarOperationOptions 直接扩展。
 */
export class ShellFeedback {
  /** 全局轻反馈（等价 AppToast.show 的 HDS 形态） */
  static show(uiContext: UIContext, message: string): void {
    const snack: HdsSnackBar = new HdsSnackBar(uiContext);
    const messageOptions: SnackBarMessageOptions = {};
    messageOptions.title = message;
    const operation: SnackBarOperationOptions = {};
    snack.show({}, messageOptions, operation);
  }
}
