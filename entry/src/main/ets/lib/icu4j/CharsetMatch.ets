import type { CharsetRecognizer } from './CharsetRecognizer';
import type { DetectorView } from './DetectorView';

// Java: public class CharsetMatch implements Comparable<CharsetMatch>
// 边界：getReader()/getString() 依赖 java.io.InputStream/InputStreamReader 与平台字符集解码，
// 已从最小集移除（见 manual-extractions.json）；探测结果只用 name/confidence/language。
export class CharsetMatch {
  private readonly fConfidence: number;
  private readonly fCharsetName: string;
  private readonly fLang: string | null;

  constructor(
    det: DetectorView,
    rec: CharsetRecognizer,
    conf: number,
    csName?: string,
    lang?: string | null
  ) {
    // 上游两个构造器只差 charsetName/lang 的来源；det 在移除 raw/stream 字段后不再被读取，
    // 保留参数是为了与 Java 调用点一一对应。
    void det;
    this.fConfidence = conf;
    this.fCharsetName = csName === undefined ? rec.getName() : csName;
    this.fLang = lang === undefined ? rec.getLanguage() : lang;
  }

  getConfidence(): number {
    return this.fConfidence;
  }

  getName(): string {
    return this.fCharsetName;
  }

  getLanguage(): string | null {
    return this.fLang;
  }

  // Java: compareTo 只比 confidence；相等返回 0。
  compareTo(other: CharsetMatch): number {
    let compareResult: number = 0;
    if (this.fConfidence > other.fConfidence) {
      compareResult = 1;
    } else if (this.fConfidence < other.fConfidence) {
      compareResult = -1;
    }
    return compareResult;
  }
}
