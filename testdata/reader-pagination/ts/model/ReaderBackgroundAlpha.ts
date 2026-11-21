// Kotlin 源: .refs/pag-exp/src/model/ReaderBackgroundAlpha.kt
// 约定同 ReaderPage.ts。

/** Stored reader background opacity uses the legacy 0..100 percentage scale. */
export function readerBackgroundAlpha(percent: number): number {
  // F32: (percent / 100f).coerceIn(0f, 1f)
  const value = percent / 100;
  if (value < 0) return 0;
  if (value > 1) return 1;
  return value;
}
