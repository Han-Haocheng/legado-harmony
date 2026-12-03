// 边界替身：夜间判定的输入侧。
// 产品里 ReadSessionState.isNightTheme() = isDarkThemeOverride ?: isNightThemeCompat（themeMode "1"/"2" 或系统深浅色），
// 上游在 CastCapsuleStyleStore.current() 里经 ReadStyleResolver.isNightTheme() 取这个布尔值。
// 本替身只提供「此刻是不是夜间」这一个输入，判定公式本身不在这里（属 model/ReadSessionState）。
export class ReadSessionState {
    static night: boolean = false;

    static isNightTheme(): boolean {
        return ReadSessionState.night;
    }
}
