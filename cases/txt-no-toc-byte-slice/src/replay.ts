// cases/txt-no-toc-byte-slice/src/replay.ts
// 由 cases/_shared/runner.mjs 把岗位产品 TextFile.ets 复制成 .ts（只换 import 后缀）后执行的本 case 入口。
// 只驱动无目录切块面：textFile.analyzeRange(fileStart, fileEnd)（TextFile.ets:375-478）。
// analyzeRange 是 private（ArkTS 类型面），运行期可达；这里用类型旁路调用，不改产品文件。

import { TextFile } from './TextFile.ts';
import { Book, BookChapter } from './stub-entities.ts';
import { InputStream, wordCountFormat } from './stub-utils.ts';
import { SCENARIOS } from './scenarios.ts';

function esc(v) { return JSON.stringify(v === undefined ? null : v); }

const scenarios = [];
function result(name, kase, value) {
  let s = scenarios.find((x) => x.scenario === name);
  if (s === undefined) { s = { scenario: name, results: [] }; scenarios.push(s); }
  s.results.push({ case: kase, value: String(value) });
}

for (const sc of SCENARIOS) {
  const body = sc.bom ? new Uint8Array([0xef, 0xbb, 0xbf, ...sc.bytes]) : sc.bytes;
  const book = new Book(sc.charset);
  const tf = new TextFile(
    book,
    () => new InputStream(body),
    [],
    sc.maxChars,
    () => sc.charset,
    sc.window,
  );
  const raw = tf;
  const tocWordCount = raw.analyzeRange(sc.fileStart === undefined ? 0 : sc.fileStart, sc.fileEnd === undefined ? Number.MAX_SAFE_INTEGER : sc.fileEnd);
  const toc = tocWordCount.toc;
  result(sc.name, 'n', toc.length);
  result(sc.name, 'wc', esc(tocWordCount.wordCount));
  for (let i = 0; i < toc.length; i++) {
    const c = toc[i];
    result(sc.name, 'ch' + i, [esc(c.title), String(c.start), String(c.end), esc(c.wordCount), String(c.isVolume)].join('|'));
  }
  void BookChapter;
  void wordCountFormat;
}

process.stdout.write(JSON.stringify(scenarios));
