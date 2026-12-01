import { HttpTTSDao } from '../dao/HttpTTSDao';
import { HttpTTS } from '../entities/HttpTTS';
import { HttpTtsEngineGateway } from '../../domain/gateway/HttpTtsEngineGateway';
import { TtsEngineDescriptor, TtsEngineKind } from '../../domain/model/readaloud/TtsCatalogModels';

/**
 * HTTP TTS 引擎描述符仓储。上游：`app/src/main/java/io/legado/app/data/repository/HttpTtsEngineRepository.kt`（27 行）。
 *
 * 1:1：id = "http:<sourceId>"、kind = Http、sourceId 为十进制字符串、displayName 取书源名、
 * providerName 固定 "HTTP TTS"、supportsVoiceDiscovery=false、loginUrl 空串回退。
 * 差异：上游 Flow.map 持续推送 → 本端一次性快照（无 Flow 通道）。
 */
export class HttpTtsEngineRepository implements HttpTtsEngineGateway {
  private readonly httpTtsDao: HttpTTSDao;

  constructor(httpTtsDao: HttpTTSDao) {
    this.httpTtsDao = httpTtsDao;
  }

  /** 上游 override fun observeAll(): Flow<List<TtsEngineDescriptor>> */
  async observeAll(): Promise<TtsEngineDescriptor[]> {
    const sources: HttpTTS[] = await this.httpTtsDao.flowAll();
    const result: TtsEngineDescriptor[] = [];
    for (const source of sources) {
      result.push(new TtsEngineDescriptor(
        'http:' + source.id.toString(),
        TtsEngineKind.Http,
        source.id.toString(),
        source.name,
        'HTTP TTS',
        false,
        source.loginUrl ?? ''
      ));
    }
    return result;
  }
}
