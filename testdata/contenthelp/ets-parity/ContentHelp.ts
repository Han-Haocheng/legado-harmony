// Kotlin 源: .refs/closure-bookhelp/app/src/main/java/io/legado/app/help/book/ContentHelp.kt
// 抽取副本: .refs/contenthelp-case/src/io/legado/app/help/book/ContentHelp.kt（633 行，剥离 TextProjection）
//
// 逐方法等价转写：方法名/局部变量名/分支顺序/循环边界/字面量正则与 Kotlin 一一对应，
// 未合并分支、未做优化、未改常量。对应关系（Kotlin -> TS）：
//   reSegment / reSegmentMapped / reduceLength / splitQuote / forceSplit /
//   findNewLines / makeDict / seekIndexes / seekLast / seekIndex / match —— 全部同名同参顺序。
//
// 与 JVM 语义显式对齐的地方（换成 JS 惯用写法会静默偏航）：
//   1. StringBuilder：Kotlin/Java 的 StringBuilder 是 UTF-16 code unit 数组，且 setCharAt/insert/
//      append(cs, start, end) 都是按下标原地操作。TS 用 KtStringBuilder（number[] 存 code unit）承载，
//      避免 JS 字符串不可变导致 setCharAt 下标漂移；下标越界时抛错（对齐 JVM 的 IndexOutOfBounds）。
//   2. 逐 Char 遍历：Kotlin Char = UTF-16 code unit，故全部用 str.charAt(i) 按下标访问；
//      for..of 是 code point 语义（会吞掉孤立代理项），不能用。
//   3. String.split(Regex)：Kotlin 不把捕获组塞进结果、保留尾部空串、空串返回 [""]；JS 的
//      String.prototype.split 会把捕获组插入结果，故用 splitRegex() 复刻 Kotlin 实现。
//   4. String.replace(Regex, repl)：Kotlin 与 JS 的 $1/$2/$3 反向引用语义一致（本文件只用到这些），
//      但两侧的 \s 定义不同：Java 默认 \s = [ \t\n\x0B\f\r]（纯 ASCII）；JS 的 \s 还含
//      NBSP(U+00A0)、U+1680、U+2000–U+200A、U+2028/9、U+202F、U+205F、U+FEFF 等 Unicode 空白。
//      照抄 Kotlin 的 \s 会多剥掉这些字符（实测 141072 例差分里 36 例即此因），故本文件所有正则
//      字面量一律写成显式 ASCII 集合 [ \t\n\u000B\f\r]，与 JVM 逐字节一致；不要改回 \s。
//   5. CharSequence.trim { it <= ' ' }：按 code unit <= 32 裁剪，不用 JS trim()（trim 会去掉 U+3000 等）。
//   6. Regex.matches：Kotlin 要求整串匹配，用 matches() 复刻；PARAGRAPH_DIAGLOG 自带 ^...$ 锚点。
//   7. ArrayList(HashSet(x))：去重后 sort()，顺序与 Kotlin 一致（HashSet 顺序不影响，随后排序）。

/** Kotlin StringBuilder 的等义实现（UTF-16 code unit 序列）。 */
class KtStringBuilder {
  private items: number[];

  constructor(source: string = "") {
    this.items = [];
    for (let i = 0; i < source.length; i++) {
      this.items.push(source.charCodeAt(i));
    }
  }

  getLength(): number {
    return this.items.length;
  }

  /** Kotlin CharSequence.last()：末位字符；空串抛错（Kotlin NoSuchElementException）。 */
  last(): string {
    const index: number = this.items.length - 1;
    if (index < 0) {
      throw new Error("CharSequence is empty.");
    }
    return String.fromCharCode(this.items[index]);
  }

  charAt(index: number): string {
    if (index < 0 || index >= this.items.length) {
      throw new Error("index " + index + " out of bounds, length " + this.items.length);
    }
    return String.fromCharCode(this.items[index]);
  }

  codeAt(index: number): number {
    if (index < 0 || index >= this.items.length) {
      throw new Error("index " + index + " out of bounds, length " + this.items.length);
    }
    return this.items[index];
  }

  append(value: string): void {
    for (let i = 0; i < value.length; i++) {
      this.items.push(value.charCodeAt(i));
    }
  }

  appendChar(value: string): void {
    if (value.length !== 1) {
      throw new Error("appendChar expects exactly one code unit.");
    }
    this.items.push(value.charCodeAt(0));
  }

  /** Kotlin StringBuilder.append(cs: CharSequence, start: Int, end: Int)（半开区间）。 */
  appendRange(source: KtStringBuilder, start: number, end: number): void {
    if (start < 0 || end > source.items.length || start > end) {
      throw new Error("appendRange [" + start + ", " + end + ") out of bounds, length " + source.items.length);
    }
    for (let i = start; i < end; i++) {
      this.items.push(source.items[i]);
    }
  }

  appendStringRange(source: string, start: number, end: number): void {
    if (start < 0 || end > source.length || start > end) {
      throw new Error("appendStringRange [" + start + ", " + end + ") out of bounds, length " + source.length);
    }
    for (let i = start; i < end; i++) {
      this.items.push(source.charCodeAt(i));
    }
  }

  setCharAt(index: number, value: string): void {
    if (index < 0 || index >= this.items.length) {
      throw new Error("setCharAt " + index + " out of bounds, length " + this.items.length);
    }
    if (value.length !== 1) {
      throw new Error("setCharAt expects exactly one code unit.");
    }
    this.items[index] = value.charCodeAt(0);
  }

  insert(index: number, value: string): void {
    if (index < 0 || index > this.items.length) {
      throw new Error("insert " + index + " out of bounds, length " + this.items.length);
    }
    for (let i = 0; i < value.length; i++) {
      this.items.splice(index + i, 0, value.charCodeAt(i));
    }
  }

  substringRange(start: number, end: number): string {
    if (start < 0 || end > this.items.length || start > end) {
      throw new Error("substringRange [" + start + ", " + end + ") out of bounds, length " + this.items.length);
    }
    let out: string = "";
    for (let i = start; i < end; i++) {
      out += String.fromCharCode(this.items[i]);
    }
    return out;
  }

  toString(): string {
    let out: string = "";
    const chunk: number = 8192;
    for (let i = 0; i < this.items.length; i += chunk) {
      const end: number = Math.min(i + chunk, this.items.length);
      let part: string = "";
      for (let k = i; k < end; k++) {
        part += String.fromCharCode(this.items[k]);
      }
      out += part;
    }
    return out;
  }
}

// 句子结尾的标点。因为引号可能存在误判，不包含引号。
const MARK_SENTENCES_END: string = "？。！?!~";
const MARK_SENTENCES_END_P: string = ".？。！?!~";

// 句中标点，由于某些网站常把“，”写为"."，故英文句点按照句中标点判断
const MARK_SENTENCES_MID: string = ".，、,—…";
const MARK_SENTENCES_SAY: string = "问说喊唱叫骂道着答";

// XXX说：“”的冒号
const MARK_QUOTATION_BEFORE: string = "，：,:";

// 引号
const MARK_QUOTATION: string = "\"“”";
const MARK_QUOTATION_RIGHT: string = "\"”";

// 限制字典的长度
const WORD_MAX_LENGTH: number = 16;

/**
 * Kotlin object ContentHelp 的等义实现（用类的静态方法承载 Kotlin 单例）。
 */
export class ContentHelp {
  /**
   * 段落重排算法入口。把整篇内容输入，连接错误的分段，再把每个段落调用其他方法重新切分
   */
  static reSegment(content: string, chapterName: string): string {
    return ContentHelp.reSegmentMapped(content, chapterName);
  }

  static reSegmentMapped(content: string, chapterName: string): string {
    let content1: string = content;
    const dict: string[] = ContentHelp.makeDict(content1);
    // 正则里的空白一律写成显式 ASCII 集合 [ \t\n\u000B\f\r]，不用 \s：
    // Java 默认 \s 只含 ASCII 空白（空格 \t \n \x0B \f \r），而 JS 的 \s 还含 NBSP(U+00A0)、
    // U+1680、U+2000–U+200A、U+2028/9、U+202F、U+205F、U+FEFF 等 Unicode 空白；直接写 \s 会让
    // 译文在这些字符上比 JVM 多剥内容，破坏逐字节一致。字符类内部写作 [ \t\n\u000B\f\r…]，
    // 字符类外部写作 [ \t\n\u000B\f\r]* / +，不要写成嵌套方括号。
    // Kotlin 链式 replaceMapped(..., null) === String.replace(Regex, String)
    const prepared: string = content1
      .replace(/&quot;/g, "“")
      .replace(/[:：]['"‘”“]+/g, "：“")
      .replace(/["”“]+[ \t\n\u000B\f\r]*["”“][ \t\n\u000B\f\r"”“]*/g, "”\n“");

    let p: string[] = ContentHelp.splitRegex(prepared, /\n([ \t\n\u000B\f\r]*)/g);

    // 初始化StringBuilder的长度,在原content的长度基础上做冗余
    // Kotlin: StringBuilder((content1.length * 1.15).toInt()) —— 只是容量提示，不影响输出
    let buffer: KtStringBuilder = new KtStringBuilder();
    // 章节的文本格式为章节标题-空行-首段，所以处理段落时需要略过第一行文本。
    buffer.append("  ");
    const dropTitle: boolean = ContentHelp.trimSpaces(chapterName) === ContentHelp.trimSpaces(p[0]);
    if (!dropTitle) {
      // 去除段落内空格。unicode 3000 象形字间隔（中日韩符号和标点），不属于 ASCII 空白
      buffer.append(ContentHelp.replaceAllRegex(p[0], /[\u3000 \t\n\u000B\f\r]+/g, ""));
    }

    // 如果原文存在分段错误，需要把段落重新黏合
    for (let i = 1; i < p.length; i++) {
      if (ContentHelp.match(MARK_SENTENCES_END, buffer.last())
        || (ContentHelp.match(MARK_QUOTATION_RIGHT, buffer.last())
          && ContentHelp.match(MARK_SENTENCES_END, buffer.charAt(buffer.getLength() - 2)))) {
        buffer.append("\n");
      }
      // 段落开头以外的地方不应该有空格
      // 去除段落内空格。unicode 3000 象形字间隔（中日韩符号和标点），不属于 ASCII 空白
      buffer.append(ContentHelp.replaceAllRegex(p[i], /[\u3000 \t\n\u000B\f\r]/g, ""));
    }
    // 预分段预处理
    // ”“处理为”\n“。
    // ”。“处理为”。\n“。不考虑“？”  “！”的情况。
    // ”。xxx处理为 ”。\n xxx
    const segmented: string = buffer.toString()
      .replace(/["”“]+[ \t\n\u000B\f\r]*["”“]+/g, "”\n“")
      .replace(/["”“]+(？。！?!~)["”“]+/g, "”$1\n“")
      .replace(/["”“]+(？。！?!~)([^"”“])/g, "”$1\n$2")
      .replace(/([问说喊唱叫骂道着答])[.。]/g, "$1。\n");
    p = ContentHelp.splitRegex(segmented, /\n/g);
    buffer = new KtStringBuilder();
    for (const s of p) {
      buffer.append("\n");
      buffer.append(ContentHelp.findNewLines(s, dict));
    }
    buffer = ContentHelp.reduceLength(buffer);
    content1 = buffer.toString() // 处理章节头部空格和换行
      .replace(/^[ \t\n\u000B\f\r]+/g, "")
      .replace(/[ \t\n\u000B\f\r]*["”“]+[ \t\n\u000B\f\r]*["”“][ \t\n\u000B\f\r"”“]*/g, "”\n“")
      .replace(/[:：][”“" \t\n\u000B\f\r]+/g, "：“")
      .replace(/\n["“”]([^\n"“”]+)([,:，：]["”“])([^\n"“”]+)/g, "\n$1：“$3")
      .replace(/\n([ \t\n\u000B\f\r]*)/g, "\n");
    return content1;
  }

  /**
   * 强制切分，减少段落内的句子
   * 如果连续2对引号的段落没有提示语，进入对话模式。最后一对引号后强制切分段落
   * 如果引号内的内容长于5句，可能引号状态有误，随机分段
   * 如果引号外的内容长于3句，随机分段
   */
  private static reduceLength(str: KtStringBuilder): KtStringBuilder {
    const p: string[] = ContentHelp.splitRegex(str.toString(), /\n/g);
    const l: number = p.length;
    const b: boolean[] = [];
    for (let i = 0; i < l; i++) {
      b.push(ContentHelp.matches(/^["”“][^"“”]+["”“]$/, p[i]));
    }
    let dialogue: number = 0;
    for (let i = 0; i < l; i++) {
      if (b[i]) {
        if (dialogue < 0) {
          dialogue = 1;
        } else if (dialogue < 2) {
          dialogue++;
        }
      } else {
        if (dialogue > 1) {
          p[i] = ContentHelp.splitQuote(p[i]);
          dialogue--;
        } else if (dialogue > 0 && i < l - 2) {
          if (b[i + 1]) {
            p[i] = ContentHelp.splitQuote(p[i]);
          }
        }
      }
    }
    const string: KtStringBuilder = new KtStringBuilder();
    for (let i = 0; i < l; i++) {
      string.appendChar("\n");
      string.append(p[i]);
    }
    return string;
  }

  // 强制切分进入对话模式后，未构成 “xxx” 形式的段落
  private static splitQuote(str: string): string {
    const length: number = str.length;
    if (length < 3) {
      return str;
    }
    if (ContentHelp.match(MARK_QUOTATION, ContentHelp.charAt(str, 0))) {
      const i: number = ContentHelp.seekIndex(str, MARK_QUOTATION, 1, length - 2, true) + 1;
      if (i > 1) {
        if (!ContentHelp.match(MARK_QUOTATION_BEFORE, ContentHelp.charAt(str, i - 1))) {
          return ContentHelp.take(str, i) + "\n" + ContentHelp.substringFrom(str, i);
        }
      }
    } else if (ContentHelp.match(MARK_QUOTATION, ContentHelp.charAt(str, length - 1))) {
      const i: number = length - 1 - ContentHelp.seekIndex(str, MARK_QUOTATION, 1, length - 2, false);
      if (i > 1) {
        if (!ContentHelp.match(MARK_QUOTATION_BEFORE, ContentHelp.charAt(str, i - 1))) {
          return ContentHelp.take(str, i) + "\n" + ContentHelp.substringFrom(str, i);
        }
      }
    }
    return str;
  }

  /**
   * 计算随机插入换行符的位置。
   * @param str 字符串
   * @param offset 传回的结果需要叠加的偏移量
   * @param min 最低几个句子，随机插入换行
   * @param gain 倍率。每个句子插入换行的数学期望 = 1 / gain , gain越大越不容易插入换行
   */
  private static forceSplit(str: string, offset: number, min: number, gain: number, tigger: number): number[] {
    const result: number[] = [];
    const arrayEnd: number[] = ContentHelp.seekIndexes(str, MARK_SENTENCES_END_P, 0, str.length - 2, true);
    const arrayMid: number[] = ContentHelp.seekIndexes(str, MARK_SENTENCES_MID, 0, str.length - 2, true);
    if (arrayEnd.length < tigger && arrayMid.length < tigger * 3) {
      return result;
    }
    let j: number = 0;
    let i: number = min;
    while (i < arrayEnd.length) {
      let k: number = 0;
      while (j < arrayMid.length) {
        if (arrayMid[j] < arrayEnd[i]) {
          k++;
        }
        j++;
      }
      if (Math.random() * gain < 0.8 + k / 2.5) {
        result.push(arrayEnd[i] + offset);
        i = Math.max(i + min, i);
      }
      i++;
    }
    return result;
  }

  // 对内容重新划分段落.输入参数str已经使用换行符预分割
  private static findNewLines(str: string, dict: string[]): string {
    const string: KtStringBuilder = new KtStringBuilder(str);
    // 标记string中每个引号的位置.特别的，用引号进行列举时视为只有一对引号。
    // 如：“锅”、“碗”视为“锅、碗”，从而避免误断句。
    const arrayQuote: number[] = [];
    // 标记插入换行符的位置，int为插入位置（str的char下标）
    let insN: number[] = [];

    // mod[i]标记str的每一段处于引号内还是引号外。范围： str.substring( array_quote.get(i), array_quote.get(i+1) )的状态。
    // 长度：array_quote.size(),但是初始化时未预估占用的长度，用空间换时间
    // 0未知，正数引号内，负数引号外。
    // 如果相邻的两个标记都为+1，那么需要增加1个引号。
    // 引号内不进行断句
    const mod: number[] = [];
    for (let k = 0; k < str.length; k++) {
      mod.push(0);
    }
    let waitClose: boolean = false;
    for (let i = 0; i < str.length; i++) {
      const c: string = ContentHelp.charAt(str, i);
      if (ContentHelp.match(MARK_QUOTATION, c)) {
        const size: number = arrayQuote.length;

        // 把“xxx”、“yy”合并为“xxx_yy”进行处理
        if (size > 0) {
          const quotePre: number = arrayQuote[size - 1];
          if (i - quotePre === 2) {
            let remove: boolean = false;
            if (waitClose) {
              if (ContentHelp.match(",，、/", ContentHelp.charAt(str, i - 1))) {
                // 考虑出现“和”这种特殊情况
                remove = true;
              }
            } else if (ContentHelp.match(",，、/和与或", ContentHelp.charAt(str, i - 1))) {
              remove = true;
            }
            if (remove) {
              string.setCharAt(i, "“");
              string.setCharAt(i - 2, "”");
              arrayQuote.splice(size - 1, 1);
              mod[size - 1] = 1;
              mod[size] = -1;
              continue;
            }
          }
        }
        arrayQuote.push(i);

        // 为xxx：“xxx”做标记
        if (i > 1) {
          // 当前发言的正引号的前一个字符
          const charB1: string = ContentHelp.charAt(str, i - 1);
          // 上次发言的正引号的前一个字符
          let charB2: string = "\u0000";
          if (ContentHelp.match(MARK_QUOTATION_BEFORE, charB1)) {
            // 如果不是第一处引号，寻找上一处断句，进行分段
            if (arrayQuote.length > 1) {
              const lastQuote: number = arrayQuote[arrayQuote.length - 2];
              let p: number = 0;
              if (charB1 === "," || charB1 === "，") {
                if (arrayQuote.length > 2) {
                  p = arrayQuote[arrayQuote.length - 3];
                  if (p > 0) {
                    charB2 = ContentHelp.charAt(str, p - 1);
                  }
                }
              }
              // if(char_b2=='.' || char_b2=='。')
              if (ContentHelp.match(MARK_SENTENCES_END_P, charB2)) {
                insN.push(p - 1);
              } else if (!ContentHelp.match("的", charB2)) {
                const lastEnd: number = ContentHelp.seekLast(str, MARK_SENTENCES_END, i, lastQuote);
                if (lastEnd > 0) {
                  insN.push(lastEnd);
                } else {
                  insN.push(lastQuote);
                }
              }
            }
            waitClose = true;
            mod[size] = 1;
            if (size > 0) {
              mod[size - 1] = -1;
              if (size > 1) {
                mod[size - 2] = 1;
              }
            }
          } else if (waitClose) {
            waitClose = false;
            insN.push(i);
          }
        }
      }
    }
    const size: number = arrayQuote.length;

    // 标记循环状态，此位置前的引号是否已经配对
    let opend: boolean = false;
    if (size > 0) {
      // 第1次遍历array_quote，令其元素的值不为0
      for (let i = 0; i < size; i++) {
        if (mod[i] > 0) {
          opend = true;
        } else if (mod[i] < 0) {
          // 连续2个反引号表明存在冲突，强制把前一个设为正引号
          if (!opend) {
            if (i > 0) {
              mod[i] = 3;
            }
          }
          opend = false;
        } else {
          opend = !opend;
          if (opend) {
            mod[i] = 2;
          } else {
            mod[i] = -2;
          }
        }
      }
      // 修正，断尾必须封闭引号
      if (opend) {
        if (arrayQuote[size - 1] - string.getLength() > -3) {
          // if((match(MARK_QUOTATION,string.charAt(string.length()-1)) || match(MARK_QUOTATION,string.charAt(string.length()-2)))){
          if (size > 1) {
            mod[size - 2] = 4;
          }
          // 0<=i<size,故无需判断size>=1
          mod[size - 1] = -4;
        } else if (!ContentHelp.match(MARK_SENTENCES_SAY, string.charAt(string.getLength() - 2))) {
          string.append("”");
        }
      }

      // 第2次循环，mod[i]由负变正时，前1字符如果是句末，需要插入换行
      let loop2Mod1: number = -1; // 上一个引号跟随内容的状态
      let loop2Mod2: number = 0; // 当前引号跟随内容的状态
      let i: number = 0;
      let j: number = arrayQuote[0] - 1; // 当前引号前一字符的序号
      if (j < 0) {
        i = 1;
        loop2Mod1 = 0;
      }
      while (i < size) {
        j = arrayQuote[i] - 1;
        loop2Mod2 = mod[i];
        if (loop2Mod1 < 0 && loop2Mod2 > 0) {
          if (ContentHelp.match(MARK_SENTENCES_END, string.charAt(j))) {
            insN.push(j);
          }
        }
        loop2Mod1 = loop2Mod2;
        i++;
      }
    }

    // 第3次循环，匹配并插入换行。
    // "xxxx" xxxx。\n xxx“xxxx”
    // 未实现

    // 使用字典验证ins_n , 避免插入不必要的换行。
    // 由于目前没有插入、的列表，无法解决 “xx”、“xx”“xx” 被插入换行的问题
    const insN1: number[] = [];
    for (const i of insN) {
      if (ContentHelp.match("\"'”“", string.charAt(i))) {
        const start: number = ContentHelp.seekLast(str, "\"'”“", i - 1, i - WORD_MAX_LENGTH);
        if (start > 0) {
          const word: string = ContentHelp.substringRange(str, start + 1, i);
          if (ContentHelp.listContains(dict, word)) {
            // 引号内如果是字典词条，后方不插入换行符（前方不需要优化）
            continue;
          } else {
            if (ContentHelp.match("的地得", ContentHelp.charAt(str, start))) {
              // xx的“xx”，后方不插入换行符（前方不需要优化）
              continue;
            }
          }
        }
      }
      insN1.push(i);
    }
    insN = insN1;

    // 随机在句末插入换行符
    insN = ContentHelp.distinctSorted(insN);
    ContentHelp.forceSplitPass(str, string, arrayQuote, insN);

    // 根据段落状态修正引号方向、计算需要插入引号的位置
    // ins_quote跟随array_quote   ins_quote[i]!=0,则array_quote.get(i)的引号前需要前插入'”'
    const insQuote: boolean[] = [];
    for (let i = 0; i < size; i++) {
      insQuote.push(false);
    }
    opend = false;
    for (let i = 0; i < size; i++) {
      const p: number = arrayQuote[i];
      if (mod[i] > 0) {
        string.setCharAt(p, "“");
        if (opend) {
          insQuote[i] = true;
        }
        opend = true;
      } else if (mod[i] < 0) {
        string.setCharAt(p, "”");
        opend = false;
      } else {
        opend = !opend;
        if (opend) {
          string.setCharAt(p, "“");
        } else {
          string.setCharAt(p, "”");
        }
      }
    }
    insN = ContentHelp.distinctSorted(insN);

    // 完成字符串拼接（从string复制、插入引号和换行
    // ins_quote 在引号前插入一个引号。   ins_quote[i]!=0,则array_quote.get(i)的引号前需要前插入'”'
    // ins_n 插入换行。数组的值表示插入换行符的位置
    const buffer: KtStringBuilder = new KtStringBuilder();
    let j: number = 0;
    let progress: number = 0;
    let nextLine: number = -1;
    if (insN.length > 0) {
      nextLine = insN[j];
    }
    for (let i = 0; i < arrayQuote.length; i++) {
      const quote: number = arrayQuote[i];

      // 把引号前的换行符与内容相间插入
      while (j < insN.length) {
        // 如果下一个换行符在当前引号前，那么需要此次处理.如果紧挨当前引号，需要考虑插入引号的情况
        if (nextLine >= quote) {
          break;
        }
        nextLine = insN[j];
        buffer.appendRange(string, progress, nextLine + 1);
        buffer.appendChar("\n");
        progress = nextLine + 1;
        j++;
      }
      if (progress < quote) {
        buffer.appendRange(string, progress, quote + 1);
        progress = quote + 1;
      }
      if (insQuote[i] && buffer.getLength() > 2) {
        if (buffer.codeAt(buffer.getLength() - 1) === 10) {
          buffer.appendChar("“");
        } else {
          buffer.insert(buffer.getLength() - 1, "”\n");
        }
      }
    }
    while (j < insN.length) {
      nextLine = insN[j];
      if (progress <= nextLine) {
        buffer.appendRange(string, progress, nextLine + 1);
        buffer.appendChar("\n");
        progress = nextLine + 1;
      }
      j++;
    }
    if (progress < string.getLength()) {
      buffer.appendRange(string, progress, string.getLength());
    }
    return buffer.toString();
  }

  /**
   * Kotlin findNewLines 里的 run { ... } 代码块（随机在句末插入换行符）。
   * 原代码用裸块限定 subs/j/progress/nextLine/gain/min/trigger 的作用域；TS 用独立方法承载，
   * 语义相同（只读取 str/string/arrayQuote，并把新位置追加进调用方传入的 insN）。
   */
  private static forceSplitPass(str: string, string: KtStringBuilder, arrayQuote: number[], insN: number[]): void {
    let subs: string = "";
    let j: number = 0;
    let progress: number = 0;
    let nextLine: number = -1;
    if (insN.length > 0) {
      nextLine = insN[j];
    }
    let gain: number = 3;
    let min: number = 0;
    let trigger: number = 2;
    for (let i = 0; i < arrayQuote.length; i++) {
      const qutoe: number = arrayQuote[i];
      if (qutoe > 0) {
        gain = 4;
        min = 2;
        trigger = 4;
      } else {
        gain = 3;
        min = 0;
        trigger = 2;
      }

      // 把引号前的换行符与内容相间插入
      while (j < insN.length) {
        // 如果下一个换行符在当前引号前，那么需要此次处理.如果紧挨当前引号，需要考虑插入引号的情况
        if (nextLine >= qutoe) {
          break;
        }
        nextLine = insN[j];
        if (progress < nextLine) {
          subs = string.substringRange(progress, nextLine);
          ContentHelp.addAll(insN, ContentHelp.forceSplit(subs, progress, min, gain, trigger));
          progress = nextLine + 1;
        }
        j++;
      }
      if (progress < qutoe) {
        subs = string.substringRange(progress, qutoe + 1);
        ContentHelp.addAll(insN, ContentHelp.forceSplit(subs, progress, min, gain, trigger));
        progress = qutoe + 1;
      }
    }
    while (j < insN.length) {
      nextLine = insN[j];
      if (progress < nextLine) {
        subs = string.substringRange(progress, nextLine);
        ContentHelp.addAll(insN, ContentHelp.forceSplit(subs, progress, min, gain, trigger));
        progress = nextLine + 1;
      }
      j++;
    }
    if (progress < string.getLength()) {
      subs = string.substringRange(progress, string.getLength());
      ContentHelp.addAll(insN, ContentHelp.forceSplit(subs, progress, min, gain, trigger));
    }
  }

  /**
   * 从字符串提取引号包围,且不止出现一次的内容为字典
   * 引号中间不包含任何标点
   *
   * Kotlin 字面量（""" 多行 + trimIndent()）：
   *   """
   *             (?<=["'”“])([^
   *             \p{P}]{1,$WORD_MAX_LENGTH})(?=["'”“])
   *             """.trimIndent()
   * trimIndent 后等价于字符串: (?<=["'”“])([^\n\p{P}]{1,16})(?=["'”“])
   * JS 需要 u 标志才能用 \p{P}；Java 的 \p{P} 与 JS 的 \p{P} 同为 Unicode P* 类别。
   */
  private static makeDict(str: string): string[] {
    const re: RegExp = new RegExp("(?<=[\"'”“])([^\\n\\p{P}]{1," + WORD_MAX_LENGTH + "})(?=[\"'”“])", "gu");
    const cache: string[] = [];
    const dict: string[] = [];
    // Kotlin: for (m in patten.findAll(str))；findAll 对零宽匹配前进 1 个 code unit，此处同样处理。
    let m: RegExpExecArray | null = re.exec(str);
    while (m !== null) {
      const word: string = m[0];
      if (ContentHelp.listContains(cache, word)) {
        if (!ContentHelp.listContains(dict, word)) {
          dict.push(word);
        }
      } else {
        cache.push(word);
      }
      if (m[0].length === 0) {
        re.lastIndex = m.index + 1;
      }
      m = re.exec(str);
    }
    return dict;
  }

  /**
   * 计算匹配到字典的每个字符的位置
   */
  private static seekIndexes(str: string, key: string, from: number, to: number, inOrder: boolean): number[] {
    const list: number[] = [];
    if (str.length - from < 1) {
      return list;
    }
    let i: number = 0;
    if (from > 0) {
      i = from;
    }
    let t: number = str.length;
    if (to > 0) {
      t = Math.min(t, to);
    }
    let c: string = "";
    while (i < t) {
      c = inOrder ? ContentHelp.charAt(str, i) : ContentHelp.charAt(str, str.length - i - 1);
      if (key.indexOf(c) !== -1) {
        if (list.length > 0 && i - list[list.length - 1] === 1) {
          list[list.length - 1] = i;
        } else {
          list.push(i);
        }
      }
      i++;
    }
    return list;
  }

  /**
   * 计算字符串最后出现与字典中字符匹配的位置
   */
  private static seekLast(str: string, key: string, from: number, to: number): number {
    if (str.length - from < 1) {
      return -1;
    }
    let i: number = str.length - 1;
    if (from < i && i > 0) {
      i = from;
    }
    let t: number = 0;
    if (to > 0) {
      t = to;
    }
    let c: string = "";
    while (i > t) {
      c = ContentHelp.charAt(str, i);
      if (key.indexOf(c) !== -1) {
        return i;
      }
      i--;
    }
    return -1;
  }

  /**
   * 计算字符串与字典中字符的最短距离
   */
  private static seekIndex(str: string, key: string, from: number, to: number, inOrder: boolean): number {
    if (str.length - from < 1) {
      return -1;
    }
    let i: number = 0;
    if (from > 0) {
      i = from;
    }
    let t: number = str.length;
    if (to > 0) {
      t = Math.min(t, to);
    }
    let c: string = "";
    while (i < t) {
      c = inOrder ? ContentHelp.charAt(str, i) : ContentHelp.charAt(str, str.length - i - 1);
      if (key.indexOf(c) !== -1) {
        return i;
      }
      i++;
    }
    return -1;
  }

  private static match(rule: string, chr: string): boolean {
    return rule.indexOf(chr) !== -1;
  }

  // ---------- 以下为承载 Kotlin 标准库行为的私有工具（非上游方法） ----------

  /** Kotlin CharSequence.trim { it <= ' ' }：按 code unit <= 32 裁掉首尾。 */
  private static trimSpaces(str: string): string {
    let start: number = 0;
    let end: number = str.length;
    while (start < end && str.charCodeAt(start) <= 32) {
      start++;
    }
    while (end > start && str.charCodeAt(end - 1) <= 32) {
      end--;
    }
    return str.substring(start, end);
  }

  /** Kotlin String.replace(Regex, String) 的全局替换（等价语义，命名显式以免与字面量替换混淆）。 */
  private static replaceAllRegex(str: string, regex: RegExp, replacement: string): string {
    return str.replace(regex, replacement);
  }

  /** Kotlin CharSequence.split(Regex)：不把捕获组放进结果，保留尾部空串，空串返回 [""]。 */
  private static splitRegex(str: string, regex: RegExp): string[] {
    const out: string[] = [];
    let lastStart: number = 0;
    const re: RegExp = new RegExp(regex.source, regex.flags.indexOf("g") === -1 ? regex.flags + "g" : regex.flags);
    let m: RegExpExecArray | null = re.exec(str);
    while (m !== null) {
      const first: number = m.index;
      const last: number = first + m[0].length - 1;
      if (first < lastStart) {
        throw new Error("splitRegex: match start " + first + " before lastStart " + lastStart);
      }
      out.push(str.substring(lastStart, first));
      lastStart = last + 1;
      if (m[0].length === 0) {
        re.lastIndex = first + 1;
      }
      m = re.exec(str);
    }
    out.push(str.substring(lastStart));
    return out;
  }

  /** Kotlin String.get(index)。 */
  private static charAt(str: string, index: number): string {
    if (index < 0 || index >= str.length) {
      throw new Error("index " + index + " out of bounds, length " + str.length);
    }
    return str.charAt(index);
  }

  /** Kotlin String.substring(startIndex)。 */
  private static substringFrom(str: string, startIndex: number): string {
    if (startIndex < 0 || startIndex > str.length) {
      throw new Error("substring start " + startIndex + " out of bounds, length " + str.length);
    }
    return str.substring(startIndex);
  }

  /** Kotlin String.substring(startIndex, endIndex)（半开区间）。 */
  private static substringRange(str: string, startIndex: number, endIndex: number): string {
    if (startIndex < 0 || endIndex > str.length || startIndex > endIndex) {
      throw new Error("substring [" + startIndex + ", " + endIndex + ") out of bounds, length " + str.length);
    }
    return str.substring(startIndex, endIndex);
  }

  /** Kotlin CharSequence.take(n)。 */
  private static take(str: string, n: number): string {
    if (n < 0) {
      return "";
    }
    if (n >= str.length) {
      return str;
    }
    return str.substring(0, n);
  }

  /** Kotlin List.contains(element)。 */
  private static listContains(list: string[], element: string): boolean {
    return list.indexOf(element) !== -1;
  }

  /** Kotlin MutableList.addAll(items)。 */
  private static addAll(target: number[], items: number[]): void {
    for (let i = 0; i < items.length; i++) {
      target.push(items[i]);
    }
  }

  /** Kotlin ArrayList(HashSet(insN)) + insN.sort()：去重后升序。 */
  private static distinctSorted(items: number[]): number[] {
    const out: number[] = [];
    for (const item of items) {
      if (out.indexOf(item) === -1) {
        out.push(item);
      }
    }
    out.sort((a: number, b: number) => a - b);
    return out;
  }

  /** Kotlin Regex.matches(str)：整串匹配（不是"包含匹配"）。 */
  private static matches(regex: RegExp, str: string): boolean {
    const m: RegExpExecArray | null = regex.exec(str);
    return m !== null && m.index === 0 && m[0].length === str.length;
  }
}
