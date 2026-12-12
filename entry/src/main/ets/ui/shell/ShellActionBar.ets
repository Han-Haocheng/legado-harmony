import { ActionBarButton, HdsActionBar } from '@kit.UIDesignKit';

/**
 * HdsActionBar 槽位约定（W1，issue #172 UI 重设计规格 v1 §3）。
 *
 * W2 屏（详情/阅读）按本约定声明动作槽位：
 *   - primaryButton：主动作（如「开始阅读」）
 *   - startButtons / endButtons：次级动作（图标按钮组）
 * 本批只落槽位与转发，不接任何屏。
 */
export interface ShellActionBarSlots {
  primaryButton?: ActionBarButton;
  startButtons?: ActionBarButton[];
  endButtons?: ActionBarButton[];
}

@Component
export struct ShellActionBar {
  /** 槽位内容：由调用屏按 ShellActionBarSlots 填 */
  slots: ShellActionBarSlots = {};

  build() {
    HdsActionBar({
      primaryButton: this.slots.primaryButton,
      startButtons: this.slots.startButtons,
      endButtons: this.slots.endButtons
    })
  }
}
