// case 替身：utils/ConvertExtensions.hexString（Int.hexString 与产品同口径）
export function hexString(value: number): string {
  return (value >>> 0).toString(16);
}