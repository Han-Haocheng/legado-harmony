// cases/txt-no-toc-byte-slice/src/oracle.mjs
// 独立 oracle（不复用产品实现）：按上游 TextFile.kt:374-497 analyzeRange / maxLengthWithNoTocBytes
// 的语义独立手写同一算式的参考实现（上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）。
//
// 上游出处逐条：
//   TextFile.kt:374-387  入口：bufferStart=3 预读；hasBom -> bufferStart=0/curOffset=3；否则 skip(fileStart)
//   :389-394            循环条件 fileEnd - curOffset - bufferStart > 0，want = min(bufferSize-bufferStart, 剩余)
//   :395-402            blockPos++；strLength = length+bufferStart；chapterPos=0
//   :403-434            strLength > maxByteLengthWithNoToc 时从 chapterOffset+max 找换行定为 end；否则整块下移
//   :438-454            结尾章：bufferStart > 100 或 toc 为空才产章，否则把余量并进上一章
//   :464-477            maxLengthWithNoTocBytes：UTF-8=3、GB*=2、UTF-16*=2、其余=1
//
// 两侧输入完全相同（src/scenarios.ts），期望值由本 oracle 用同一批字节独立跑出。

import { SCENARIOS } from './scenarios.ts';

const BUFFER_SIZE = 512000;
const BLANK = 0x0a;

function utf8Bytes(s) { return new Uint8Array(Array.from(Buffer.from(s, 'utf8'))); }
function utf8ByteLength(s) { return utf8Bytes(s).length; }
function decode(name, bytes, offset, length) { return new TextDecoder(name, { ignoreBOM: true }).decode(bytes.subarray(offset, offset + length)); }
function bytesPerChar(name) {
  const upper = name.toUpperCase();
  if (upper.indexOf('UTF-8') >= 0) return 3;
  if (upper.startsWith('GB')) return 2;
  if (upper.indexOf('UTF-16') >= 0) return 2;
  return 1;
}
function wordCountFormat(words) { return (Math.round(Math.fround(words)) / 10000).toFixed(1) + '字'; }

function analyzeRange(sc, fileStart, fileEnd) {
  const name = sc.charset;
  const maxBytes = sc.maxChars * bytesPerChar(name);
  const data = sc.bom ? new Uint8Array([0xef, 0xbb, 0xbf, ...sc.bytes]) : sc.bytes;
  const toc = [];
  let bookWordCount = 0;
  let blockPos = 0;
  let curOffset = 0;
  let chapterPos = 0;
  let length = 0;
  let lastChapterWordCount = 0;
  const buffer = new Uint8Array(BUFFER_SIZE);
  let bufferStart = 3;
  let pos = 0;
  if (fileStart === 0) {
    pos = Math.min(3, data.length);
    buffer.set(data.subarray(0, pos), 0);
    if (pos === 3 && data[0] === 0xef && data[1] === 0xbb && data[2] === 0xbf) { bufferStart = 0; curOffset = 3; }
  } else {
    pos = fileStart;
    curOffset = fileStart;
    bufferStart = 0;
  }
  while (true) {
    if (!(fileEnd - curOffset - bufferStart > 0)) break;
    const want = Math.min(BUFFER_SIZE - bufferStart, fileEnd - curOffset - bufferStart, data.length - pos);
    if (!(want > 0)) break;
    buffer.set(data.subarray(pos, pos + want), bufferStart);
    pos += want;
    length = want;
    blockPos++;
    let chapterOffset = 0;
    length += bufferStart;
    let strLength = length;
    chapterPos = 0;
    while (strLength > 0) {
      chapterPos++;
      if (strLength > maxBytes) {
        let end = length;
        for (let i = chapterOffset + maxBytes; i < length; i++) {
          if (buffer[i] === BLANK) { end = i; break; }
        }
        const content = decode(name, buffer, chapterOffset, end - chapterOffset);
        bookWordCount += content.length;
        lastChapterWordCount = content.length;
        const chapter = { title: '第' + blockPos + '章(' + chapterPos + ')', start: toc.length > 0 ? toc[toc.length - 1].end : curOffset, end: null, wordCount: wordCountFormat(content.length), isVolume: false };
        chapter.end = chapter.start + end - chapterOffset;
        toc.push(chapter);
        strLength -= (end - chapterOffset);
        chapterOffset = end;
      } else {
        buffer.copyWithin(0, length - strLength, length);
        length -= strLength;
        bufferStart = strLength;
        strLength = 0;
      }
    }
    curOffset += length;
  }
  const content = decode(name, buffer, 0, bufferStart);
  bookWordCount += content.length;
  if (bufferStart > 100 || toc.length === 0) {
    const chapter = { title: '第' + blockPos + '章(' + chapterPos + ')', start: toc.length > 0 ? toc[toc.length - 1].end : curOffset, end: null, wordCount: wordCountFormat(content.length), isVolume: false };
    chapter.end = chapter.start + bufferStart;
    toc.push(chapter);
  } else {
    const wc = lastChapterWordCount + content.length;
    toc[toc.length - 1].end = toc[toc.length - 1].end + bufferStart;
    toc[toc.length - 1].wordCount = wordCountFormat(wc);
  }
  return { toc, wordCount: bookWordCount };
}

function esc(v) { return JSON.stringify(v === undefined ? null : v); }
const out = [];
function result(name, kase, value) {
  let s = out.find((x) => x.scenario === name);
  if (s === undefined) { s = { scenario: name, results: [] }; out.push(s); }
  s.results.push({ case: kase, value: String(value) });
}
for (const sc of SCENARIOS) {
  const fileStart = sc.fileStart === undefined ? 0 : sc.fileStart;
  const fileEnd = sc.fileEnd === undefined ? Number.MAX_SAFE_INTEGER : sc.fileEnd;
  const r = analyzeRange(sc, fileStart, fileEnd);
  result(sc.name, 'n', r.toc.length);
  result(sc.name, 'wc', esc(r.wordCount));
  for (let i = 0; i < r.toc.length; i++) {
    const c = r.toc[i];
    result(sc.name, 'ch' + i, [esc(c.title), String(c.start), String(c.end), esc(c.wordCount), String(c.isVolume)].join('|'));
  }
}
process.stdout.write(JSON.stringify(out));
