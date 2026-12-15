import { readFileSync, writeFileSync } from 'node:fs';
import { resolve, join } from 'node:path';
import { crc32 } from 'node:zlib';
const HERE = import.meta.dirname;
const FIX = resolve(HERE, '..', 'fixtures');
function store(name, data) {
  const nameBuf = Buffer.from(name, 'utf8');
  const body = Buffer.isBuffer(data) ? data : Buffer.from(data, 'utf8');
  const crc = crc32(body) >>> 0;
  const lh = Buffer.alloc(30);
  lh.writeUInt32LE(0x04034b50, 0); lh.writeUInt16LE(20, 4); lh.writeUInt16LE(0x0800, 6);
  lh.writeUInt16LE(0, 8); lh.writeUInt16LE(0x0021, 10); lh.writeUInt16LE(0, 12);
  lh.writeUInt32LE(crc, 14); lh.writeUInt32LE(body.length, 18); lh.writeUInt32LE(body.length, 22);
  lh.writeUInt16LE(nameBuf.length, 26); lh.writeUInt16LE(0, 28);
  return { nameBuf, body, crc, local: Buffer.concat([lh, nameBuf, body]) };
}
function build(entries) {
  const locals = []; const centrals = []; let offset = 0;
  for (const [name, data] of entries) {
    const e = store(name, data);
    const cd = Buffer.alloc(46);
    cd.writeUInt32LE(0x02014b50, 0); cd.writeUInt16LE(20, 4); cd.writeUInt16LE(20, 6);
    cd.writeUInt16LE(0x0800, 8); cd.writeUInt16LE(0, 10); cd.writeUInt16LE(0x0021, 12); cd.writeUInt16LE(0, 14);
    cd.writeUInt32LE(e.crc, 16); cd.writeUInt32LE(e.body.length, 20); cd.writeUInt32LE(e.body.length, 24);
    cd.writeUInt16LE(e.nameBuf.length, 28); cd.writeUInt16LE(0, 30); cd.writeUInt16LE(0, 32);
    cd.writeUInt16LE(0, 34); cd.writeUInt16LE(0, 36); cd.writeUInt32LE(0, 38); cd.writeUInt32LE(offset, 42);
    centrals.push(Buffer.concat([cd, e.nameBuf]));
    locals.push(e.local); offset += e.local.length;
  }
  const cdBuf = Buffer.concat(centrals);
  const eocd = Buffer.alloc(22);
  eocd.writeUInt32LE(0x06054b50, 0); eocd.writeUInt16LE(0, 4); eocd.writeUInt16LE(0, 6);
  eocd.writeUInt16LE(entries.length, 8); eocd.writeUInt16LE(entries.length, 10);
  eocd.writeUInt32LE(cdBuf.length, 12); eocd.writeUInt32LE(offset, 16); eocd.writeUInt16LE(0, 20);
  return Buffer.concat([Buffer.concat(locals), cdBuf, eocd]);
}
const synth = (f) => readFileSync(join(FIX, 'synthetic', f));
const nested = [
  ['pack/engines.yaml', synth('engines.yaml')],
  ['pack/config.yaml', synth('config.yaml')],
  ['pack/voice_pool.yaml', synth('voice_pool.yaml')],
  ['pack/roles.yaml', synth('roles.yaml')],
  ['pack/readme.txt', 'not a yaml entry\n'],
];
const missing = nested.filter(([n]) => n !== 'pack/roles.yaml');
writeFileSync(join(FIX, 'zip', 'nested.zip'), build(nested));
writeFileSync(join(FIX, 'zip', 'nested.entries.txt'), nested.map(([n]) => n).join('\n') + '\n');
writeFileSync(join(FIX, 'zip', 'missing-roles.zip'), build(missing));
writeFileSync(join(FIX, 'zip', 'missing-roles.entries.txt'), missing.map(([n]) => n).join('\n') + '\n');
console.log('nested.zip bytes=' + readFileSync(join(FIX, 'zip', 'nested.zip')).length);
console.log('missing-roles.zip bytes=' + readFileSync(join(FIX, 'zip', 'missing-roles.zip')).length);