// Kotlin 源: app/src/main/java/io/legado/app/utils/ChineseUtils.kt（抽取版）
//
// 边界：上游 t2s / s2t 由 quick-transfer 词典完成。本案例只保留一张固定小表，用来钉住
// 「仓储层按 chineseConverterType 选 t2s / s2t」这条路径，不声称与全量词典等价。

const T2S_KEYS: string[] = ["漢", "龍", "書", "網"];
const T2S_VALUES: string[] = ["汉", "龙", "书", "网"];

function convert(text: string, from: string[], to: string[]): string {
  const chars: string[] = [];
  for (let i = 0; i < text.length; i++) {
    const ch: string = text.charAt(i);
    let mapped: string = ch;
    for (let k = 0; k < from.length; k++) {
      if (from[k] === ch) {
        mapped = to[k];
        break;
      }
    }
    chars.push(mapped);
  }
  return chars.join("");
}

export class ChineseUtils {
  static t2s(content: string): string {
    return convert(content, T2S_KEYS, T2S_VALUES);
  }

  static s2t(content: string): string {
    return convert(content, T2S_VALUES, T2S_KEYS);
  }
}
