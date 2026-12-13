import { SecondaryPage } from '../SecondaryPage';

/**
 * SettingsPage —— 设置子页外壳（过渡别名壳，2026-12-13 二级页骨架统一批）。
 *
 * 标题栏/滚动壳实现已整体收进 ui/common/SecondaryPage.ets（官方二级页标题构成：
 * 返回钮 + 左对齐页名 + 内容插槽，数值全部取官方推荐值，见该文件头）；本文件自身
 * 不再持有任何布局实现，只剩签名兼容层——ui/config/** 之外的 9 个消费屏
 * （book/about/replace 域，不在二级页车道写域）仍 import 本名；这些屏逐屏换用
 * SecondaryPage 后整文件删除（docs/facts/no-dup-migration.md「2026-12-13 二级页骨架统一」节）。
 *
 * 可见差异（全消费端统一）：页名从居中改为左对齐（官方 NavDestination 通用标题默认形态）；
 * 其余取值不变（页名 20fp Medium、栏高 56vp、返回键 48vp 热区、内容滚动壳 8/24vp）。
 * pageKey 契约不变：默认 'settingsPage'，传了的屏（如 settingsSearch）id 原样保留。
 */
@Component
export struct SettingsPage {
  @Prop title: ResourceStr = '';
  @Prop pageKey: string = 'settingsPage';
  onBack: () => void = () => {};
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    SecondaryPage({
      title: this.title,
      pageKey: this.pageKey,
      onBack: () => {
        this.onBack();
      },
      content: () => {
        this.body();
      }
    })
  }

  @Builder
  body() {
    this.content()
  }
}
