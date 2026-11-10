// Java 源: com/github/liuyueyi/quick/transfer/ChineseUtils.java（165 行）
//
// 逐行等价转写（库级静态门面）。与 JVM 语义显式对齐的地方：
//   1. Java 的可变参数是两个重载：preLoad(boolean, TransType...) 与 preLoad(TransType...)。
//      TS 不能按参数类型重载，拆成 preLoad(async, types) 与 preLoadTypes(types)，逻辑相同。
//   2. Java 的 async=true 会 new Thread(...).setDaemon(true).start() 在后台预热词典。
//      ArkTS/JS 没有共享内存线程（worker 各自独立堆），预热的结果对外不可观测（词典最终状态一致），
//      所以这里同步执行并在注释里标注：这是**平台边界**上的退化，不是行为变化。
//   3. loadExcludeDict 同样有两个重载（带/不带 TransType），TS 拆成 loadExcludeDict 与
//      loadExcludeDictGlobal（后者等价于上游 loadExcludeDict((Collection) dict)，走全局 "g"）。
//   4. transfer 对未知 type 的处理保持上游口径：直接按传入字符串取词典，取不到在容器里抛错。
import { TransTypes } from "./constants/TransType";
import type { TransType } from "./constants/TransType";
import { DictionaryContainer } from "./dictionary/DictionaryContainer";
import { BasicDictionary } from "./dictionary/BasicDictionary";

export class ChineseUtils {
  /**
   * 预热：加载词典，支持异步（上游真起线程；本端口同步执行，见文件头第 2 条）。
   * @param async 上游表示异步预热；这里不影响结果
   * @param types 需要预热的词典类型
   */
  static preLoad(async: boolean, types: TransType[]): void {
    // if (async) { new Thread(...).start() } else { preLoad(types) } —— 无共享堆线程，统一同步
    ChineseUtils.preLoadTypes(types);
  }

  /** Java: preLoad(TransType... transType) —— 对每种类型跑一次空串转换把词典装载起来。 */
  static preLoadTypes(types: TransType[]): void {
    for (const type of types) {
      ChineseUtils.transfer("", type);
    }
  }

  /** 卸载不用的词典，减少内存占用 */
  static unLoad(types: TransType[]): void {
    for (const type of types) {
      DictionaryContainer.getInstance().unloadDictionary(type);
    }
  }

  /** 为了解决转换库中异常的 case，支持加载自定义的排除词 */
  static loadExcludeDict(type: TransType, dict: Set<string>): void {
    DictionaryContainer.getInstance().loadExcludeDict(type, dict);
  }

  /** 适用于全局的排除词典操作（上游 loadExcludeDict(Collection) 重载） */
  static loadExcludeDictGlobal(dict: Set<string>): void {
    DictionaryContainer.getInstance().loadExcludeDict(null, dict);
  }

  /** 加载自定义词典，优先级高于默认词典（key 为转换前，value 为转换后） */
  static loadAdditionalDict(type: TransType, dict: Map<string, string>): void {
    const dictionary: BasicDictionary = DictionaryContainer.getInstance().getDictionary(type);
    for (const entry of dict.entries()) {
      dictionary.add(entry[0], entry[1]);
    }
  }

  /** 通用简繁转换接口 */
  static transfer(content: string, type: TransType): string {
    return DictionaryContainer.getInstance().getDictionary(type).convert(content);
  }

  /** 简体转繁体 */
  static s2t(content: string): string {
    return DictionaryContainer.getInstance().getDictionary(TransTypes.SIMPLE_TO_TRADITIONAL).convert(content);
  }

  /** 简体转香港繁体 */
  static s2hk(content: string): string {
    return DictionaryContainer.getInstance().getDictionary(TransTypes.SIMPLE_TO_HONGKONG).convert(content);
  }

  /** 简体转台湾繁体 */
  static s2tw(content: string): string {
    return DictionaryContainer.getInstance().getDictionary(TransTypes.SIMPLE_TO_TAIWAN).convert(content);
  }

  /** 繁体转简体 */
  static t2s(content: string): string {
    return DictionaryContainer.getInstance().getDictionary(TransTypes.TRADITIONAL_TO_SIMPLE).convert(content);
  }

  /** 香港繁体转简体 */
  static hk2s(content: string): string {
    return DictionaryContainer.getInstance().getDictionary(TransTypes.HONGKONG_TO_SIMPLE).convert(content);
  }

  /** 台湾繁体转简体 */
  static tw2s(content: string): string {
    return DictionaryContainer.getInstance().getDictionary(TransTypes.TAIWAN_TO_SIMPLE).convert(content);
  }
}
