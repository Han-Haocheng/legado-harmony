// case 替身：SettingsGateways 的 appShell / theme 两个门面（同形边界替身，字段可写）
export interface StubShellSettings { themeMode: string }
export interface StubThemeSettings {
  backgroundImageLight: string | null;
  backgroundImageDark: string | null;
  backgroundImageBlurring: number;
  backgroundImageDarkBlurring: number;
}
export const stubShellSettings: StubShellSettings = { themeMode: '1' };
export const stubThemeSettings: StubThemeSettings = {
  backgroundImageLight: null,
  backgroundImageDark: null,
  backgroundImageBlurring: 0,
  backgroundImageDarkBlurring: 0
};
export class SettingsGateways {
  static get appShell(): { currentSettings: StubShellSettings } {
    return { currentSettings: stubShellSettings };
  }
  static get theme(): { currentSettings: StubThemeSettings } {
    return { currentSettings: stubThemeSettings };
  }
}