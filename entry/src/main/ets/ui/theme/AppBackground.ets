import { AppConfigStore } from '../../help/config/AppConfigStore';
import { SettingsGateways } from '../../help/config/settings/SettingsGateways';
import { ThemeSettings } from '../../help/config/settings/ThemeSettings';

/**
 * 应用背景：有背景图时铺一层（可模糊），没有就只放内容。
 * Kotlin 源: ui/theme/AppBackground.kt（48 行，逐行对照）
 *
 * 上游逻辑（按当前明暗取资源）：
 *   hasImageBg = themeSettings.hasBackgroundImage(darkTheme)
 *   bgImagePath = darkTheme ? backgroundImageDark : backgroundImageLight
 *   blur        = darkTheme ? backgroundImageDarkBlurring : backgroundImageBlurring
 *   有图且路径非空 → AsyncImage(fillMaxSize, blur(blur.dp), ContentScale.Crop)，然后叠 content()
 *
 * ArkUI 差异（适配，不是改进）：
 *   1. Coil 的 AsyncImage → ArkUI Image；contentScale = Crop → objectFit(ImageFit.Cover)；
 *   2. blur(dp) → .blur()（ArkUI 的模糊半径单位与 dp 略有差异，视觉量级一致）；
 *   3. 上游的 hasBackgroundImage 在 ThemeSettings 上是扩展函数，本端在组件内按同一口径判断
 *      （两个字段里当前明暗对应的那个非空即算有图）。
 *   4. 主题设置未装配（AppConfigStore 未初始化）时退回「无图」——上游此时是崩溃点，本端不崩。
 */
@Component
export struct AppBackground {
  /** 当前是否深色（由宿主按 ThemeResolver.resolveDarkTheme 算好后传入） */
  @Prop darkTheme: boolean = false;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  private theme(): ThemeSettings | null {
    if (!AppConfigStore.initialized) {
      return null;
    }
    return SettingsGateways.theme.currentSettings;
  }

  /** 上游 ThemeSettings.hasBackgroundImage(darkTheme) */
  private imagePath(): string {
    const theme: ThemeSettings | null = this.theme();
    if (theme === null) {
      return '';
    }
    const path: string | null = this.darkTheme ? theme.backgroundImageDark : theme.backgroundImageLight;
    return path === null ? '' : path;
  }

  private blurRadius(): number {
    const theme: ThemeSettings | null = this.theme();
    if (theme === null) {
      return 0;
    }
    return this.darkTheme ? theme.backgroundImageDarkBlurring : theme.backgroundImageBlurring;
  }

  build() {
    Stack() {
      if (this.imagePath().length > 0) {
        Image(this.imagePath())
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .blur(this.blurRadius())
      }
      Column() {
        this.content()
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}
