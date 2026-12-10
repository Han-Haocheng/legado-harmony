/* 旧令牌 import 已随迁移清空：../../theme/HosTokens */
import { PageScaffold } from '../scaffold/PageScaffold';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * SettingsPage —— 设置子页外壳（替代旧 config 设置组件里手拼的返回行 + Scroll，该文件已在 B2c 整文件删除）。
 *
 * 结构照旧：顶栏（返回 + 居中标题）+ 内容滚动区。顶栏改由 ui/common/scaffold 提供，
 * 与胶囊样式屏、后续所有设置屏共用一份 48vp 热区实现（原来是本文件手写 Text('‹')）。
 *
 * 与旧实现的可见差异只有一处，已登记：返回键 id 由无改成 <pageKey>.back（旧实现无 id），
 * 便于 UiTest 定位；pageKey 缺省 'settingsPage'，不传也不影响任何既有调用点。
 */
@Component
export struct SettingsPage {
  @StorageProp('md3.revision') kitRevision: number = 0;
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop pageKey: string = 'settingsPage';
  onBack: () => void = () => {};
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    PageScaffold({
      title: this.title,
      barKey: this.pageKey,
      showBack: true,
      backLabel: '返回',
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
    Scroll() {
      Column() {
        this.content()
      }
      .width('100%')
      .padding({ top: 8, bottom: 24 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
  }
}
