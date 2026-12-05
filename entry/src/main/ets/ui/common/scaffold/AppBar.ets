import { AdaptivePadding } from '../../theme/AdaptivePadding';
import { HosOpacity, HosSizes, HosType } from '../../theme/HosTokens';
import { AppIcons } from '../theme/icons/AppIcons';
import { hasText } from '../theme/HasText';
import { HosIcon } from '../theme/icons/HosIcon';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 顶栏动作（替代各屏手拼的 Text 图标 + onClick）。
 */
export class AppBarAction {
  /** 字符图标，取 AppIcons.XXX */
  icon: string = AppIcons.MORE;
  /** 无障碍描述（也是 UiTest 的可见定位依据之一）。string：accessibilityText 只收 string */
  label: string = '';
  onTap: () => void = () => {};
  enabled: boolean = true;

  constructor(icon: string, label: string, onTap: () => void, enabled: boolean = true) {
    this.icon = icon;
    this.label = label;
    this.onTap = onTap;
    this.enabled = enabled;
  }
}

/**
 * AppBar —— 全仓唯一顶栏（替代 3 套：8 处手拼 Text('‹')、SettingsPage 内联顶栏、widget/TopBar.ets 4 组件）。
 *
 * 形态判据（与 SettingsPage:609-633 / ConfigNavScreen:30-56 逐项一致，所以迁移不改变外观）：
 *   48vp 键位 + 56vp 最小高 + 居中标题 + 左右等宽占位（标题不被右动作挤偏）。
 *
 * id 约定：barKey 非空时生成 barKey + '.back' / '.title' / '.action.<i>'，
 * 迁移时把旧 id 原样传进来（如 barKey='capsuleStyle' 保住 'capsuleStyle.back'），
 * 已有 UiTest 定位不破。
 */
@Component
export struct AppBar {
  @StorageProp('md3.revision') kitRevision: number = 0;
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键，本字段只负责「值变了重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  /** 标题下第二行（聊天页模型名、目录页章节进度等）；空 = 不渲染，保持单行高度 */
  @Prop subtitle: ResourceStr = '';
  /** id 前缀；空串 = 不生成 id（新建页面应给，便于断言） */
  @Prop barKey: string = '';
  @Prop showBack: boolean = true;
  /** string：透传给 HosIcon.label（accessibilityText 只收 string） */
  @Prop backLabel: string = '返回';
  @Prop elevation: boolean = false;
  /** true = 右槽由 trailing 自绘，不再补等宽空块（否则标题会被挤偏） */
  @Prop hasTrailing: boolean = false;
  onBack: () => void = () => {};
  actions: AppBarAction[] = [];
  /** 右槽自定义内容（给 actions 覆盖不了的场景，如搜索框） */
  @BuilderParam trailing: () => void = this.emptyTrailing;

  @Builder
  emptyTrailing() {
  }

  private idOf(suffix: string): string {
    return this.barKey.length > 0 ? this.barKey + '.' + suffix : '';
  }

  /** 返回键：48vp 热区，外包 Row 才能挂 onClick（自定义组件上不挂事件） */
  @Builder
  backSlot() {
    Row() {
      HosIcon({ name: AppIcons.BACK, label: this.backLabel, iconSize: HosType.title2, tint: KitTheme.scheme(this.kitRevision).onSurface })
    }
    .width(HosSizes.appBarButton)
    .height(HosSizes.appBarButton)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.onBack();
    })
    .id(this.idOf('back'))
  }

  /** 右槽：有动作按动作渲染，没有就放等宽空块，保证标题真正居中 */
  @Builder
  endSlot() {
    if (this.actions.length > 0) {
      ForEach(this.actions, (item: AppBarAction, index: number) => {
        Row() {
          HosIcon({
            name: item.icon,
            label: item.label,
            iconSize: HosType.title3,
            tint: item.enabled ? KitTheme.scheme(this.kitRevision).onSurface : KitTheme.scheme(this.kitRevision).outline
          })
        }
        .width(HosSizes.appBarButton)
        .height(HosSizes.appBarButton)
        .alignItems(VerticalAlign.Center)
        .justifyContent(FlexAlign.Center)
        .opacity(item.enabled ? 1 : HosOpacity.disabled)
        .accessibilityText(item.label)
        .onClick(() => {
          if (item.enabled) {
            item.onTap();
          }
        })
        .id(this.idOf('action.' + index.toString()))
      }, (item: AppBarAction, index: number) => index.toString())
    } else if (!this.hasTrailing) {
      Row()
        .width(HosSizes.appBarButton)
        .height(HosSizes.appBarButton)
    }
  }

  build() {
    Row() {
      if (this.showBack) {
        this.backSlot()
      } else {
        Row()
          .width(HosSizes.appBarButton)
          .height(HosSizes.appBarButton)
      }
      if (hasText(this.subtitle)) {
        Column() {
          Text(this.title)
            .fontSize(HosType.title3)
            .fontWeight(FontWeight.Medium)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
            .width('100%')
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .id(this.idOf('title'))
          Text(this.subtitle)
            .fontSize(HosType.caption)
            .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
            .width('100%')
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
      } else {
        Text(this.title)
          .fontSize(HosType.title3)
          .fontWeight(FontWeight.Medium)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .id(this.idOf('title'))
      }
      this.endSlot()
      this.trailing()
    }
    .width('100%')
    .constraintSize({ minHeight: HosSizes.topBarHeight })
    .alignItems(VerticalAlign.Center)
    .padding({ left: KitTheme.spacing.xs, right: KitTheme.spacing.xs })
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
    .id(this.idOf('bar'))
  }
}
