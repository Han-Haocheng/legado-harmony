/**
 * 上游 api/controller/BookSourceController.kt（81 行）1:1 落盘：#679 D1（卡 #682）。
 *
 * 平台边界（登记见 docs/known-deviations.md）：
 *  - appDb.bookSourceDao → AppModule.bookSources（getAll / getBookSource / upsert，Room 同步 → Promise）；
 *  - deleteSources 的 SourceHelp.deleteBookSources → 内联等价路径：delete(url) + cache.deleteSourceVariables(url)
 *    + AppCacheManager.clearSourceVariables()；上游 SourceConfig.removeSource(key) 本端未移植（B 档缺口登记）；
 *  - GSON.fromJsonObject/fromJsonArray → JSON.parse 形状校验 + BookSource.fromJsonArray（本端唯一解析面）；
 *  - TextUtils.isEmpty → length === 0；isNotBlank → utils/RegexDeadlineSequence#isNotBlank。
 */
import { ReturnData } from '../ReturnData';
import { BookSource } from '../../data/entities/BookSource';
import { AppModule } from '../../di/AppModule';
import { AppCacheManager } from '../../help/CacheManager';
import { isNotBlank } from '../../utils/RegexDeadlineSequence';

function parseBookSourceObject(postData: string): BookSource | null {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(postData) as Object | null;
  } catch (err) {
    return null;
  }
  if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return null;
  }
  const list: BookSource[] = BookSource.fromJsonArray('[' + postData + ']');
  return list.length > 0 ? list[0] : null;
}

/** 上游 GSON.fromJsonArray<BookSource>(text).getOrNull()：非数组/坏 JSON → null */
function parseBookSourceArray(postData: string): BookSource[] | null {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(postData) as Object | null;
  } catch (err) {
    return null;
  }
  if (parsed === null || parsed === undefined || !Array.isArray(parsed)) {
    return null;
  }
  try {
    return BookSource.fromJsonArray(postData);
  } catch (err) {
    return null;
  }
}

export class BookSourceController {
  static async sources(): Promise<ReturnData> {
    const bookSources: BookSource[] = await AppModule.bookSources.getAll();
    const returnData: ReturnData = new ReturnData();
    if (bookSources.length === 0) {
      return returnData.setErrorMsg('设备源列表为空');
    }
    return returnData.setData(bookSources);
  }

  static async saveSource(postData: string | null): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    if (postData === null) {
      return returnData.setErrorMsg('数据不能为空');
    }
    const bookSource: BookSource | null = parseBookSourceObject(postData);
    if (bookSource !== null) {
      if (bookSource.bookSourceName.length === 0 || bookSource.bookSourceUrl.length === 0) {
        returnData.setErrorMsg('源名称和URL不能为空');
      } else {
        await AppModule.bookSources.upsert(bookSource);
        returnData.setData('');
      }
    } else {
      returnData.setErrorMsg('转换源失败');
    }
    return returnData;
  }

  static async saveSources(postData: string | null): Promise<ReturnData> {
    if (postData === null) {
      return new ReturnData().setErrorMsg('数据为空');
    }
    const okSources: BookSource[] = [];
    const bookSources: BookSource[] | null = parseBookSourceArray(postData);
    if (bookSources === null || bookSources.length === 0) {
      return new ReturnData().setErrorMsg('转换源失败');
    }
    for (let i: number = 0; i < bookSources.length; i++) {
      const bookSource: BookSource = bookSources[i];
      if (isNotBlank(bookSource.bookSourceName) && isNotBlank(bookSource.bookSourceUrl)) {
        await AppModule.bookSources.upsert(bookSource);
        okSources.push(bookSource);
      }
    }
    return new ReturnData().setData(okSources);
  }

  static async getSource(parameters: Map<string, string[]>): Promise<ReturnData> {
    const urlList: string[] | undefined = parameters.get('url');
    const url: string | null = urlList !== undefined && urlList.length > 0 ? urlList[0] : null;
    const returnData: ReturnData = new ReturnData();
    if (url === null || url.length === 0) {
      return returnData.setErrorMsg('参数url不能为空，请指定源地址');
    }
    const bookSource: BookSource | null = await AppModule.bookSources.getBookSource(url);
    if (bookSource === null) {
      return returnData.setErrorMsg('未找到源，请检查书源地址');
    }
    return returnData.setData(bookSource);
  }

  static async deleteSources(postData: string | null): Promise<ReturnData> {
    try {
      if (postData === null) {
        throw new Error('解析字符串为空');
      }
      let parsed: Object | null = null;
      parsed = JSON.parse(postData) as Object | null;
      if (parsed === null || parsed === undefined || !Array.isArray(parsed)) {
        throw new Error('expected array');
      }
      const sources: BookSource[] = BookSource.fromJsonArray(postData);
      for (let i: number = 0; i < sources.length; i++) {
        const key: string = sources[i].bookSourceUrl;
        await AppModule.bookSources.delete(key);
        await AppModule.cache.deleteSourceVariables(key);
      }
      AppCacheManager.clearSourceVariables();
    } catch (err) {
      const e: Error = err as Error;
      const message: string = e.message !== undefined && e.message !== null && e.message.length > 0
        ? e.message : '数据格式错误';
      return new ReturnData().setErrorMsg(message);
    }
    return new ReturnData().setData('已执行');
  }
}
