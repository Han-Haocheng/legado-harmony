import {
  MultiTtsErrorCode,
  MultiTtsHttpSourceDraft,
  MultiTtsImportReport,
  MultiTtsNamedText,
  MultiTtsPackError,
  MultiTtsVoicePack,
} from '../../model/tts/MultiTtsModels';
import { MultiTtsVoicePackParser } from './MultiTtsVoicePack';
import { MultiTtsHttpSourceMapper } from './MultiTtsHttpSourceMapper';
import { HttpTTS } from '../../data/entities/HttpTTS';
import { HttpTtsCatalogDraft, HttpTtsSpeakerDraft } from '../../model/audio/ReadAloudTypes';
import { HttpTtsRepository, HttpTtsSourceCatalogEntry } from '../../data/repository/HttpTtsRepository';

/**
 * 目录 / zip 条目的读取端口。
 *
 * 产品实现走 @ohos.zlib 解包到缓存目录再读文件（平台能力承载，登记为 C 类平台替身，见 PORTING.md）；
 * 端口化的意义是解析链本身不碰平台 IO，可以离线重放（cases/multitts-voicepack 的 actual 侧）。
 */
export interface MultiTtsSourceReader {
  listEntries(root: string): Promise<string[]>;
  readEntry(root: string, name: string): Promise<string>;
}

/**
 * MultiTTS 语音包导入。
 *
 * 落库走既有唯一出口 httpTts 仓储的 importWithCatalogs（源 + 音色目录同一事务），不新建写库路径。
 * 显式失败：缺文件 / 不支持的标签 / 未知引擎 code / 被引用的引擎本端无实现（E_UNSUPPORTED_ENGINE）。
 * 未支持引擎即使不被引用也进报告 unsupported，不静默丢。
 */
export class MultiTtsVoicePackImporter {
  private readonly reader: MultiTtsSourceReader;
  private readonly repository: HttpTtsRepository;

  constructor(reader: MultiTtsSourceReader, repository: HttpTtsRepository) {
    this.reader = reader;
    this.repository = repository;
  }

  async importFrom(root: string): Promise<MultiTtsImportReport> {
    const names: string[] = await this.reader.listEntries(root);
    const resolution = MultiTtsVoicePackParser.resolveEntries(names);
    if (resolution.missing.length > 0) {
      const missing: string[] = resolution.missing.slice();
      missing.sort();
      throw new MultiTtsPackError(MultiTtsErrorCode.MissingFile, 'missing file(s): ' + missing.join(', '));
    }
    const files: MultiTtsNamedText[] = [];
    const enginesName: string | null = resolution.engines;
    const configName: string | null = resolution.config;
    const poolName: string | null = resolution.voicePool;
    const rolesName: string | null = resolution.roles;
    if (enginesName !== null) files.push(new MultiTtsNamedText(enginesName, await this.reader.readEntry(root, enginesName)));
    if (configName !== null) files.push(new MultiTtsNamedText(configName, await this.reader.readEntry(root, configName)));
    if (poolName !== null) files.push(new MultiTtsNamedText(poolName, await this.reader.readEntry(root, poolName)));
    if (rolesName !== null) files.push(new MultiTtsNamedText(rolesName, await this.reader.readEntry(root, rolesName)));

    const pack = MultiTtsVoicePackParser.parseFiles(files);
    const conversion = MultiTtsHttpSourceMapper.convert(pack);
    if (conversion.fatalCodes.length > 0) {
      throw new MultiTtsPackError(MultiTtsErrorCode.UnsupportedEngine,
        'package depends on engine(s) not implemented here: ' + conversion.fatalCodes.join(', '));
    }
    if (conversion.sources.length === 0) {
      throw new MultiTtsPackError(MultiTtsErrorCode.NoSource, 'package has no convertible http engine');
    }
    const existing: HttpTTS[] = await this.repository.getAll();
    const plan = MultiTtsHttpSourceMapper.plan(existing, conversion.sources);
    const entries: HttpTtsSourceCatalogEntry[] = [];
    let speakerCount: number = 0;
    const unmapped: string[] = [];
    for (const draft of plan.inserts) {
      entries.push(MultiTtsVoicePackImporter.toCatalogEntry(draft));
      speakerCount += draft.speakers.length;
      for (const item of draft.unmappedVars) {
        if (unmapped.indexOf(item) < 0) unmapped.push(item);
      }
    }
    if (entries.length > 0) await this.repository.importWithCatalogs(entries);

    const report = new MultiTtsImportReport();
    report.inserted = entries.length;
    report.skippedExisting = plan.skipped;
    report.speakerCount = speakerCount;
    report.unsupported = conversion.unsupported;
    report.unmappedVars = unmapped;
    return report;
  }

  private static toCatalogEntry(draft: MultiTtsHttpSourceDraft): HttpTtsSourceCatalogEntry {
    const source = new HttpTTS();
    source.name = draft.name;
    source.url = draft.url;
    source.header = draft.header;
    const catalog = new HttpTtsCatalogDraft();
    for (const speaker of draft.speakers) {
      const target = new HttpTtsSpeakerDraft();
      target.speakerName = speaker.speakerName;
      target.toneID = speaker.toneID;
      target.tags = speaker.tags;
      catalog.speakers.push(target);
    }
    return new HttpTtsSourceCatalogEntry(source, catalog);
  }

  /** 只做转换、不落库（供 UI 预览「这个包会装什么、缺什么」用）。 */
  static preview(pack: MultiTtsVoicePack): MultiTtsImportReport {
    const conversion = MultiTtsHttpSourceMapper.convert(pack);
    const report = new MultiTtsImportReport();
    report.inserted = conversion.sources.length;
    let speakers: number = 0;
    for (const source of conversion.sources) speakers += source.speakers.length;
    report.speakerCount = speakers;
    report.unsupported = conversion.unsupported;
    return report;
  }
}
