import {
  MultiTtsConversionResult,
  MultiTtsErrorCode,
  MultiTtsHttpSourceDraft,
  MultiTtsImportReport,
  MultiTtsNamedText,
  MultiTtsPackError,
  MultiTtsUnsupportedEngine,
  MultiTtsVoicePack,
} from '../../model/tts/MultiTtsModels';
import { MultiTtsVoicePackParser } from './MultiTtsVoicePack';
import { MultiTtsHttpSourceMapper } from './MultiTtsHttpSourceMapper';
import { HttpTTS } from '../../data/entities/HttpTTS';

import { HttpTtsRepository, HttpTtsSourceCatalogEntry } from '../../data/repository/HttpTtsRepository';
import {
  HttpTtsCatalogDraft,
  HttpTtsSpeakerDraft
} from '../../domain/model/readaloud/HttpTtsCatalogDraft';


/**
 * 目录 / zip 条目的读取端口。
 *
 * 产品实现走 @ohos.zlib 解包到缓存目录再读文件（平台能力承载，登记为 C 类平台替身，见 PORTING.md）；
 * 端口化的意义是解析链本身不碰平台 IO，可以离线重放（cases/multitts-voicepack 的 actual 侧）。
 */
export interface MultiTtsSourceReader {
  listEntries(root: string): Promise<string[]>;
  readEntry(root: string, name: string): Promise<string>;
  /** 释放该 root 占用的临时资源（目录形态无操作）。预检/导入结束后由调用方显式调用。 */
  release(root: string): Promise<void>;
}

/**
 * 预检结果：读包 + 转换 + 与库里已有源比对，**不落库**（issue #392 的 UI「装什么 / 缺什么」用）。
 * 不复用 MultiTtsImportReport：后者是**已落库**的回执行，字段语义不同（inserted vs sources）。
 */
export class MultiTtsImportInspection {
  /** 可转换的源草案（含各自音色数）；0 条即「无可导入源」 */
  sources: MultiTtsHttpSourceDraft[] = [];
  /** 包内全部不可转换的引擎（被包内引用者另在 fatalCodes 里列出） */
  unsupported: MultiTtsUnsupportedEngine[] = [];
  /** 被 config 组名 / 池 value 前缀 / 角色 speakerId 引用、本端无实现的引擎 code：非空即不可导入 */
  fatalCodes: string[] = [];
  /** 与库里已有源同 (name, url) 的条数（导入时会被跳过） */
  skippedExisting: number = 0;
  /** 待写入音色目录的音色总数 */
  speakerCount: number = 0;
  /** 模板里本端求值器不认识、会原样保留的表达式（按出现顺序去重） */
  unmappedVars: string[] = [];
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

  /** 只读包 + 解析（不落库）：importFrom 与预检共用同一条读取链，读 IO 全在注入的 reader 上。 */
  async readPack(root: string): Promise<MultiTtsVoicePack> {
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
    return MultiTtsVoicePackParser.parseFiles(files);
  }

  /** 预检：解析 + 转换 + 与库里已有源比对，不写库。 */
  async inspectFrom(root: string): Promise<MultiTtsImportInspection> {
    const pack: MultiTtsVoicePack = await this.readPack(root);
    const conversion: MultiTtsConversionResult = MultiTtsHttpSourceMapper.convert(pack);
    const inspection: MultiTtsImportInspection = new MultiTtsImportInspection();
    inspection.sources = conversion.sources;
    inspection.unsupported = conversion.unsupported;
    inspection.fatalCodes = conversion.fatalCodes;
    for (const source of conversion.sources) {
      inspection.speakerCount += source.speakers.length;
      for (const item of source.unmappedVars) {
        if (inspection.unmappedVars.indexOf(item) < 0) inspection.unmappedVars.push(item);
      }
    }
    const existing: HttpTTS[] = await this.repository.getAll();
    inspection.skippedExisting = MultiTtsHttpSourceMapper.plan(existing, conversion.sources).skipped;
    return inspection;
  }

  /** 释放该 root 的临时资源（目录形态无操作；实现见 help/tts/MultiTtsZlibSourceReader.ets）。 */
  async release(root: string): Promise<void> {
    await this.reader.release(root);
  }

  async importFrom(root: string): Promise<MultiTtsImportReport> {
    const pack: MultiTtsVoicePack = await this.readPack(root);
    const conversion: MultiTtsConversionResult = MultiTtsHttpSourceMapper.convert(pack);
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
    // 主键分配：HttpTTS.id 的类默认值是 Date.now()，同一毫秒里建多条会撞成同一个 id，而 dao.insert
    // 是 INSERT OR REPLACE —— 撞 id 会让后一条覆盖前一条（一个包含 N 个 http 引擎的包只落 1 行）。
    // 故按「库内已有 id ∪ 本次已分配 id」逐个避让，起点 Date.now()（与上游默认值同量级）。
    const usedIds: Set<number> = new Set<number>();
    for (const source of existing) usedIds.add(source.id);
    let nextId: number = Date.now();
    for (const draft of plan.inserts) {
      while (usedIds.has(nextId)) nextId++;
      usedIds.add(nextId);
      entries.push(MultiTtsVoicePackImporter.toCatalogEntry(draft, nextId));
      nextId++;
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

  private static toCatalogEntry(draft: MultiTtsHttpSourceDraft, id: number): HttpTtsSourceCatalogEntry {
    const source = new HttpTTS();
    source.id = id;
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
