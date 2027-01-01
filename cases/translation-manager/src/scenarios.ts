// cases/translation-manager/src/scenarios.ts —— 14 场景重放（model 批 M-4，#651：TranslationManager + TranslationChapterState）。
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品真身（prepare.mjs 从 entry/src/main/ets/model/translation/** 复制）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { fakeFiles } from '../.tmp/tree/__replay__/CoreFileKit.ts';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');

async function load(abs: string) {
  return import(pathToFileURL(abs).href);
}

const STATE = await load(join(TREE, 'entry/src/main/ets/model/translation/TranslationChapterState.ts'));
const MANAGER = await load(join(TREE, 'entry/src/main/ets/model/translation/TranslationManager.ts'));
const TranslationChapterState = STATE.TranslationChapterState;
const TranslationChapterStatus = STATE.TranslationChapterStatus;
const TranslationManager = MANAGER.TranslationManager;

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) {
    if (item.scenario === name) box = item;
  }
  if (box === undefined) {
    box = { scenario: name, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: text });
}

function brief(s: any): string {
  return 'status=' + s.status + '|chunk=' + s.currentChunk + '/' + s.totalChunks +
    '|mixed=' + s.mixedContent + '|translated=' + s.translatedContent + '|err=' + s.errorMessage;
}

class FakeCacheGateway {
  private fileOf(book: any, chapter: any, lang: string): string {
    return 'fake://' + book.bookUrl + '/' + chapter.index + '/' + lang;
  }
  seed(book: any, chapter: any, lang: string, text: string): void {
    fakeFiles.set(this.fileOf(book, chapter, lang), text);
  }
  getCacheFile(book: any, chapter: any, lang: string): string {
    return this.fileOf(book, chapter, lang);
  }
  async deleteTranslation(book: any, chapter: any, lang: string): Promise<void> {
    fakeFiles.delete(this.fileOf(book, chapter, lang));
  }
}

class FakeSettingsGateway {
  lang: string = 'zh';
  get currentSettings(): { targetLanguage: string } {
    return { targetLanguage: this.lang };
  }
}

class FakeBookHelp {
  contentProvider: (book: any, chapter: any) => string | null = (): string | null => null;
  getContent(book: any, chapter: any): string | null {
    return this.contentProvider(book, chapter);
  }
}

type Script = (
  book: any, chapter: any,
  onProgress: (progress: { currentChunk: number; totalChunks: number; mixedContent: string | null }) => void,
  onStarted: () => void,
  onThinking: (thinking: boolean) => void,
) => string;

class FakeUseCase {
  script: Script = (): string => {
    throw new Error('stub: script 未设置');
  };
  async execute(book: any, chapter: any, onProgress: any, onStarted: any, onThinking: any): Promise<string> {
    return this.script(book, chapter, onProgress, onStarted, onThinking);
  }
}

class FakeCoroutine {
  asyncCalls: number = 0;
  private queue: (() => Promise<void>)[] = [];
  launch(task: () => Promise<void>): void {
    this.asyncCalls += 1;
    this.queue.push(task);
  }
  async drain(): Promise<number> {
    let ran: number = 0;
    while (this.queue.length > 0) {
      const next = this.queue.shift();
      if (next === undefined) break;
      await next();
      ran += 1;
    }
    return ran;
  }
  reset(): void {
    this.queue.length = 0;
    this.asyncCalls = 0;
  }
}

const cache = new FakeCacheGateway();
const settings = new FakeSettingsGateway();
const bookHelp = new FakeBookHelp();
const useCase = new FakeUseCase();
const coroutine = new FakeCoroutine();
TranslationManager.install({
  translationCacheGateway: cache,
  translateChapterUseCase: useCase,
  translationSettingsGateway: settings,
  bookHelp: bookHelp,
  coroutine: coroutine,
});

let startedCount: number = 0;
const book = (bookUrl: string): { bookUrl: string } => ({ bookUrl: bookUrl });
const chapter = (index: number): { index: number } => ({ index: index });
const book1 = book('book://one');
const c1 = chapter(1);

// s1 无缓存：exists=false、读不到内容
rec('s1_no_cache', 'has=' + TranslationManager.hasTranslatedCache(book1, c1));
rec('s1_no_cache', 'cached=' + TranslationManager.getCachedTranslation(book1, c1));

// s2 有缓存：exists=true、读出正文
cache.seed(book1, c1, 'zh', '已翻译正文');
rec('s2_has_cache', 'has=' + TranslationManager.hasTranslatedCache(book1, c1));
rec('s2_has_cache', 'cached=' + TranslationManager.getCachedTranslation(book1, c1));

// s3 原文不存在：startTranslation 返回 null，不排协程
const book2 = book('book://two');
const c2 = chapter(1);
bookHelp.contentProvider = (): string | null => null;
const r3 = TranslationManager.startTranslation(book2, c2, (): void => { startedCount += 1; });
rec('s3_no_content', 'flowIsNull=' + (r3 === null));
rec('s3_no_content', 'lookupNull=' + (TranslationManager.getChapterTaskStateFlow(book2.bookUrl, c2.index) === null));
rec('s3_no_content', 'asyncCalls=' + coroutine.asyncCalls);

// s4 缓存已存在：即使原文存在也不启动
bookHelp.contentProvider = (): string | null => '原文内容';
const r4 = TranslationManager.startTranslation(book1, c1, (): void => { startedCount += 1; });
rec('s4_cache_blocks_start', 'flowIsNull=' + (r4 === null) + '|asyncCalls=' + coroutine.asyncCalls);

// s5 正常启动：返回 Translating 的 flow，注册可查，排了 1 个协程
const book3 = book('book://three');
const c3 = chapter(1);
useCase.script = (_b: any, _c: any, _onProgress: any, onStarted: () => void): string => {
  onStarted();
  return '译好';
};
const flow5 = TranslationManager.startTranslation(book3, c3, (): void => { startedCount += 1; });
rec('s5_start_ok', 'null=' + (flow5 === null));
rec('s5_start_ok', 'state=' + brief(flow5.value));
rec('s5_start_ok', 'lookup=' + (TranslationManager.getChapterTaskStateFlow(book3.bookUrl, c3.index) !== null));
rec('s5_start_ok', 'asyncCalls=' + coroutine.asyncCalls + '|started=' + startedCount);

// s6 重复启动：返回同一个 flow 实例，不再排队
const flow6 = TranslationManager.startTranslation(book3, c3, (): void => { startedCount += 1; });
rec('s6_dedup', 'sameInstance=' + (flow6 === flow5) + '|asyncCalls=' + coroutine.asyncCalls);

// s7 onProgress 透传：回调期间 flow 已更新 chunk/mixed；drain 后状态终态
let inCallback: string = '';
useCase.script = (_b: any, _c: any, onProgress: any, onStarted: () => void): string => {
  onStarted();
  onProgress({ currentChunk: 2, totalChunks: 5, mixedContent: '混合正文' });
  inCallback = brief(TranslationManager.getChapterTaskStateFlow(book3.bookUrl, c3.index).value);
  return '完整译文';
};
rec('s7_progress', 'drained=' + (await coroutine.drain()));
rec('s7_progress', 'inCallback=' + inCallback);
rec('s7_progress', 'startedAfterDrain=' + startedCount);
rec('s7_progress', 'after=' + brief(flow5.value));
rec('s7_progress', 'lookupAfter=' + (TranslationManager.getChapterTaskStateFlow(book3.bookUrl, c3.index) === null));

// s8 onThinkingChanged：true→Thinking、false→Translating（状态 active 时）
const book4 = book('book://four');
const c4 = chapter(1);
const seen: string[] = [];
useCase.script = (_b: any, _c: any, _onProgress: any, _onStarted: any, onThinking: (thinking: boolean) => void): string => {
  onThinking(true);
  seen.push(brief(TranslationManager.getChapterTaskStateFlow(book4.bookUrl, c4.index).value));
  onThinking(false);
  seen.push(brief(TranslationManager.getChapterTaskStateFlow(book4.bookUrl, c4.index).value));
  return 'ok';
};
const flow8 = TranslationManager.startTranslation(book4, c4, (): void => { startedCount += 1; });
await coroutine.drain();
rec('s8_thinking', 'onTrue=' + seen[0]);
rec('s8_thinking', 'onFalse=' + seen[1]);
rec('s8_thinking', 'final=' + brief(flow8.value));

// s9 失败：Failed + 异常 message，key 被移除
const book5 = book('book://five');
const c5 = chapter(2);
useCase.script = (): string => {
  throw new Error('boom');
};
const flow9 = TranslationManager.startTranslation(book5, c5, (): void => { startedCount += 1; });
await coroutine.drain();
rec('s9_failure', 'state=' + brief(flow9.value));
rec('s9_failure', 'lookupAfter=' + (TranslationManager.getChapterTaskStateFlow(book5.bookUrl, c5.index) === null));

// s10 失败但 message 为空：回落默认文案
const book5b = book('book://five-b');
useCase.script = (): string => {
  throw new Error();
};
const flow10 = TranslationManager.startTranslation(book5b, chapter(1), (): void => { startedCount += 1; });
await coroutine.drain();
rec('s10_empty_message', 'state=' + brief(flow10.value));

// s11 deleteTranslationCache：删当前 targetLanguage 的缓存 + 清状态
const book6 = book('book://six');
const c6 = chapter(1);
cache.seed(book6, c6, 'zh', '旧译文');
rec('s11_delete_cache', 'before=' + TranslationManager.hasTranslatedCache(book6, c6));
await TranslationManager.deleteTranslationCache(book6, c6);
rec('s11_delete_cache', 'after=' + TranslationManager.hasTranslatedCache(book6, c6));

// s12 clearChapterState：清掉后 async 找不到 flow，直接 return（状态不变）
const book7 = book('book://seven');
const c7 = chapter(1);
useCase.script = (): string => 'x';
const flow12 = TranslationManager.startTranslation(book7, c7, (): void => { startedCount += 1; });
rec('s12_clear_state', 'before=' + (TranslationManager.getChapterTaskStateFlow(book7.bookUrl, c7.index) !== null));
TranslationManager.clearChapterState(book7.bookUrl, c7.index);
rec('s12_clear_state', 'after=' + (TranslationManager.getChapterTaskStateFlow(book7.bookUrl, c7.index) === null));
rec('s12_clear_state', 'drained=' + (await coroutine.drain()));
rec('s12_clear_state', 'stateUnchanged=' + brief(flow12.value));

// s13 clearAllChapterStates：两条在途任务一起清
const flowA = TranslationManager.startTranslation(book('book://a'), chapter(1), (): void => { startedCount += 1; });
const flowB = TranslationManager.startTranslation(book('book://b'), chapter(1), (): void => { startedCount += 1; });
rec('s13_clear_all', 'before=' + (TranslationManager.getChapterTaskStateFlow('book://a', 1) !== null) +
  '/' + (TranslationManager.getChapterTaskStateFlow('book://b', 1) !== null));
TranslationManager.clearAllChapterStates();
rec('s13_clear_all', 'after=' + (TranslationManager.getChapterTaskStateFlow('book://a', 1) !== null) +
  '/' + (TranslationManager.getChapterTaskStateFlow('book://b', 1) !== null));
rec('s13_clear_all', 'drained=' + (await coroutine.drain()) + '|totalAsync=' + coroutine.asyncCalls);

// s14 targetLanguage 透传：settings 改 en 后命中 en 缓存，改回 zh 就命中不到
settings.lang = 'en';
const book8 = book('book://eight');
const c8 = chapter(1);
cache.seed(book8, c8, 'en', 'english text');
rec('s14_target_language', 'enHas=' + TranslationManager.hasTranslatedCache(book8, c8));
rec('s14_target_language', 'enCached=' + TranslationManager.getCachedTranslation(book8, c8));
settings.lang = 'zh';
rec('s14_target_language', 'zhHas=' + TranslationManager.hasTranslatedCache(book8, c8));

const target = join(REPO, 'out', 'case', 'translation-manager', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({
  ok: true,
  scenarios: scenarios.length,
  pages: scenarios.reduce((n: number, s: Scenario): number => n + s.pages.length, 0),
  target,
}) + '\n');
