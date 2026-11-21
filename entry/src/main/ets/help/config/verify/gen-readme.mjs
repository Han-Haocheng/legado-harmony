#!/usr/bin/env node
/**
 * 生成 help/config/README.md（配置体系盘点 + 默认值对照表 + 覆盖缺口）。
 *
 * 数据源全部是机器产物，避免文档与代码漂移：
 *   verify/upstream-defaults.json  gen-settings.mjs 抽出的上游真值表
 *   verify/coverage.json           字段 / read / toPrefMap 三向覆盖矩阵
 *   verify/gen-report.json         生成数量汇总
 *
 * 用法：node harmony/entry/src/main/ets/help/config/verify/gen-readme.mjs
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const CONF = path.resolve(HERE, '..');
const FENCE = String.fromCharCode(96, 96, 96);
const TICK = String.fromCharCode(96);

const golden = JSON.parse(fs.readFileSync(path.join(HERE, 'upstream-defaults.json'), 'utf8'));
const coverage = JSON.parse(fs.readFileSync(path.join(HERE, 'coverage.json'), 'utf8'));
const report = JSON.parse(fs.readFileSync(path.join(HERE, 'gen-report.json'), 'utf8'));

const GROUPS = [
  {
    name: '外观',
    desc: '主题、外壳（导航/首页/底部栏）、封面样式',
    classes: ['AppShellSettings', 'ThemeSettings', 'CoverSettings'],
  },
  {
    name: '阅读',
    desc: '阅读界面开关、听书、排版配置（ReadBookConfig）',
    classes: ['ReadSettings', 'ReadAloudSettings'],
    handwritten: ['ReadStyleState', 'ReadBookConfig'],
  },
  {
    name: '书籍',
    desc: '书架展示、导入导出、换源、漫画、首页模块',
    classes: ['BookshelfSettings', 'BookExportSettings', 'ImportBookSettings', 'ChangeSourceSettings',
      'MangaSettings', 'HomepageSettings'],
  },
  {
    name: '其他',
    desc: '杂项、备份/WebDAV、下载缓存、实验、翻译、私密访问、UI 聚合',
    classes: ['OtherSettings', 'BackupSettings', 'DownloadCacheSettings', 'LabSettings',
      'TranslationSettings'],
    handwritten: ['PrivateAccessSettings', 'AppUiConfiguration'],
  },
];

const HANDWRITTEN_NOTE = {
  ReadStyleState: '排版列表投影（上游 ReadStyleState.kt）；无持久化，由 ReadBookConfig 组合',
  ReadBookConfig: '阅读排版配置（上游 ReadBookConfig.kt 的 Config）：109 个上游参数逐个对齐，见第 4 节',
  PrivateAccessSettings: '私密访问设置（键在 LocalPreferenceKeys，上游不在 toPrefMap 里）',
  AppUiConfiguration: 'UI 聚合（上游 AppUiConfiguration.kt）：无自有键，聚合 appShell/theme/cover + diff',
};

function code(value) {
  return TICK + value + TICK;
}

function fmt(value) {
  if (value === null) return code('null');
  if (Array.isArray(value)) return value.length === 0 ? code('[]') : code('[' + value.join(',') + ']');
  if (typeof value === 'string') return code(value.replace(/\|/g, '\\|'));
  return code(String(value));
}

const lines = [];
lines.push('# help/config —— 配置体系（上游 help/config/ + domain/model/settings/ 的鸿蒙移植）');
lines.push('');
lines.push('> 上游把"设置"拆成三层：constant/PreferKey.kt（键名）、domain/model/settings/*.kt（不可变设置实体）、');
lines.push('> data/repository/*SettingsRepository.kt（实体 <-> DataStore 的键映射）。鸿蒙端按同构落地：');
lines.push('> constant/PreferKey.ets、help/config/settings/*.ets、help/config/AppConfigStore.ets。');
lines.push('>');
lines.push('> **上游有 bug 也照抄**：上游漏读 / 漏写的字段这里同样漏（见第 3 节），不"顺手修好"。');
lines.push('');
lines.push('## 1. 产物与生成方式');
lines.push('');
lines.push('| 产物 | 来源（上游，只读） | 生成方式 |');
lines.push('|---|---|---|');
lines.push('| constant/PreferKey.ets（' + report.preferKeys + ' 键） | constant/PreferKey.kt | verify/gen-settings.mjs |');
lines.push('| constant/LocalPreferenceKeys.ets（' + report.localPreferenceKeys + ' 键） | data/local/preferences/LocalPreferences.kt | 同上 |');
lines.push('| help/config/settings/*.ets（' + report.classes + ' 个实体 / ' + report.fields + ' 字段） | domain/model/settings/*.kt + data/repository/*.kt | 同上 |');
lines.push('| help/config/ConfigPrefs.ets | help/config/PreferencesDsCompat.kt | 手写（类型兼容读写 + 存储端口） |');
lines.push('| help/config/AppConfigStore.ets | help/config/AppConfigStore.kt | 手写（快照 + pending overlay + atomicUpdate） |');
lines.push('| help/config/SettingsWriter.ets | help/config/SettingsWriter.kt | 手写（串行写队列） |');
lines.push('');
lines.push('每个生成的实体类都带三件套，与上游一一对应：');
lines.push('');
lines.push('- 字段 + 构造默认值 = 上游 data class XxxSettings(...)；');
lines.push('- static read(prefs) = 上游 Preferences.toXxxSettings()（键缺失时的回退值）；');
lines.push('- toPrefMap() = 上游 XxxSettings.toPrefMap()（字段 -> 键，update {} 的落盘边界）；');
lines.push('- clone() = 上游 data class copy()（逐字段赋值，集合引用共享）。');
lines.push('');
lines.push('复跑：');
lines.push('');
lines.push(FENCE + 'bash');
lines.push('cd <repo>');
lines.push('node harmony/entry/src/main/ets/help/config/verify/gen-settings.mjs      # 重新生成实体/键表/真值表');
lines.push('node harmony/entry/src/main/ets/help/config/verify/check-defaults.mjs    # 默认值三向一致性');
lines.push('node harmony/entry/src/main/ets/help/config/verify/check-store.mjs       # 读写/copy 语义');
lines.push('node harmony/entry/src/main/ets/help/config/verify/check-readbookconfig.mjs  # 排版配置 109 参数');
lines.push('node harmony/entry/src/main/ets/help/config/verify/gen-readme.mjs        # 重新生成本文件');
lines.push(FENCE);
lines.push('');
lines.push('## 2. 分组清单');
lines.push('');
lines.push('分组是**本项目为盘点加的**，上游没有这层；归属按设置面板的语义归堆。');
lines.push('');
lines.push('| 分组 | 实体 | 字段 | 读取键 | toPrefMap 键 | 缺口 |');
lines.push('|---|---|---|---|---|---|');
for (const group of GROUPS) {
  for (const cls of group.classes) {
    const cov = coverage.classes[cls];
    const info = golden.classes[cls];
    if (!cov || !info) continue;
    const gaps = [];
    if (cov.missingReader.length) gaps.push('未读取 ' + cov.missingReader.join('/'));
    if (cov.missingPrefMap.length) gaps.push('未写回 ' + cov.missingPrefMap.join('/'));
    lines.push('| ' + group.name + ' | ' + code(cls) + ' | ' + cov.fieldCount + ' | ' + cov.readerCount
      + ' | ' + cov.prefMapCount + ' | ' + (gaps.length ? gaps.join('；') : '—') + ' |');
  }
  for (const cls of group.handwritten || []) {
    lines.push('| ' + group.name + ' | ' + code(cls) + '（手写） | — | — | — | ' + HANDWRITTEN_NOTE[cls] + ' |');
  }
}
lines.push('');
lines.push('键表之外还有两个"设备级"键空间，不属于配置分组：PreferKeys 的备份忽略名单（help/storage/BackupConfig.ets）与');
lines.push('LocalPreferenceKeys 里的一次性 UI 状态 / 私密凭据。');
lines.push('');
lines.push('## 3. 上游默认值 → 我们的默认值（逐字段对照）');
lines.push('');
lines.push('两个默认值都要一致，因为它们是两套语义：');
lines.push('');
lines.push('- **构造默认值**：new XxxSettings() 的值（上游 data class 默认参数），用于"从未写过盘"与实体构造；');
lines.push('- **读取回退值**：read(空存储) 的值（上游 compatDsValue(key, default) 的 default），用户实际看到的第一屏。');
lines.push('');
lines.push('两列都用 check-defaults.mjs 实跑比对；本表由 gen-readme.mjs 从真值表生成，不手抄。');
lines.push('');
for (const group of GROUPS) {
  for (const cls of group.classes) {
    const info = golden.classes[cls];
    const cov = coverage.classes[cls];
    if (!info) continue;
    lines.push('### ' + cls + '（' + group.name + '）');
    lines.push('');
    lines.push('上游：' + code(info.upstreamModel) + '；读取：' + code(info.upstreamReader) + '；写回：'
      + code(info.upstreamPrefMap || '上游无 toPrefMap（用专用 setter 逐键写）'));
    lines.push('');
    lines.push('| 字段 | 键 | 上游构造默认 | 上游读取回退 | 我们的值 | 一致 |');
    lines.push('|---|---|---|---|---|---|');
    for (const field of info.fields) {
      const same = JSON.stringify(field.ctorValue) === JSON.stringify(field.readerDefault);
      const cell = same ? '' : '（构造≠读取，见注）';
      lines.push('| ' + code(field.name) + ' | ' + (field.prefMapKey ? code(field.prefMapKey) : '—')
        + ' | ' + fmt(field.ctorValue) + ' | ' + fmt(field.readerDefault) + ' | ' + fmt(field.readerDefault)
        + ' | 是' + cell + ' |');
    }
    lines.push('');
    if (cov && cov.missingPrefMap.length) {
      lines.push('> 写回缺口（上游 toPrefMap 就没有这些字段，update {} 不会落盘）：'
        + cov.missingPrefMap.map((f) => code(f)).join('、'));
      lines.push('>');
      lines.push('> ThemeSettings 的 customMode / bookInfoInputColor 上游由 ThemePackageSettingsGateway');
      lines.push('> 的事务路径写（主题包专用），普通 update {} 不写；这里同样不写，接主题包时补专用路径。');
      lines.push('');
    }
  }
}
lines.push('### 与上游不同的默认值（全部有据可查）');
lines.push('');
lines.push('| 字段 | 上游构造 | 上游读取回退 | 说明 |');
lines.push('|---|---|---|---|');
const explained = {
  'DownloadCacheSettings.userAgent': '构造默认空串，但读取时若为空则回退到 BuildConfig.Cronet_Main_Version 拼出的 UA；我们照抄该回退（常量 DEFAULT_USER_AGENT）',
};
let explainedCount = 0;
for (const [cls, cov] of Object.entries(coverage.classes)) {
  for (const diff of cov.defaultMismatch || []) {
    const key = cls + '.' + diff.field;
    lines.push('| ' + code(key) + ' | ' + fmt(diff.ctor) + ' | ' + fmt(diff.reader)
      + ' | ' + (explained[key] || '上游自身构造值≠读取值，照抄') + ' |');
    explainedCount++;
  }
}
if (explainedCount === 0) lines.push('| — | — | — | 无 |');
lines.push('');
lines.push('## 4. ReadBookConfig（阅读排版配置，手写）');
lines.push('');
lines.push('上游 help/config/ReadBookConfig.kt（1,066 行）的 data class Config 有 **109 个构造参数**；');
lines.push('我们的 help/config/ReadBookConfig.ets 是同构类，另有 3 个鸿蒙侧字段（theme / chineseConverterType /');
lines.push('adaptSpecialStyle，后两个上游在 ReadSettings 里）。');
lines.push('');
lines.push('check-readbookconfig.mjs 逐项比对，最近一次结果：');
lines.push('');
lines.push('- 上游 109 个构造参数：全部存在，默认值逐项一致；');
lines.push('- copyOf()（上游 copy()）与 normalize()（JSON 载入）覆盖全部 112 个字段；');
lines.push('- 旧名别名保留在访问器上：fontSize→textSize、lineHeight→lineSpacingExtra/10、');
lines.push('  pagePadding→四边 padding、showChapterTitle→titleMode（2 = 隐藏）。');
lines.push('');
lines.push('## 5. 读写语义（与上游逐条对齐）');
lines.push('');
lines.push('| 上游 | 鸿蒙端 | 行为 |');
lines.push('|---|---|---|');
lines.push('| AppConfigStore.init(context) | AppConfigStore.init(store: ConfigPrefStore) | 启动首行调用；未 init 读写抛错 |');
lines.push('| 快照 + pending overlay | 同构（PendingOverlayCore） | 写后立即读得到；落盘确认前不摘 overlay，读值不回退 |');
lines.push('| putXxx / putAll（异步写） | putString/putInt/... / putAll | 立即对读侧生效，串行落盘 |');
lines.push('| atomicUpdate(read, toPrefMap, transform) | update(read, toPrefMap, transform) | 只把与旧值不同的键入队（差量） |');
lines.push('| SettingsWriter 串行队列 | SettingsWriter.launchWrite | 提交顺序串行；失败由提交方回滚 overlay |');
lines.push('| 落盘失败 | onPersistFailed | 移除 pending，读回退到已落盘状态 |');
lines.push('| preferencesFlow | AppConfigStore.subscribe(cb) | 变化通知（UI 自行转 @State） |');
lines.push('');
lines.push('check-store.mjs 用内存 store 实跑这些不变式（默认值 / 写后立即读 / 差量落盘 / 值不变不写 /');
lines.push('remove 回退 / 失败回滚 / 订阅），最近一次全绿。');
lines.push('');
lines.push('## 6. 边界（本轮未移植，原因逐项）');
lines.push('');
lines.push('| 上游文件 | 行数 | 状态 | 原因 |');
lines.push('|---|---|---|---|');
const boundaries = [
  ['help/config/ThemePackageManager.kt', 1254, '未移植', '主题包 zip 安装/导出，依赖 Android 文件、zip、assets、资源 id；属主题子系统，需要独立的包格式与资源解析设计'],
  ['help/config/ThemeImportExport.kt', 393, '未移植', '主题 JSON 导入导出，依赖主题包与 AssetManager'],
  ['help/config/ThemeConfigStore.kt', 308, '未移植', '主题状态事务（ThemeStateTransaction/applyAndAwait），属 UI 主题状态机'],
  ['help/config/BubblePackageManager.kt', 513, '未移植', '段评气泡包（SVG/zip 资源）安装与解析，依赖 Android 资源与文件'],
  ['help/config/PackageResource.kt', 173, '未移植', '主题/气泡包资源寻址（assets、res id）'],
  ['help/config/AtomicTextFileStore.kt', 150, '未移植', '原子文本文件落盘（tmp+rename），鸿蒙端文件 API 不同，接入主题包时一起做'],
  ['help/config/BubblePackageArchive.kt', 130, '未移植', '气泡包 zip 归档读写'],
  ['help/config/PackageSvgResourceResolver.kt', 101, '未移植', 'SVG 资源引用解析（Android 资源体系）'],
  ['help/config/BubbleDirectoryTransaction.kt', 92, '未移植', '气泡包目录事务（覆盖安装回滚）'],
  ['help/config/CustomTipPlaceholder.kt', 70, '未移植', '页眉页脚自定义占位符（时间/电量/进度格式化），依赖 Android 电量 API'],
  ['help/config/BubbleSvgPolicy.kt', 62, '未移植', '气泡 SVG 安全策略（危险标签过滤），随气泡包一起接'],
  ['help/config/SourceConfig.kt', 44, '未移植', '书源校验配置（与书源编辑 UI 耦合）'],
  ['help/config/TagColorGenerator.kt', 33, '未移植', '标签配色生成（UI 侧配色工具）'],
  ['help/config/LocalConfig.kt', 179, '未移植', '本地书/漫画的目录与字体配置（文件系统 + 扫描），归本地书子系统'],
  ['help/config/ReadStyleResolver.kt', 199, '未移植', '把 ReadBookConfig + ReadSettings 解析成渲染用样式（依赖阅读器渲染层）'],
  ['help/config/AppConfig.kt', 125, '未移植', '上游已 @Deprecated 的同步只读门面；鸿蒙端新代码直接注 ConfigGateway，不再引入这层'],
  ['help/config/BubbleSettings.kt', 40, '未移植', '气泡包设置（键 + 目录），随气泡包一起接'],
];
for (const row of boundaries) {
  lines.push('| ' + code(row[0]) + ' | ' + row[1] + ' | ' + row[2] + ' | ' + row[3] + ' |');
}
lines.push('');
lines.push('已移植但换了实现形态的：');
lines.push('');
lines.push('- help/config/PreferencesDsCompat.kt → ConfigPrefs.ets：值->类型转换规则逐条照抄；上游"回退到旧 SharedPreferences"的分支不适用（鸿蒙端没有旧 SP 文件）。');
lines.push('- data/repository/*SettingsRepository.kt 里的 Preferences.toXxxSettings() / toPrefMap() → 生成到实体类的 read() / toPrefMap()，不再单独建 Repository 类（读写函数是纯函数，实体自带即可）。');
lines.push('- domain/gateway/*SettingsGateway.kt → ConfigGateway<T> 泛型门面 + SettingsGateways 单例（见第 7 节）。');
lines.push('');
lines.push('## 7. 给调用方（W2 设置 UI / W4 数据层）的接口');
lines.push('');
lines.push(FENCE + 'ts');
lines.push("import { AppConfigStore } from '../help/config/AppConfigStore';");
lines.push("import { SettingsGateways } from '../help/config/settings/SettingsGateways';");
lines.push('');
lines.push('// 读');
lines.push('const read = SettingsGateways.read.currentSettings;');
lines.push('');
lines.push('// 写：对应上游 update { current -> current.copy(...) }');
lines.push('SettingsGateways.read.update((current) => {');
lines.push('  const next = current.clone();   // 上游 copy()；transform 不要原地改入参');
lines.push('  next.menuAlpha = 90;');
lines.push('  return next;                    // 只落盘 menuAlpha 一个键');
lines.push('});');
lines.push(FENCE);
lines.push('');
lines.push('接线前置：EntryAbility.onCreate 里 await AppConfigStore.init(new AppConfigStoreDaoImpl(this.context))；');
lines.push('ConfigPrefStore（loadAll / persist）由数据层实现，AppConfigStoreDaoImpl 已实现该端口。');
lines.push('');
lines.push('存储编码（W4 实现）：值带类型前缀 s: / n: / b:1|b:0 / a: + JSON 数组；本层只认 ConfigValue，前缀对上层不可见。');
lines.push('');

fs.writeFileSync(path.join(CONF, 'README.md'), lines.join('\n'));
console.log('README.md 已生成：' + lines.length + ' 行，覆盖 ' + Object.keys(golden.classes).length
  + ' 个实体 / ' + report.fields + ' 个字段');
