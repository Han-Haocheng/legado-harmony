/**
 * SourceCallBack —— 上游 model/SourceCallBack.kt（141 行）的最小面。
 *
 * 本卡（听书控制层硬前置）只补 3 个事件名 + callBackBook(...)：
 *   DEL_BOOK_SHELF :34 "delBookShelf"（上游 data/repository/BookSourceCallbackRepository.kt:15 用）
 *   SAVE_READ      :35 "saveRead"    （AudioPlay.kt:417 / ReadBook.kt:1917 / ReadAloudBookSession.kt:219 用）
 *   START_READ     :36 "startRead"   （AudioPlay.kt:123 / VideoPlay.kt:343 / ReadBookLoadDelegate.kt:181 用）
 * 未转写（本卡不需要，不在这里造空替身）：
 *   11 个 CLICK_* / LONG_CLICK_*（:21-31）、END_READ :37、
 *   START_SHELF_REFRESH :38、END_SHELF_REFRESH :39；
 *   callBackBtn(:40-84)、callBackSource(:116-139)（两者都需要宿主 Activity/CoroutineScope + evalJS）。
 *
 * ## 平台差异
 *  1. Kotlin object -> 类 + 静态成员（同 model/ReadSessionState.ets 的既有做法）。
 *  2. 上游 callBackBook 是 Coroutine.async + withTimeout(60000) 的 fire-and-forget，异常走 AppLog.put；
 *     本端没有协程与 source-scope evalJS，改为同步直调；缺口在真正要求值之前显式抛错，不静默 no-op。
 *  3. 上游签名 :86-92 有第 5 参 result: String? = null；本端保留同名默认参（上游 VideoPlay.kt:549 会传时间串），
 *     4 参调用形态（本卡要求）不受影响。
 *
 * ## 缺口（callBackBook 后半段，抛错点）
 *   source.evalJS(jsStr) 里要绑定 event/result/book/chapter，需要 Rhino ScriptBindings + 书源共享 scope；
 *   本端 service/jsengine 的 JsRuleEval 只有 result/baseUrl/src 三个规则级绑定（book/source/chapter 恒注入
 *   null，且没有 event 绑定），BaseSource.evalJS 仍是接口 TODO（data/entities/BaseSource.ets:105-107），
 *   AnalyzeUrl.evalJS 对同一缺口显式抛错（model/analyzeRule/AnalyzeUrl.ets:518-521）。
 *
 * ## 上游 IntentAction 对照表（本端不建枚举；service 侧直调时按此注释对照动作名）
 *   来源 app/src/main/java/io/legado/app/constant/IntentAction.kt:5-42，28 项，值 == 常量名：
 *   start / play / playNew / stop / resume / continueDownload / pause / addTimer / setTimer /
 *   setTimerChapters / prevParagraph / nextParagraph / upTtsSpeechRate / syncReadAloudLayout /
 *   refreshReadAloudCast / upTtsProgress / adjustProgress / adjustSpeed / adjustGain / prev / next /
 *   moveTo / init / remove / stopPlay / downloadReadAloudAudio / cancelDownloadReadAloudAudio /
 *   toggleVideoFloating
 */
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookSource } from '../data/entities/BookSource';

export class SourceCallBack {
  /** 开始阅读（上游 model/SourceCallBack.kt:36 const val START_READ = "startRead"） */
  static readonly START_READ: string = 'startRead';

  /** 保存阅读进度（上游 model/SourceCallBack.kt:35 const val SAVE_READ = "saveRead"） */
  static readonly SAVE_READ: string = 'saveRead';

  /** 加入书架（上游 model/SourceCallBack.kt:33 const val ADD_BOOK_SHELF = "addBookShelf"；详情页入架回调用） */
  static readonly ADD_BOOK_SHELF: string = 'addBookShelf';
  /** 移出书架（上游 model/SourceCallBack.kt:34 const val DEL_BOOK_SHELF = "delBookShelf"） */
  static readonly DEL_BOOK_SHELF: string = 'delBookShelf';

  /**
   * 书级回调（上游 model/SourceCallBack.kt:86-114）。
   *
   * 上游流程：source/book 为空或书源未开 eventListener -> 返回；callBackJs 为空 -> 返回；
   * 否则 Coroutine.async + withTimeout(60000) 里 source.evalJS(jsStr) 绑定 event/result/book/chapter，
   * 异常 AppLog.put。本端前置判断逐条保留；求值段因缺 source-scope evalJS 显式抛错（见文件头缺口）。
   */
  static callBackBook(action: string, bookSource: BookSource | null, book: Book | null,
    chapter: BookChapter | null, result: string | null = null): void {
    // 上游 :93：任一为空或没开事件监听 -> 直接返回
    if (bookSource === null || book === null || !bookSource.eventListener) {
      return;
    }
    // 上游 :94-95：回调 js 为空 -> 直接返回
    const jsStr: string | null = bookSource.getContentRule().callBackJs;
    if (jsStr === null || jsStr.length === 0) {
      return;
    }
    // 上游 :96-113：Coroutine.async + withTimeout(60000) + source.evalJS(jsStr) { event/result/book/chapter }，
    // 失败走 AppLog.put（只记日志）。本端缺 source-scope evalJS（见文件头「缺口」），显式抛错而不是静默 no-op；
    // result/chapter 先参与签名与文档对照，等 evalJS 落地后按上游绑定注入。
    const resultText: string = result === null ? 'null' : result;
    throw new Error('SourceCallBack.callBackBook: 缺 source-scope evalJS（Rhino ScriptBindings: event/result/book/chapter）'
      + '，无法执行 callBackJs；上游 shim: event=' + action + ', result=' + resultText
      + ', chapter=' + (chapter === null ? 'null' : chapter.title));
  }
}
