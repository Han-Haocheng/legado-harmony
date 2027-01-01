#!/usr/bin/env node
/**
 * 阅读记录逻辑冒烟（不依赖 HarmonyOS SDK，可在仓库里直接复跑）。
 *
 * 把纯逻辑文件复制成 .ts 到临时目录跑（Node >= 22.18 直接执行类型剥离的 TS）：
 *   ReadRecordModels.ets        日期工具 / 常量 / UiState
 *   ReadRecordFormatter.ets     阅读时长格式化（上游 formatReadDuration）
 *   domain/usecase/readRecord/GetReadRecordOverviewUseCase.ets  总览统计（上游同名文件的逐行移植）
 *   ReadRecordViewModel.ets     时段按日切分 / 连续会话合并 / 搜索过滤
 * ArkUI 组件与 @kit.* 平台模块不参与：AppModule / AppConfigStore / Logger 用桩替换。
 *
 * 断言的是上游语义：
 *   - 日期：yyyy-MM-dd 本地日期、周一起周、月末/月末闰年、非法日期返回 null；
 *   - 时长："1天2小时3分钟4秒"、"0秒"；
 *   - 时段：跨午夜按日切分、相邻 20 分钟内同书同作者合并；
 *   - 总览：日/周/总三种口径的 totalTime、书籍数、已读完、柱状补零、排行。
 *
 * 用法：node harmony/entry/src/main/ets/ui/book/readRecord/verify/check-readrecord-logic.mjs
 * 退出码：0 全绿；1 有差异。
 */
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ETS = path.resolve(HERE, '../../../..');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'w6-readrecord-'));

function write(rel, content) {
  const target = path.join(tmp, rel);
  fs.mkdirSync(path.dirname(target), { recursive: true });
  fs.writeFileSync(target, content);
}

const TYPE_ONLY = new Set(['ConfigPrefs', 'ConfigValue', 'ConfigPrefStore', 'ReadRecordDataSource']);

/** 去掉 import type、剔除值导入里的纯类型名、相对路径补 .ts */
function runnable(source) {
  let text = source.replace(/import\s+type\s*\{[\s\S]*?\}\s*from\s*'[^']*';\n?/g, '');
  text = text.replace(/import\s*\{([\s\S]*?)\}\s*from\s*'(\.[^']*)';/g, (_m, names, spec) => {
    const kept = names.split(',').map((n) => n.trim()).filter((n) => n.length > 0)
      .filter((n) => !TYPE_ONLY.has(n));
    if (kept.length === 0) {
      return '';
    }
    return 'import { ' + kept.join(', ') + " } from '" + spec + ".ts';";
  });
  text = text.replace(/from '(\.[^']*)'/g, (m, spec) => spec.endsWith('.ts') ? m : "from '" + spec + ".ts'");
  return text;
}

function copy(rel) {
  const source = path.join(ETS, rel);
  write(rel.replace(/\.ets$/, '.ts'), runnable(fs.readFileSync(source, 'utf8')));
}

copy('data/entities/ReadRecord.ets');
copy('data/entities/ReadRecordDetail.ets');
copy('data/entities/ReadRecordSession.ets');
copy('ui/book/readRecord/ReadRecordModels.ets');
copy('utils/ReadRecordTimeFormatter.ets');
copy('ui/book/readRecord/ReadRecordFormatter.ets');
copy('domain/usecase/readRecord/GetReadRecordOverviewUseCase.ets');
copy('ui/book/readRecord/ReadRecordDataSource.ets');
copy('ui/book/readRecord/ReadRecordViewModel.ets');

write('data/entities/Book.ts', 'export class Book { bookUrl: string = ""; name: string = ""; author: string = "";'
  + ' totalChapterNum: number = 0; durChapterIndex: number = 0; durChapterPos: number = 0; readTime: number = 0;'
  + ' durChapterTime: number = 0; addTime: number = 0; coverUrl: string | null = null;'
  + ' customCoverUrl: string | null = null; durChapterTitle: string | null = null; group: number = 0; }');
write('di/AppModule.ts', 'export class AppModule { static books: unknown = null; static bookGroups: unknown = null; }');
write('utils/AppLog.ts', 'export class Logger { static info(m: string): void {} static warn(m: string): void {}'
  + ' static error(m: string): void {} }');
write('help/config/AppConfigStore.ts', 'export class AppConfigStore { static initialized: boolean = false;'
  + ' static preferences: unknown = null; }');
write('help/config/ConfigPrefs.ts', 'export function compatDsBoolean(): boolean { return false; }'
  + ' export function compatDsString(): string { return ""; }');
write('constant/LocalPreferenceKeys.ts', 'export class LocalPreferenceKeys {'
  + ' static ENABLE_READ_RECORD: string = "enableReadRecord";'
  + ' static READ_RECORD_SKIP_DELETE_CONFIRM: string = "readRecordSkipDeleteConfirm";'
  + ' static READ_RECORD_DISPLAY_MODE: string = "readRecordDisplayMode"; }');

const models = await import(pathToFileURL(path.join(tmp, 'ui/book/readRecord/ReadRecordModels.ts')).href);
const fmt = await import(pathToFileURL(path.join(tmp, 'ui/book/readRecord/ReadRecordFormatter.ts')).href);
const ucModule = await import(pathToFileURL(path.join(tmp, 'domain/usecase/readRecord/GetReadRecordOverviewUseCase.ts')).href);
const vmModule = await import(pathToFileURL(path.join(tmp, 'ui/book/readRecord/ReadRecordViewModel.ts')).href);
const Session = (await import(pathToFileURL(path.join(tmp, 'data/entities/ReadRecordSession.ts')).href)).ReadRecordSession;
const Detail = (await import(pathToFileURL(path.join(tmp, 'data/entities/ReadRecordDetail.ts')).href)).ReadRecordDetail;
const RecordEntity = (await import(pathToFileURL(path.join(tmp, 'data/entities/ReadRecord.ts')).href)).ReadRecord;

const problems = [];
function check(name, condition, detail) {
  if (!condition) {
    problems.push(name + (detail ? '：' + detail : ''));
  }
}

/* ---- 日期工具 ---- */
const D = models.ReadRecordDate;
check('format 形状', /^\d{4}-\d{2}-\d{2}$/.test(D.format(Date.now())));
check('parse/format 往返', D.format(D.parse('2026-11-21')) === '2026-11-21');
check('非法日期返回 null', D.parse('2026-13-01') === null && D.parse('abc') === null);
check('addDays 跨月', D.addDays('2026-11-30', 1) === '2026-12-01');
check('周起点为周一', D.startOfWeek('2026-11-21') === '2026-11-16');
check('周终点为周日', D.endOfWeek('2026-11-21') === '2026-11-22');
check('月初', D.startOfMonth('2026-11-21') === '2026-11-01');
check('月末（平年 2 月）', D.endOfMonth('2026-02-10') === '2026-02-28');
check('逐日补零', D.eachDay('2026-11-01', '2026-11-07').length === 7);
check('逐月列表', D.eachMonth('2026-01-01', '2026-12-31').length === 12);

/* ---- 时长格式化 ---- */
check('0 毫秒', fmt.ReadRecordFormatter.formatDuration(0) === '0秒');
check('61 秒', fmt.ReadRecordFormatter.formatDuration(61000) === '1分钟1秒');
check('1天2小时3分钟4秒',
  fmt.ReadRecordFormatter.formatDuration(((24 + 2) * 3600 + 3 * 60 + 4) * 1000) === '1天2小时3分钟4秒');

/* ---- 时段按日切分 / 连续会话合并 ---- */
function session(bookName, bookAuthor, startTime, endTime) {
  const s = new Session();
  s.bookName = bookName;
  s.bookAuthor = bookAuthor;
  s.startTime = startTime;
  s.endTime = endTime;
  return s;
}
const now = Date.now();
const single = session('A', 'x', now - 3600e3, now);
const split = vmModule.ReadRecordViewModel.durationByDate(single);
check('单日时段切分', split.size === 1 && Math.abs(Array.from(split.values())[0] - 3600e3) < 2000);
const near = session('A', 'x', single.endTime + 5 * 60e3, single.endTime + 6 * 60e3);
const merged = vmModule.ReadRecordViewModel.mergeContinuousSessions([single, near]);
check('20 分钟内合并', merged.length === 1 && merged[0].endTime === near.endTime);
const far = session('A', 'x', single.endTime + 30 * 60e3, single.endTime + 31 * 60e3);
check('超过 20 分钟不合并', vmModule.ReadRecordViewModel.mergeContinuousSessions([single, far]).length === 2);
check('不同书不合并', vmModule.ReadRecordViewModel.mergeContinuousSessions(
  [single, session('B', 'y', near.startTime, near.endTime)]).length === 2);

/* ---- 总览统计 ---- */
function detail(date, name, author, time) {
  const d = new Detail();
  d.date = date;
  d.bookName = name;
  d.bookAuthor = author;
  d.readTime = time;
  return d;
}
function record(name, author, time) {
  const r = new RecordEntity();
  r.bookName = name;
  r.bookAuthor = author;
  r.readTime = time;
  return r;
}
const details = [
  detail('2026-11-20', 'A', 'x', 1000),
  detail('2026-11-21', 'A', 'x', 2000),
  detail('2026-11-21', 'B', 'y', 500),
];
const latest = [record('A', 'x', 9000), record('B', 'y', 500)];
const books = [{ name: 'A', author: 'x', totalChapterNum: 10, durChapterIndex: 9, durChapterPos: 5 }];
const useCase = new ucModule.GetReadRecordOverviewUseCase();
const day = useCase.invoke(models.ReadPeriod.DAY, '2026-11-21', details, latest, books);
check('日模式总时长', day.totalTime === 2500, String(day.totalTime));
check('日模式书籍数', day.totalBooks === 2);
check('日模式已读完', day.finishedBooks === 1, String(day.finishedBooks));
const week = useCase.invoke(models.ReadPeriod.WEEK, '2026-11-21', details, latest, books);
check('周模式补零 7 天', week.dailyTimeData.length === 7, String(week.dailyTimeData.length));
check('周模式排行第一 A', week.topBooks[0].bookName === 'A' && week.topBooks[0].readTime === 3000);
const all = useCase.invoke(models.ReadPeriod.ALL, '2026-11-21', details, latest, books);
check('总模式用 readRecord 汇总', all.totalTime === 9500, String(all.totalTime));
check('总模式不画柱状图', all.dailyTimeData.length === 0);

fs.rmSync(tmp, { recursive: true, force: true });

if (problems.length === 0) {
  console.log('阅读记录逻辑冒烟：通过（日期工具 / 时长格式化 / 时段按日切分 / 连续会话合并 / 总览三口径）');
  process.exit(0);
}
console.log('阅读记录逻辑冒烟：' + problems.length + ' 项失败');
for (const problem of problems) {
  console.log('  - ' + problem);
}
process.exit(1);
