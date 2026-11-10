// 生成 .refs/textfile-case/data 下的 TXT 语料。
// Node 只有 GBK 解码器、没有编码器：用 TextDecoder('gbk') 反推 2 字节映射表得到编码器。
import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));

function buildGbkEncoder() {
  const dec = new TextDecoder('gbk');
  const map = new Map();
  for (let lead = 0x81; lead <= 0xfe; lead++) {
    for (let trail = 0x40; trail <= 0xfe; trail++) {
      if (trail === 0x7f) continue;
      const s = dec.decode(Uint8Array.from([lead, trail]));
      if (s.length === 1 && s.charCodeAt(0) !== 0xfffd && !map.has(s)) {
        map.set(s, [lead, trail]);
      }
    }
  }
  return map;
}

const gbkMap = buildGbkEncoder();

function gbkEncode(text) {
  const out = [];
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    const code = text.charCodeAt(i);
    if (code < 0x80) { out.push(code); continue; }
    const pair = gbkMap.get(ch);
    if (!pair) throw new Error('GBK 无法编码: ' + ch + ' U+' + code.toString(16));
    out.push(pair[0], pair[1]);
  }
  return Buffer.from(out);
}

function utf8(text) { return Buffer.from(text, 'utf8'); }

function write(name, buffer) {
  writeFileSync(join(here, name), buffer);
  console.log(name + '  ' + buffer.length + ' bytes');
}

// ---- 语料 ----
const preface = '测试之书\n\n这是一段写在正文之前的内容，用来验证“前言”章节的生成。\n它一共只有两行。\n\n';
// 每章正文约 1200 字符：countChapterLikeMatches 要求相邻命中间隔 > minGap(1000) 才计数
const padUnit = '　　山路蜿蜒，溪水从石缝间流过，偶尔有几声鸟鸣从林间传来。';
function chapterBody(n) {
  return Array.from({ length: n }, () => padUnit).join('\n') + '\n';
}
const chapters = [
  '第一章 初见\n' + chapterBody(40) + '\n',
  '第二章 再会\n' + chapterBody(40) + '\n',
  '第三章 终章\n　　最后一章的内容。\n',
].join('');

const shortBody = '　　山路蜿蜒，溪水从石缝间流过，偶尔有几声鸟鸣从林间传来。';  // 30 字 / 90 字节
const longBody = '　　天色渐暗，远处的山脊被晚霞染成暗红色，风从谷底吹上来，带着潮湿的凉意。';  // 36 字 / 108 字节

function lines(count, unit) {
  const arr = [];
  for (let i = 0; i < count; i++) arr.push(unit);
  return arr.join('\n') + '\n';
}

// 1) UTF-8 无 BOM，有章节
write('utf8_chapters.txt', utf8(preface + chapters));

// 2) GBK，同内容
write('gbk_chapters.txt', gbkEncode(preface + chapters));

// 3) UTF-8 BOM
const bomText = '测试之书（带 BOM）\n\n第四章 带 BOM 的一章\n　　这一章用来验证 UTF-8 BOM 的处理。\n　　第二行正文。\n\n第五章 结束\n　　结束。\n';
write('utf8_bom.txt', Buffer.concat([Buffer.from([0xef, 0xbb, 0xbf]), utf8(bomText)]));

// 4) CRLF
const crlfText = '第一章 回车\r\n　　第一段。\r\n　　第二段。\r\n\r\n第二章 换行\r\n　　第二段内容。\r\n';
write('crlf_chapters.txt', utf8(crlfText));

// 5) 分卷
const volumeText = '第一卷 起源\n第一章 开端\n　　第一卷第一章正文。\n第二章 发展\n　　第一卷第二章正文。\n\n第二卷 终局\n第三章 收束\n　　第二卷正文。\n';
write('volume.txt', utf8(volumeText));

// 6) 无章节，约 120KB（无 toc 分章 + 缓冲区换载）
write('no_chapters.txt', utf8(lines(1333, shortBody)));

// 7) 空文件
write('empty.txt', Buffer.alloc(0));

// 8) 超长行：整文件只有一行，558000 字节 > bufferSize(512000)
write('longline.txt', utf8(Array.from({ length: 6200 }, () => shortBody).join('')));

// 9) 长章节（循环内拆分）：第一、二章各约 120KB > maxLengthWithToc(102400)
write('large.txt', utf8('第一章 长章\n' + lines(1333, longBody) + '第二章 又长章\n' + lines(1333, longBody) + '第三章 短章\n　　收尾。\n'));

// 10) 长尾章（循环后拆分）：最后一章约 120KB
write('large_last.txt', utf8('第一章 短章\n　　短正文。\n第二章 长尾\n' + lines(1333, longBody)));

// 11) 长前言（intro 截断到 500）
let longPreface = '';
for (let i = 0; i < 30; i++) longPreface += '　　这是写在正文之前的介绍文字，用来把前言撑到五百字以上，从而触发简介截断。\n';
write('long_preface.txt', utf8(longPreface + '第一章 之后\n　　第一章正文。\n第二章 再之后\n　　第二章正文。\n'));
