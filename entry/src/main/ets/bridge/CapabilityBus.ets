/*
 * CapabilityBus.ets —— 能力注册表与调用分派（issue #511 B0）。
 *
 * register 是**唯一**注册表入口（AGENTS.md §5.1 替换即删除：同名第二次注册直接抛错）。
 * installDefaultRegistry() 是幂等的默认装配，只装配 methods/ 下的 spec 数组，别处不许再 add。
 * bus.capabilities 自省直接读同一张表，所以「自省=注册表」不可能漂移。
 */

import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusErrorFn, BusMap, BusMethodSpec, BusOkFn, BUS_UNKNOWN_METHOD_CODE, arktsCodeOf,
  errorMessageOf } from './BusSpec';
import { busMethodSpecs } from './methods/BusMethods';
import { shelfMethodSpecs } from './methods/ShelfMethods';
import { settingsMethodSpecs } from './methods/SettingsMethods';
import { appMethodSpecs } from './methods/AppMethods';
import { readerMethodSpecs } from './methods/ReaderMethods';
import { sourceMethodSpecs } from './methods/SourceMethods';
import { rssMethodSpecs } from './methods/RssMethods';
import { searchMethodSpecs } from './methods/SearchMethods';
import { ruleMethodSpecs } from './methods/RuleMethods';
import { aiMethodSpecs } from './methods/AiMethods';
import { readAloudMethodSpecs } from './methods/ReadAloudMethods';
import { exploreMethodSpecs } from './methods/ExploreMethods';
import { cacheMethodSpecs } from './methods/CacheMethods';
import { bookMethodSpecs } from './methods/BookMethods';
import { knowledgeMethodSpecs } from './methods/KnowledgeMethods';
import { backupMethodSpecs } from './methods/BackupMethods';
import { recordMethodSpecs } from './methods/RecordMethods';
import { debugMethodSpecs } from './methods/DebugMethods';
import { controlMethodSpecs } from './methods/ControlMethods';

const DOMAIN: number = 0x0000;
const TAG: string = 'LegadoBus';

export class CapabilityBus {
  private static specs: BusMethodSpec[] = [];
  private static byName: Map<string, BusMethodSpec> = new Map<string, BusMethodSpec>();
  private static installed: boolean = false;

  /** 唯一注册表：同名重复注册 = 双实现，直接抛（fail-closed） */
  static register(specs: BusMethodSpec[]): void {
    for (let i = 0; i < specs.length; i++) {
      const spec: BusMethodSpec = specs[i];
      if (CapabilityBus.byName.has(spec.name)) {
        throw new Error('能力重复注册（同名双实现）：' + spec.name);
      }
      CapabilityBus.specs.push(spec);
      CapabilityBus.byName.set(spec.name, spec);
    }
  }

  /** 幂等的默认装配；只有内部 18 点 + 内建方法 */
  static installDefaultRegistry(): void {
    if (CapabilityBus.installed) {
      return;
    }
    CapabilityBus.installed = true;
    CapabilityBus.register(busMethodSpecs((): Array<Map<string, Object>> => CapabilityBus.capabilities()));
    CapabilityBus.register(shelfMethodSpecs());
    CapabilityBus.register(settingsMethodSpecs());
    CapabilityBus.register(appMethodSpecs());
    CapabilityBus.register(readerMethodSpecs());
    CapabilityBus.register(sourceMethodSpecs());
    CapabilityBus.register(rssMethodSpecs());
    CapabilityBus.register(searchMethodSpecs());
    CapabilityBus.register(ruleMethodSpecs());
    CapabilityBus.register(aiMethodSpecs());
    CapabilityBus.register(readAloudMethodSpecs());
    CapabilityBus.register(exploreMethodSpecs());
    CapabilityBus.register(cacheMethodSpecs());
    CapabilityBus.register(bookMethodSpecs());
    CapabilityBus.register(knowledgeMethodSpecs());
    CapabilityBus.register(backupMethodSpecs());
    CapabilityBus.register(recordMethodSpecs());
    CapabilityBus.register(debugMethodSpecs());
    CapabilityBus.register(controlMethodSpecs());
    hilog.info(DOMAIN, TAG, 'registry installed: %{public}d methods', CapabilityBus.specs.length);
  }

  static count(): number {
    return CapabilityBus.specs.length;
  }

  static names(): string[] {
    const out: string[] = [];
    for (let i = 0; i < CapabilityBus.specs.length; i++) {
      out.push(CapabilityBus.specs[i].name);
    }
    return out;
  }

  /** bus.capabilities 的自省载荷：name / params / returns 三项即注册表原文 */
  static capabilities(): Array<Map<string, Object>> {
    const out: Array<Map<string, Object>> = [];
    for (let i = 0; i < CapabilityBus.specs.length; i++) {
      const spec: BusMethodSpec = CapabilityBus.specs[i];
      const row: Map<string, Object> = new Map<string, Object>();
      row.set('name', spec.name);
      row.set('params', spec.params);
      row.set('returns', spec.returns);
      out.push(row);
    }
    return out;
  }

  static has(name: string): boolean {
    return CapabilityBus.byName.has(name);
  }

  /** 分派：未注册 -> err 信封；handler 抛错 -> err 信封（arktsCode 原样带 BusinessError.code） */
  static invoke(name: string, params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const spec: BusMethodSpec | undefined = CapabilityBus.byName.get(name);
    if (spec === undefined) {
      err(BUS_UNKNOWN_METHOD_CODE, '未注册的能力：' + name, null);
      return;
    }
    try {
      spec.handler.invoke(params, ok, err);
    } catch (error) {
      const caught: Object = error as Object;
      err(arktsCodeOf(caught), errorMessageOf(caught), null);
    }
  }
}
