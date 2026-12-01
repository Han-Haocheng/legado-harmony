import { RssSource } from '../entities/RssSource';

/**
 * 上游 data/repository/RssSourceImporter.kt（75 行）—— RSS 源导入（JSON 文本 / JSON 数组 / 直链 URL / content:// Uri）。
 *
 * 本类的全部分支都压在四类未移植依赖上，故只保留与上游一致的公开方法签名，方法体显式抛「未移植」，
 * 不用「返回空数组 / 返回原样」冒充成功（那会让导入失败看起来像导入成功）：
 *
 * TODO(缺 help/source/SourceHelp.insertRssSource)：上游 save(sources) 唯一实现就是
 *   SourceHelp.insertRssSource(*sources.toTypedArray())（批量去重 + 落库 + 通知）。
 *
 * TODO(read 的四类输入各自缺依赖)：
 *   1) JSON 字符串识别：utils 的 isJsonObject / isJsonArray / isAbsUrl / isUri
 *      （上游：text.isJsonObject() → JsonParser 取 sourceUrls 数组；text.isJsonArray() → 直接解析数组）；
 *   2) JSON 解析：com.google.gson.JsonParser + GSON.fromJsonObject / fromJsonArray（本端无 GSON 桥，见已入库的
 *      SaveMarkingUseCase 里的 MarkingJson 手写等价物 —— 这里需要同一套最小 JSON 读取能力，但 RssSource 有 40+ 字段，
 *      不适合手写，等 JSON 层落地再接）；
 *   3) 直链抓取：help/http 的 okHttpClient / newCallResponseBody / decompressed + AppConst.UA_NAME
 *      （含末尾 "#requestWithoutUA" 的特例：去掉后缀并置 UA 头为 "null"），以及 jsonPath.parse 逐项校验 sourceUrl；
 *   4) 本地 Uri 读取：Application + androidx.core.net.toUri().readText(application)（鸿蒙侧对应 file/uri 读取能力）。
 *   另外上游每处格式错误都抛 NoStackTraceException(application.getString(R.string.wrong_format))；
 *   本端 service/localBook/import/Models.ets 有同名异常类可复用，但文案资源（R.string）尚未入仓。
 */
export class RssSourceImporter {
  /**
   * 上游 suspend fun read(input: String): List<RssSource>。
   * 分支顺序（JSON 对象 → JSON 数组 → 绝对 URL → Uri → 格式错误）已按上游确认，实现待上述依赖就位。
   */
  async read(_input: string): Promise<RssSource[]> {
    throw new Error('RssSourceImporter.read: JSON/HTTP/Uri 依赖尚未移植（见类注释 TODO 1-4）');
  }

  /** 上游 suspend fun save(sources: List<RssSource>) */
  async save(_sources: RssSource[]): Promise<void> {
    throw new Error('RssSourceImporter.save: help/source/SourceHelp.insertRssSource 尚未移植（见类注释 TODO）');
  }

  /*
   * 上游另外三个私有成员，等 read 落地时一起补：
   *   private fun List<RssSource>.validate(): 首个元素 sourceUrl 为空即抛格式错误
   *   private suspend fun readUrl(sourceUrl: String): List<RssSource>（见 TODO 3）
   *   read 内联的 sourceUrls 数组分支（逐个 readUrl 后 flatMap）
   */
}
