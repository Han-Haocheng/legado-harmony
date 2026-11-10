// Kotlin 源: .refs/pag-exp/src/model/ReaderTipColor.kt
// 约定同 ReaderPage.ts。

/** Reader tip color value 0 means "follow body text color", not transparent. */
export function resolveReaderTipColor(configuredColorArgb: number, bodyTextColorArgb: number): number {
  return configuredColorArgb !== 0 ? configuredColorArgb : bodyTextColorArgb;
}
