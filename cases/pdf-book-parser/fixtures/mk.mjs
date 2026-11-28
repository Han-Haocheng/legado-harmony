#!/usr/bin/env node
// cases/pdf-book-parser/fixtures/mk.mjs
// 生成三份极小 PDF 夹具（纯 Node 内置模块，无三方依赖）。重跑即重建全部夹具：
//   node cases/pdf-book-parser/fixtures/mk.mjs
//
// a-plaintext.pdf：明文页树 3 页（/Type /Pages + /Count 3 + 三个 /Type /Page）
// b-objstm.pdf   ：PDF 1.5 对象流；页树节点与三个页对象都在 /Type /ObjStm 的 FlateDecode 流里
//                  （明文数不到 /Type /Pages、/Count、/Type /Page），解压后 /Pages 节点 /Count 3
// c-corrupt.pdf  ：文件头合法但对象流 FlateDecode 数据被截断，解压必失败 → 应判 -1（错误路径）
import { deflateSync } from 'node:zlib';
import { createHash } from 'node:crypto';
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));

function buildPdf(version, bodies, freeNos) {
  const parts = [];
  let len = 0;
  const push = (b) => {
    const buf = Buffer.isBuffer(b) ? b : Buffer.from(b, 'latin1');
    parts.push(buf);
    len += buf.length;
  };
  push('%PDF-' + version + '\n%\xE2\xE3\xCF\xD3\n');
  const offsets = [];
  bodies.forEach((body, idx) => {
    offsets.push(len);
    push(String(idx + 1) + ' 0 obj\n');
    push(body);
    push('\nendobj\n');
  });
  const size = bodies.length + (freeNos ? freeNos.length : 0) + 1;
  const xrefPos = len;
  let xref = 'xref\n0 ' + String(size) + '\n0000000000 65535 f \n';
  for (const off of offsets) {
    xref += String(off).padStart(10, '0') + ' 00000 n \n';
  }
  if (freeNos) {
    for (let i = 0; i < freeNos.length; i++) {
      xref += '0000000000 65535 f \n';
    }
  }
  push(xref);
  push('trailer\n<< /Size ' + String(size) + ' /Root 1 0 R >>\nstartxref\n' + String(xrefPos) + '\n%%EOF\n');
  return Buffer.concat(parts);
}

const page = (parent) => '<< /Type /Page /Parent ' + String(parent) + ' 0 R /MediaBox [0 0 200 200] >>';
const pagesNode = (kids, count) => '<< /Type /Pages /Kids [' + kids + '] /Count ' + String(count) + ' >>';
const KIDS = '3 0 R 4 0 R 5 0 R';

// a：明文页树
const a = buildPdf('1.4', [
  '<< /Type /Catalog /Pages 2 0 R >>',
  pagesNode(KIDS, 3),
  page(2),
  page(2),
  page(2),
]);

// b：页树 + 页对象全塞进对象流
const bodies = [page(6), page(6), page(6), pagesNode(KIDS, 3)];
const offs = [];
let cursor = 0;
bodies.forEach((b) => {
  offs.push(cursor);
  cursor += Buffer.byteLength(b, 'latin1') + 1;
});
let header = '';
[3, 4, 5, 6].forEach((num, i) => {
  header += String(num) + ' ' + String(offs[i]) + (i === 3 ? '' : ' ');
});
const payload = Buffer.from(header + '\n' + bodies.join('\n'), 'latin1');
const first = Buffer.byteLength(header, 'latin1') + 1;
const packed = deflateSync(payload);
const bObjStm = Buffer.concat([
  Buffer.from('<< /Type /ObjStm /N 4 /First ' + String(first) + ' /Filter /FlateDecode /Length ' + String(packed.length) + ' >>\nstream\n', 'latin1'),
  packed,
  Buffer.from('\nendstream', 'latin1'),
]);
const b = buildPdf('1.5', ['<< /Type /Catalog /Pages 6 0 R >>', bObjStm], [3, 4, 5, 6]);

// c：合法文件头 + 被截断的对象流数据（inflate 必失败）
const truncated = deflateSync(payload).subarray(0, 9);
const cObjStm = Buffer.concat([
  Buffer.from('<< /Type /ObjStm /N 4 /First ' + String(first) + ' /Filter /FlateDecode /Length ' + String(truncated.length) + ' >>\nstream\n', 'latin1'),
  truncated,
  Buffer.from('\nendstream', 'latin1'),
]);
const c = buildPdf('1.5', ['<< /Type /Catalog /Pages 6 0 R >>', cObjStm], [3, 4, 5, 6]);

for (const item of [['a-plaintext.pdf', a], ['b-objstm.pdf', b], ['c-corrupt.pdf', c]]) {
  const name = item[0];
  const buf = item[1];
  writeFileSync(join(here, name), buf);
  const hash = createHash('sha256').update(buf).digest('hex').slice(0, 16);
  console.log(name.padEnd(16) + ' ' + String(buf.length).padStart(5) + ' B  sha256=' + hash);
}
