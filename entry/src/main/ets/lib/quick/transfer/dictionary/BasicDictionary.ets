// Java 源: com/github/liuyueyi/quick/transfer/dictionary/BasicDictionary.java（116 行）
//
// 逐行等价转写。与 JVM 语义显式对齐的地方：
//   1. 字段 charMap / dict 在 Java 里是 protected，但 Kotlin 侧（legado ChineseUtils）用
//      synthetic property 访问的是公开 getter getChars()/getDict()/getMaxLen()。这里同名保留 getter。
//   2. convert(char) 与 convert(String) / convert(Reader, Writer) 在 Java 是重载；TS 不能按参数
//      类型重载，单字符版改名 convertChar（上游唯一的 char 调用点就是 legado convertMapped）。
//   3. convert(String) 的 catch(IOException) 分支在原实现里 printStackTrace 后仍然返回已经写出的内容；
//      这里 console.error 后照样返回 out.toString()。
//   4. Java char 是 UTF-16 code unit：buf 是「长度为 1 的 string 数组」，逐 unit 比较。
import { PushbackReader, StringReader, StringWriter } from "../Io";
import type { Reader, Writer } from "../Io";
import { Trie } from "../Trie";
import { TrieNode } from "../TrieNode";

export class BasicDictionary {
  protected name: string;
  /** 单字表：一个 code unit -> 一个 code unit */
  protected charMap: Map<string, string>;
  /** 词组表：最长匹配用 */
  protected dict: Trie;
  private maxLen: number;

  constructor(name: string, chars: Map<string, string>, dict: Trie, maxLen: number) {
    this.name = name;
    this.charMap = chars;
    this.dict = dict;
    this.maxLen = maxLen;
  }

  getChars(): Map<string, string> {
    return this.charMap;
  }

  getDict(): Trie {
    return this.dict;
  }

  getMaxLen(): number {
    return this.maxLen;
  }

  /** Java: public char convert(char ch) */
  convertChar(ch: string): string {
    const tmp: string | undefined = this.charMap.get(ch);
    if (tmp === undefined) {
      return ch;
    }
    return tmp;
  }

  /**
   * Java: public void convert(Reader reader, Writer writer)
   *
   * 定长读 + 最长匹配 + 回推，逐行照搬：
   *   - 一次读入至多 maxLen 个 code unit（PushbackReader 会把回推内容与底层补读拼满）；
   *   - bestMatch(buf, 0, len) 在窗口内取最长 Trie 叶子；
   *   - 命中就把 offset..len 回推，未命中就整窗回推再读 1 个走单字表。
   */
  convertReader(reader: Reader, writer: Writer): void {
    const inReader: PushbackReader = new PushbackReader(reader, this.maxLen);
    const buf: string[] = new Array<string>(this.maxLen).fill("");
    let len: number = -1;
    while ((len = inReader.read(buf, 0, buf.length)) !== -1) {
      const node: TrieNode | null = this.dict.bestMatch(buf, 0, len);
      if (node !== null) {
        const offset: number = node.getLevel();
        const value: string | null = node.getValue();
        writer.write(value === null ? "" : value);
        inReader.unread(buf, offset, len - offset);
      } else {
        inReader.unread(buf, 0, len);
        const ch: string = inReader.readChar();
        writer.write(this.convertChar(ch));
      }
    }
  }

  /** Java: public String convert(String str) */
  convert(str: string): string {
    const input: Reader = new StringReader(str);
    const output: StringWriter = new StringWriter();
    try {
      this.convertReader(input, output);
    } catch (error) {
      // 上游：e.printStackTrace()；之后仍然返回已经写出的部分
      console.error((error as Error).message);
    }
    return output.toString();
  }

  /**
   * Java: public void remove(String key)
   * 排除词：单字直接从单字表删掉（该字从此不被转换），词组往 Trie 里塞「自己映射到自己」，
   * 靠最长匹配压住原本的词组条目。
   */
  remove(key: string): void {
    if (key.length === 1) {
      this.charMap.delete(key);
    } else {
      // 添加过滤词，实际的效果就是自己不替换
      this.dict.add(key, key);
    }
  }

  /** Java: public void add(String key, String value) */
  add(key: string, value: string): void {
    if (key.length === 1 && value.length === 1) {
      this.charMap.set(key, value);
    } else {
      this.dict.add(key, value);
    }
  }
}
