// cases/misc-m1-constants/src/scenarios.ts —— 其余逻辑根批 M-1（#709）重放：
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的 5 个产品常量表 .ets 真身（转 .ts）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree/entry/src/main/ets/constant');

async function load(name: string): Promise<any> {
  return await import(pathToFileURL(join(TREE, name + '.ts')).href);
}

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) if (item.scenario === name) box = item;
  if (box === undefined) {
    box = { scenario: name, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: text });
}

async function main(): Promise<void> {
  {
    const M = await load('EventBus');
    const C = M.EventBus;
    const s = 's01_eventbus';
    rec(s, 'MEDIA_BUTTON=' + C.MEDIA_BUTTON);
    rec(s, 'UP_BOOKSHELF=' + C.UP_BOOKSHELF);
    rec(s, 'BOOKSHELF_REFRESH=' + C.BOOKSHELF_REFRESH);
    rec(s, 'ALOUD_STATE=' + C.ALOUD_STATE);
    rec(s, 'TTS_PROGRESS=' + C.TTS_PROGRESS);
    rec(s, 'AUDIO_DS=' + C.AUDIO_DS);
    rec(s, 'READ_ALOUD_DS=' + C.READ_ALOUD_DS);
    rec(s, 'BATTERY_CHANGED=' + C.BATTERY_CHANGED);
    rec(s, 'TIME_CHANGED=' + C.TIME_CHANGED);
    rec(s, 'AUDIO_SUB_TITLE=' + C.AUDIO_SUB_TITLE);
    rec(s, 'AUDIO_STATE=' + C.AUDIO_STATE);
    rec(s, 'AUDIO_PROGRESS=' + C.AUDIO_PROGRESS);
    rec(s, 'AUDIO_BUFFER_PROGRESS=' + C.AUDIO_BUFFER_PROGRESS);
    rec(s, 'AUDIO_SIZE=' + C.AUDIO_SIZE);
    rec(s, 'AUDIO_SPEED=' + C.AUDIO_SPEED);
    rec(s, 'NOTIFY_MAIN=' + C.NOTIFY_MAIN);
    rec(s, 'WEB_SERVICE=' + C.WEB_SERVICE);
    rec(s, 'UP_DOWNLOAD=' + C.UP_DOWNLOAD);
    rec(s, 'UP_DOWNLOAD_STATE=' + C.UP_DOWNLOAD_STATE);
    rec(s, 'SAVE_CONTENT=' + C.SAVE_CONTENT);
    rec(s, 'CHECK_SOURCE=' + C.CHECK_SOURCE);
    rec(s, 'CHECK_SOURCE_DONE=' + C.CHECK_SOURCE_DONE);
    rec(s, 'TIP_COLOR=' + C.TIP_COLOR);
    rec(s, 'SOURCE_CHANGED=' + C.SOURCE_CHANGED);
    rec(s, 'SEARCH_RESULT=' + C.SEARCH_RESULT);
    rec(s, 'UPDATE_READ_ACTION_BAR=' + C.UPDATE_READ_ACTION_BAR);
    rec(s, 'UP_SEEK_BAR=' + C.UP_SEEK_BAR);
    rec(s, 'READ_ALOUD_PLAY=' + C.READ_ALOUD_PLAY);
    rec(s, 'EXPORT_BOOK=' + C.EXPORT_BOOK);
    rec(s, 'UP_MANGA_CONFIG=' + C.UP_MANGA_CONFIG);
    rec(s, 'PLAY_MODE_CHANGED=' + C.PLAY_MODE_CHANGED);
    rec(s, 'REFRESH_BOOK_INFO=' + C.REFRESH_BOOK_INFO);
    rec(s, 'REFRESH_BOOK_TOC=' + C.REFRESH_BOOK_TOC);
    rec(s, 'REFRESH_BOOK_CONTENT=' + C.REFRESH_BOOK_CONTENT);
    rec(s, 'UP_TOC=' + C.UP_TOC);
    rec(s, 'UP_ALL_BOOK_TOC=' + C.UP_ALL_BOOK_TOC);
    rec(s, 'LOCAL_NETWORK_PERMISSION_REQUIRED=' + C.LOCAL_NETWORK_PERMISSION_REQUIRED);
  }
  {
    const M = await load('IntentAction');
    const C = M.IntentAction;
    const s = 's02_intent_action';
    rec(s, 'start=' + C.start);
    rec(s, 'play=' + C.play);
    rec(s, 'playNew=' + C.playNew);
    rec(s, 'stop=' + C.stop);
    rec(s, 'resume=' + C.resume);
    rec(s, 'continueDownload=' + C.continueDownload);
    rec(s, 'pause=' + C.pause);
    rec(s, 'addTimer=' + C.addTimer);
    rec(s, 'setTimer=' + C.setTimer);
    rec(s, 'setTimerChapters=' + C.setTimerChapters);
    rec(s, 'prevParagraph=' + C.prevParagraph);
    rec(s, 'nextParagraph=' + C.nextParagraph);
    rec(s, 'upTtsSpeechRate=' + C.upTtsSpeechRate);
    rec(s, 'syncReadAloudLayout=' + C.syncReadAloudLayout);
    rec(s, 'refreshReadAloudCast=' + C.refreshReadAloudCast);
    rec(s, 'upTtsProgress=' + C.upTtsProgress);
    rec(s, 'adjustProgress=' + C.adjustProgress);
    rec(s, 'adjustSpeed=' + C.adjustSpeed);
    rec(s, 'adjustGain=' + C.adjustGain);
    rec(s, 'prev=' + C.prev);
    rec(s, 'next=' + C.next);
    rec(s, 'moveTo=' + C.moveTo);
    rec(s, 'init=' + C.init);
    rec(s, 'remove=' + C.remove);
    rec(s, 'stopPlay=' + C.stopPlay);
    rec(s, 'downloadReadAloudAudio=' + C.downloadReadAloudAudio);
    rec(s, 'cancelDownloadReadAloudAudio=' + C.cancelDownloadReadAloudAudio);
    rec(s, 'toggleVideoFloating=' + C.toggleVideoFloating);
  }
  {
    const M = await load('NotificationId');
    const C = M.NotificationId;
    const s = 's03_notification_id';
    rec(s, 'ReadAloudService=' + C.ReadAloudService);
    rec(s, 'AudioPlayService=' + C.AudioPlayService);
    rec(s, 'CacheBookService=' + C.CacheBookService);
    rec(s, 'ExportBookService=' + C.ExportBookService);
    rec(s, 'WebService=' + C.WebService);
    rec(s, 'DownloadService=' + C.DownloadService);
    rec(s, 'BookSourceCheckService=' + C.BookSourceCheckService);
    rec(s, 'ReadAloudAudioDownload=' + C.ReadAloudAudioDownload);
    rec(s, 'VideoPlayService=' + C.VideoPlayService);
    rec(s, 'Download=' + C.Download);
    rec(s, 'ExportBook=' + C.ExportBook);
  }
  {
    const M = await load('Status');
    const C = M.Status;
    const s = 's04_status';
    rec(s, 'STOP=' + C.STOP);
    rec(s, 'PLAY=' + C.PLAY);
    rec(s, 'PAUSE=' + C.PAUSE);
  }
  {
    const M = await load('PageAnim');
    const C = M.PageAnim;
    const s = 's05_page_anim';
    rec(s, 'coverPageAnim=' + C.coverPageAnim);
    rec(s, 'slidePageAnim=' + C.slidePageAnim);
    rec(s, 'simulationPageAnim=' + C.simulationPageAnim);
    rec(s, 'scrollPageAnim=' + C.scrollPageAnim);
    rec(s, 'fadePageAnim=' + C.fadePageAnim);
    rec(s, 'noAnim=' + C.noAnim);
    rec(s, 'iosCurlPageAnim=' + C.iosCurlPageAnim);
    rec(s, 'googleCurlPageAnim=' + C.googleCurlPageAnim);
    rec(s, 'parallaxPageAnim=' + C.parallaxPageAnim);
  }

  const target = join(REPO, 'out', 'case', 'misc-m1-constants', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: Scenario): number => n + s.pages.length, 0),
    target,
  }) + '\n');
}

main().catch((err: unknown): void => {
  process.stderr.write('scenarios(misc-m1-constants): ' + String(err) + '\n');
  process.exit(1);
});
