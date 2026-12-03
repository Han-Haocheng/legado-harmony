import { promptAction, UIContext } from '@kit.ArkUI';

/**
 * AppToast —— 全仓唯一 toast 出口。
 *
 * 现状（2026-12-03 实测）：ui/ 与 pages/ 下私有 toast 包装共 71 处 / 68 文件（已按 T0–T3 全部删除），
 * 另有直调 getPromptAction().showToast( 87 处 / 75 文件；duration 有 1500/1800/2000/2200/2500/2600 六种。
 * 本类落地后：私有包装与直调全部改 AppToast.show(...)，并按 T1–T4 分批删除（见 briefs §13）。
 *
 * 两种调用形态（为什么必须有第二种）：
 *   1) 组件内：ctx 由宿主传入或已 bind 过 —— AppToast.show(msg)；
 *   2) 静态方法/工具类里没有 UIContext —— AppToast.showOn(ctx, msg) 显式传，或启动时 AppToast.bind(ctx) 一次。
 *   不允许第三种：不要在业务里再写 getPromptAction().showToast（门禁 M1 toastSites 守）。
 *
 * duration 口径：默认 2000ms（六种档位里出现最多的一档），需要更长提示的显式传；
 * 收敛造成的可见变化（2500/1800/1500/2200/2600 -> 2000）记 docs/known-deviations.md。
 */
export class AppToast {
  /** 默认时长（毫秒）—— 全仓唯一默认值 */
  static readonly DEFAULT_DURATION: number = 2000;
  /** 启动时绑定的 UIContext（MainScreen/pages/Index 各一次）；未绑定也能用，见 show 的回落分支 */
  private static ctx: UIContext | null = null;

  /** 启动/宿主挂载时绑定一次；同参数可重复调用（幂等） */
  static bind(ctx: UIContext): void {
    AppToast.ctx = ctx;
  }

  /** 页面销毁/Ability 退出时解绑，避免持有已失效的 UI 实例 */
  static unbind(): void {
    AppToast.ctx = null;
  }

  /** 是否有可用 UIContext（诊断用：false 说明还没 bind，走的是全局回落） */
  static isBound(): boolean {
    return AppToast.ctx !== null;
  }

  /** 组件内首选：有绑定就用绑定的 ctx，没有就走 promptAction 全局回落 */
  static show(message: string | Resource, duration: number = AppToast.DEFAULT_DURATION): void {
    const ctx: UIContext | null = AppToast.ctx;
    if (ctx !== null) {
      ctx.getPromptAction().showToast({ message: message, duration: duration });
      return;
    }
    promptAction.showToast({ message: message, duration: duration });
  }

  /** 静态工具里没有 UIContext 时显式传（不依赖 bind 时序） */
  static showOn(ctx: UIContext, message: string | Resource, duration: number = AppToast.DEFAULT_DURATION): void {
    ctx.getPromptAction().showToast({ message: message, duration: duration });
  }
}
