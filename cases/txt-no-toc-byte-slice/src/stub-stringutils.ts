// 边界替身：utils/StringUtils.ets（#624 utils 批 U3 收口）只被 TextFile 消费 wordCountFormat。
// 实现沿用 stub-utils 的同口径函数（旧映射 ../../service/localBook/Utils → ./stub-utils.ts 的同一个 wordCountFormat）。
import { wordCountFormat } from './stub-utils.ts';

export class StringUtils {
  static wordCountFormat(words: number): string {
    return wordCountFormat(words);
  }
}
