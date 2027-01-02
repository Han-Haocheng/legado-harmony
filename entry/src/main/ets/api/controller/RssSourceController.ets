/**
 * 上游 api/controller/RssSourceController.kt（78 行）1:1 落盘：#679 D1（卡 #682）。
 *
 * 平台边界（登记见 docs/known-deviations.md）：
 *  - appDb.rssSourceDao → AppModule.rssSources（flowAll / getByKey / insertSources / deleteSources，Room 同步 → Promise）；
 *  - GSON.fromJsonObject/fromJsonArray → JSON.parse 形状校验 + data/repository/RssSourceJson.ets 唯一解析面；
 *  - TextUtils.isEmpty → length === 0；isBlank → !utils/RegexDeadlineSequence#isNotBlank；
 *  - deleteSources 委托 canonical `help/source/SourceHelp.ets#SourceHelp.deleteRssSources`（同一事务逐条删源 +
 *    该源文章 + 变量缓存，末尾清源变量缓存）；旧内联路径（AppModule.rssSources.deleteSources + 清缓存）已删除（help 接线卡 issue #759）。
 */
import { ReturnData } from '../ReturnData';
import { RssSource } from '../../data/entities/RssSource';
import { SourceHelp } from '../../help/source/SourceHelp';
import { rssSourceFromJson } from '../../data/repository/RssSourceJson';
import { AppModule } from '../../di/AppModule';
import { isNotBlank } from '../../utils/RegexDeadlineSequence';

type JsonRecord = Record<string, Object>;

function parseRssSourceObject(postData: string): RssSource | null {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(postData) as Object | null;
  } catch (err) {
    return null;
  }
  if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return null;
  }
  return rssSourceFromJson(parsed as JsonRecord);
}

/** 上游 GSON.fromJsonArray<RssSource>(text).getOrNull()：非数组/坏 JSON → null；null 元素被过滤 */
function parseRssSourceArray(postData: string): RssSource[] | null {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(postData) as Object | null;
  } catch (err) {
    return null;
  }
  if (parsed === null || parsed === undefined || !Array.isArray(parsed)) {
    return null;
  }
  const rawList: (Object | null)[] = parsed as (Object | null)[];
  const list: RssSource[] = [];
  for (let i: number = 0; i < rawList.length; i++) {
    const item: Object | null = rawList[i];
    if (item === null || item === undefined) {
      continue;
    }
    list.push(rssSourceFromJson(item as JsonRecord));
  }
  return list;
}

export class RssSourceController {
  static async sources(): Promise<ReturnData> {
    const source: RssSource[] = await AppModule.rssSources.flowAll();
    const returnData: ReturnData = new ReturnData();
    if (source.length === 0) {
      return returnData.setErrorMsg('源列表为空');
    }
    return returnData.setData(source);
  }

  static async saveSource(postData: string | null): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    if (postData === null) {
      return returnData.setErrorMsg('数据不能为空');
    }
    const source: RssSource | null = parseRssSourceObject(postData);
    if (source === null) {
      let detail: string = '';
      try {
        JSON.parse(postData);
      } catch (err) {
        detail = (err as Error).message;
      }
      return returnData.setErrorMsg('转换源失败' + detail);
    }
    if (source.sourceName.length === 0 || source.sourceUrl.length === 0) {
      returnData.setErrorMsg('源名称和URL不能为空');
    } else {
      await AppModule.rssSources.insertSources([source]);
      returnData.setData('');
    }
    return returnData;
  }

  static async saveSources(postData: string | null): Promise<ReturnData> {
    if (postData === null) {
      return new ReturnData().setErrorMsg('数据不能为空');
    }
    const okSources: RssSource[] = [];
    const sources: RssSource[] | null = parseRssSourceArray(postData);
    if (sources === null || sources.length === 0) {
      return new ReturnData().setErrorMsg('转换源失败');
    }
    for (let i: number = 0; i < sources.length; i++) {
      const rssSource: RssSource = sources[i];
      if (!isNotBlank(rssSource.sourceName) || !isNotBlank(rssSource.sourceUrl)) {
        continue;
      }
      await AppModule.rssSources.insertSources([rssSource]);
      okSources.push(rssSource);
    }
    return new ReturnData().setData(okSources);
  }

  static async getSource(parameters: Map<string, string[]>): Promise<ReturnData> {
    const urlList: string[] | undefined = parameters.get('url');
    const url: string | null = urlList !== undefined && urlList.length > 0 ? urlList[0] : null;
    const returnData: ReturnData = new ReturnData();
    if (url === null || url.length === 0) {
      return returnData.setErrorMsg('参数url不能为空，请指定书源地址');
    }
    const source: RssSource | null = await AppModule.rssSources.getByKey(url);
    if (source === null) {
      return returnData.setErrorMsg('未找到源，请检查源地址');
    }
    return returnData.setData(source);
  }

  static async deleteSources(postData: string | null): Promise<ReturnData> {
    if (postData === null) {
      return new ReturnData().setErrorMsg('没有传递数据');
    }
    const sources: RssSource[] | null = parseRssSourceArray(postData);
    if (sources === null) {
      return new ReturnData().setErrorMsg('格式不对');
    }
    await SourceHelp.deleteRssSources(sources);
    return new ReturnData().setData('已执行');
  }
}
