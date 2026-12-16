/*
 * methods/SettingsMethods.ets —— settings.read/update + theme/manga/readAloud 的 get/update + 单本阅读配置。
 *
 * 薄适配：读走 ConfigGateway.currentSettings + 实体自己的 toPrefMap()；写走 AppConfigStore.putAll()
 * （与 ConfigGateway.update 是同一条写路径，见 help/config/AppConfigStore.ets:365 与 SettingsGateways 头注释）。
 * 实体名 -> gateway 的映射逐个显式列出（不做反射，ArkTS 无反射）。
 */

import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { SettingsGateways } from '../../help/config/settings/SettingsGateways';
import { AppModule } from '../../di/AppModule';
import { Book, ReadConfig } from '../../data/entities/Book';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn, errorMessageOf,
  paramInt, paramString } from '../BusSpec';

const ENTITY_NAMES: string[] = [
  'appShell', 'theme', 'cover', 'bookshelf', 'read', 'readAloud', 'backup', 'downloadCache',
  'other', 'manga', 'importBook', 'bookExport', 'changeSource', 'lab', 'translation', 'homepage',
  'privateAccess'
];

function isKnownEntity(entity: string): boolean {
  for (let i = 0; i < ENTITY_NAMES.length; i++) {
    if (ENTITY_NAMES[i] === entity) {
      return true;
    }
  }
  return false;
}

function entityPrefs(entity: string): Map<string, ConfigValue> | null {
  switch (entity) {
    case 'appShell': return SettingsGateways.appShell.currentSettings.toPrefMap();
    case 'theme': return SettingsGateways.theme.currentSettings.toPrefMap();
    case 'cover': return SettingsGateways.cover.currentSettings.toPrefMap();
    case 'bookshelf': return SettingsGateways.bookshelf.currentSettings.toPrefMap();
    case 'read': return SettingsGateways.read.currentSettings.toPrefMap();
    case 'readAloud': return SettingsGateways.readAloud.currentSettings.toPrefMap();
    case 'backup': return SettingsGateways.backup.currentSettings.toPrefMap();
    case 'downloadCache': return SettingsGateways.downloadCache.currentSettings.toPrefMap();
    case 'other': return SettingsGateways.other.currentSettings.toPrefMap();
    case 'manga': return SettingsGateways.manga.currentSettings.toPrefMap();
    case 'importBook': return SettingsGateways.importBook.currentSettings.toPrefMap();
    case 'bookExport': return SettingsGateways.bookExport.currentSettings.toPrefMap();
    case 'changeSource': return SettingsGateways.changeSource.currentSettings.toPrefMap();
    case 'lab': return SettingsGateways.lab.currentSettings.toPrefMap();
    case 'translation': return SettingsGateways.translation.currentSettings.toPrefMap();
    case 'homepage': return SettingsGateways.homepage.currentSettings.toPrefMap();
    case 'privateAccess': return SettingsGateways.privateAccess.currentSettings.toPrefMap();
    default: return null;
  }
}

/** ConfigValue -> 信封可编码值（primitive / string[] / null） */
function configValueOf(value: ConfigValue): Object | null {
  if (value === null) {
    return null;
  }
  if (value instanceof Array) {
    const arr: string[] = value as string[];
    return arr as Object;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  if (typeof value === 'number') {
    return value as number;
  }
  return String(value);
}

function entityPayload(entity: string, prefs: Map<string, ConfigValue>): BusMap {
  const values: BusMap = new Map<string, Object | null>();
  prefs.forEach((value: ConfigValue, key: string): void => {
    values.set(key, configValueOf(value));
  });
  const payload: BusMap = new Map<string, Object>();
  payload.set('entity', entity);
  payload.set('values', values);
  return payload;
}

/** 信封值 -> ConfigValue（数组按上游 string[] 口径归一） */
function configValuesOfPatch(patch: BusMap): Map<string, ConfigValue> {
  const out: Map<string, ConfigValue> = new Map<string, ConfigValue>();
  patch.forEach((value: Object | null, key: string): void => {
    if (value instanceof Array) {
      const arr: Object[] = value as Object[];
      const list: string[] = [];
      for (let i = 0; i < arr.length; i++) {
        list.push(String(arr[i]));
      }
      out.set(key, list as ConfigValue);
    } else if (typeof value === 'boolean') {
      out.set(key, value as boolean);
    } else if (typeof value === 'number') {
      out.set(key, value as number);
    } else if (value === null) {
      out.set(key, null);
    } else {
      out.set(key, String(value));
    }
  });
  return out;
}

/** params.get('patch') -> Map；非 Map 一律 null（调用方负责回 err 信封） */
function patchMapOf(params: BusMap): BusMap | null {
  const raw: Object | null | undefined = params.get('patch');
  return raw instanceof Map ? raw as BusMap : null;
}

class SettingsReadHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const entity: string = paramString(params, 'entity') ?? '';
    const prefs: Map<string, ConfigValue> | null = entityPrefs(entity);
    if (prefs === null) {
      err('BUS_BAD_ENTITY', '未知设置实体：' + entity, ENTITY_NAMES as Object);
      return;
    }
    ok(entityPayload(entity, prefs));
  }
}

class SettingsUpdateHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const entity: string = paramString(params, 'entity') ?? '';
    if (!isKnownEntity(entity)) {
      err('BUS_BAD_ENTITY', '未知设置实体：' + entity, ENTITY_NAMES as Object);
      return;
    }
    const patchMap: BusMap | null = patchMapOf(params);
    if (patchMap === null) {
      err('BUS_BAD_REQUEST', 'settings.update 需要 patch 为 Map', null);
      return;
    }
    const values: Map<string, ConfigValue> = configValuesOfPatch(patchMap);
    AppConfigStore.putAll(values);
    const prefs: Map<string, ConfigValue> | null = entityPrefs(entity);
    ok(prefs === null ? null : entityPayload(entity, prefs));
  }
}

function readConfigPayload(config: ReadConfig | null): BusMap {
  const payload: BusMap = new Map<string, Object>();
  if (config === null) {
    payload.set('present', false);
    return payload;
  }
  payload.set('present', true);
  payload.set('reverseToc', config.reverseToc);
  payload.set('pageAnim', config.pageAnim);
  payload.set('reSegment', config.reSegment);
  payload.set('imageStyle', config.imageStyle);
  payload.set('useReplaceRule', config.useReplaceRule);
  payload.set('delTag', config.delTag);
  payload.set('ttsEngine', config.ttsEngine);
  payload.set('splitLongChapter', config.splitLongChapter);
  payload.set('readSimulating', config.readSimulating);
  payload.set('startDate', config.startDate);
  payload.set('startChapter', config.startChapter);
  payload.set('dailyChapters', config.dailyChapters);
  payload.set('mangaColorFilter', config.mangaColorFilter);
  payload.set('mangaScrollMode', config.mangaScrollMode);
  payload.set('webtoonSidePaddingDp', config.webtoonSidePaddingDp);
  payload.set('mangaBackground', config.mangaBackground);
  payload.set('fixedType', config.fixedType);
  payload.set('translationMode', config.translationMode);
  payload.set('openCredits', config.openCredits);
  payload.set('closeCredits', config.closeCredits);
  payload.set('playMode', config.playMode);
  payload.set('audioGain', config.audioGain);
  return payload;
}

class ReadBookConfigHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const bookUrl: string = paramString(params, 'bookUrl') ?? '';
    AppModule.books.getBook(bookUrl).then((book: Book | null): void => {
      if (book === null) {
        err('BUS_BOOK_NOT_FOUND', '书籍不存在：' + bookUrl, null);
        return;
      }
      ok(readConfigPayload(book.readConfig));
    }).catch((error: Object): void => {
      err(arktsCodeOf(error), errorMessageOf(error), null);
    });
  }
}

class UpdateBookConfigHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const bookUrl: string = paramString(params, 'bookUrl') ?? '';
    const patchMap: BusMap | null = patchMapOf(params);
    if (patchMap === null) {
      err('BUS_BAD_REQUEST', 'settings.updateBookConfig 需要 patch 为 Map', null);
      return;
    }
    updateBookConfig(bookUrl, patchMap).then((payload: BusMap | null): void => {
      if (payload === null) {
        err('BUS_BOOK_NOT_FOUND', '书籍不存在：' + bookUrl, null);
        return;
      }
      ok(payload);
    }).catch((error: Object): void => {
      err(arktsCodeOf(error), errorMessageOf(error), null);
    });
  }
}

async function updateBookConfig(bookUrl: string, patch: BusMap): Promise<BusMap | null> {
  const book: Book | null = await AppModule.books.getBook(bookUrl);
  if (book === null) {
    return null;
  }
  const config: ReadConfig = book.readConfig === null ? new ReadConfig() : book.readConfig;
  applyReadConfigPatch(config, patch);
  book.readConfig = config;
  await AppModule.books.update(book);
  return readConfigPayload(book.readConfig);
}

/** 单本阅读配置的字段级 patch（字段名与上游 ReadConfig 同名） */
function applyReadConfigPatch(config: ReadConfig, patch: BusMap): void {
  const reverseToc: boolean | null = null;
  const pageAnim: number | null = paramInt(patch, 'pageAnim');
  if (patch.has('reverseToc')) {
    config.reverseToc = patch.get('reverseToc') as boolean;
  }
  if (pageAnim !== null) {
    config.pageAnim = pageAnim;
  }
  if (patch.has('reSegment')) {
    config.reSegment = patch.get('reSegment') as boolean;
  }
  if (patch.has('imageStyle')) {
    config.imageStyle = paramString(patch, 'imageStyle');
  }
  if (patch.has('delTag')) {
    config.delTag = paramInt(patch, 'delTag') ?? 0;
  }
  if (patch.has('ttsEngine')) {
    config.ttsEngine = paramString(patch, 'ttsEngine');
  }
  if (patch.has('splitLongChapter')) {
    config.splitLongChapter = patch.get('splitLongChapter') as boolean;
  }
  if (patch.has('readSimulating')) {
    config.readSimulating = patch.get('readSimulating') as boolean;
  }
  if (patch.has('mangaScrollMode')) {
    config.mangaScrollMode = paramInt(patch, 'mangaScrollMode');
  }
  if (patch.has('mangaBackground')) {
    config.mangaBackground = paramString(patch, 'mangaBackground');
  }
  if (patch.has('fixedType')) {
    config.fixedType = patch.get('fixedType') as boolean;
  }
  if (patch.has('translationMode')) {
    config.translationMode = patch.get('translationMode') as boolean;
  }
  if (patch.has('playMode')) {
    config.playMode = paramInt(patch, 'playMode') ?? 0;
  }
  if (patch.has('audioGain')) {
    config.audioGain = paramInt(patch, 'audioGain') ?? 0;
  }
}

class ThemeGetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    ok(entityPayload('theme', SettingsGateways.theme.currentSettings.toPrefMap()));
  }
}

class ThemeSetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const patchMap: BusMap | null = patchMapOf(params);
    if (patchMap === null) {
      err('BUS_BAD_REQUEST', 'settings.theme.set 需要 patch 为 Map', null);
      return;
    }
    AppConfigStore.putAll(configValuesOfPatch(patchMap));
    ok(entityPayload('theme', SettingsGateways.theme.currentSettings.toPrefMap()));
  }
}

class SettingsGetHandler implements BusHandler {
  private readonly entity: string;

  constructor(entity: string) {
    this.entity = entity;
  }

  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    ok(entityPayload(this.entity, entityPrefs(this.entity) as Map<string, ConfigValue>));
  }
}

class SettingsPatchHandler implements BusHandler {
  private readonly entity: string;

  constructor(entity: string) {
    this.entity = entity;
  }

  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const patchMap: BusMap | null = patchMapOf(params);
    if (patchMap === null) {
      err('BUS_BAD_REQUEST', this.entity + ' 更新需要 patch 为 Map', null);
      return;
    }
    AppConfigStore.putAll(configValuesOfPatch(patchMap));
    ok(entityPayload(this.entity, entityPrefs(this.entity) as Map<string, ConfigValue>));
  }
}

export function settingsMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'settings.read', params: 'entity:string', returns: 'object(entity,values)', handler: new SettingsReadHandler() },
    { name: 'settings.update', params: 'entity:string, patch:object', returns: 'object(entity,values)', handler: new SettingsUpdateHandler() },
    { name: 'settings.readBookConfig', params: 'bookUrl:string', returns: 'object(ReadConfig)', handler: new ReadBookConfigHandler() },
    { name: 'settings.updateBookConfig', params: 'bookUrl:string, patch:object', returns: 'object(ReadConfig)', handler: new UpdateBookConfigHandler() },
    { name: 'settings.theme.get', params: '', returns: 'object(entity,values)', handler: new ThemeGetHandler() },
    { name: 'settings.theme.set', params: 'patch:object', returns: 'object(entity,values)', handler: new ThemeSetHandler() },
    { name: 'settings.manga.get', params: '', returns: 'object(entity,values)', handler: new SettingsGetHandler('manga') },
    { name: 'settings.manga.update', params: 'patch:object', returns: 'object(entity,values)', handler: new SettingsPatchHandler('manga') },
    { name: 'settings.readAloud.get', params: '', returns: 'object(entity,values)', handler: new SettingsGetHandler('readAloud') },
    { name: 'settings.readAloud.update', params: 'patch:object', returns: 'object(entity,values)', handler: new SettingsPatchHandler('readAloud') },
  ];
}
