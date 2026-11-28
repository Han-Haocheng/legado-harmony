#!/usr/bin/env node
/**
 * build-fixtures.mjs —— 生成 UMD 夹具（单一真源，可复算）
 *
 * 为什么不在 Java 与 TS 两边各自「造」夹具：
 *   - 压缩（zlib）在 JDK 与 Node 的 zlib 版本间不保证字节一致，两边各自 deflate 会让 golden 依赖实现；
 *   - 因此压缩流只在这里压一次，把最终字节固化成十六进制常量，两边都只是「读同一段字节」。
 *     解压是确定性且版本无关的，这条路径可以安全共享。
 *
 * 产物（均入库，由本脚本生成，勿手改）：
 *   harness/Fixtures.java   —— Java harness 消费
 *   src/fixtures.ts         —— TS 重放消费（prepare.mjs 复制到 src/store-only）
 *   harness/fixtures.sha256.json —— 逐夹具 sha256，供 README 取证
 *
 * 复算：node harness/build-fixtures.mjs   （幂等；输出应逐字节一致）
 */
import { deflateSync } from "node:zlib";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const caseDir = resolve(dirname(fileURLToPath(import.meta.url)), "..");

const u16 = (s) => Buffer.from(s, "utf16le");
const u8 = (n) => Buffer.from([n & 0xff]);
const le16 = (n) => { const b = Buffer.alloc(2); b.writeInt16LE(n, 0); return b; };
const le32 = (n) => { const b = Buffer.alloc(4); b.writeInt32LE(n, 0); return b; };
const cat = (...parts) => Buffer.concat(parts);

/** 段头：'#' + segType(LE16) + flag(U8) + totalLen(U8)，totalLen = payload+5 */
const sec = (segType, flag, payload) => {
  const totalLen = payload.length + 5;
  if (totalLen > 255) throw new Error("段过长：" + totalLen);
  return cat(Buffer.from("#", "ascii"), le16(segType), u8(flag), u8(totalLen), payload);
};
/** 附加块：'$' + additionalCheck(LE32) + (payloadLen+9)(LE32) + payload */
const add = (check, payload) => cat(Buffer.from("$", "ascii"), le32(check), le32(payload.length + 9), payload);
const ints = (arr) => cat(...arr.map((n) => le32(n)));
/** 章节标题块：每条 = 1 字节长度 + UTF-16LE 标题 */
const titles = (arr) => cat(...arr.map((s) => { const b = u16(s); return cat(u8(b.length), b); }));

const MAGIC = Buffer.from([0x89, 0x9b, 0x9a, 0xde]);
const TRAILER = Buffer.from([0x00]);

// ---- full：读方向主路径全覆盖（头 1..12 / 正文 129 / 偏移 131 / 标题与正文 132 / 封面 130 / 页偏移 135 / 许可 241 / CDS 240）----
const CH1 = u16("第一章");
const CH2 = u16("第二章");
const CH3 = u16("第三章");
const SEP = Buffer.from([0x29, 0x20]); // U+2029
const chBytes = cat(CH1, SEP, u16("甲"), CH2, SEP, u16("乙"), CH3);
const offsets = [0, CH1.length + SEP.length + 2, CH1.length + SEP.length + 2 + CH2.length + SEP.length + 2];
const total = chBytes.length;
const cover = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]);
const licence = Buffer.from(Array.from({ length: 16 }, (_, i) => i));

const full = cat(
  MAGIC,
  sec(1, 0x01, Buffer.from([0x01, 0x33, 0x44])),
  sec(2, 0x01, u16("UMD样例书")),
  sec(3, 0x01, u16("测试作者")),
  sec(4, 0x01, u16("2024")),
  sec(5, 0x01, u16("11")),
  sec(6, 0x01, u16("28")),
  sec(7, 0x01, u16("玄幻")),
  sec(8, 0x01, u16("某出版社")),
  sec(9, 0x01, u16("某书店")),
  sec(10, 0x01, Buffer.from([0xa1, 0xb2, 0xc3, 0xd4, 0xe5])),
  sec(11, 0x01, le32(total)),
  sec(129, 0x01, le32(0x11223344)),
  add(0x55667788, Buffer.from([0xde, 0xad, 0xbe, 0xef])),
  sec(131, 0x01, le32(0x0000abcd)),
  add(0x00009999, ints(offsets)),
  sec(132, 0x01, le32(0x0000abcd)),          // _AdditionalCheckNumber = 0xABCD
  add(0x0000abcd, titles(["第一章", "第二章", "第三章"])), // 相等 → 标题分支
  sec(132, 0x01, le32(0x00c0ffee)),          // _AdditionalCheckNumber = 0xC0FFEE
  add(0x00badbad, deflateSync(chBytes)),     // 不等 → 正文解压分支
  sec(130, 0x01, cat(u8(1), le32(0x12345))),
  add(0x00000001, cover),
  sec(135, 0x00, Buffer.from([20, 108, 0, 0, 0, 0])),
  sec(241, 0x00, licence),
  sec(240, 0x00, Buffer.alloc(0)),
  sec(12, 0x01, le32(0)),
  TRAILER,
);

// ---- minimal：只有文件头与终止字节 ----
const minimal = cat(MAGIC, TRAILER);

// ---- badmagic：魔数错误 ----
const badmagic = cat(Buffer.from([0, 0, 0, 0]), TRAILER);

// ---- empty-author：0 长度段 → readBytes(0) 返回 null → "" ----
const emptyAuthor = cat(MAGIC, sec(3, 0x01, Buffer.alloc(0)), sec(2, 0x01, u16("T")), TRAILER);

// ---- titles-only：有偏移与标题、无正文字段 → 章节切分报错分支 ----
const titlesOnly = cat(
  MAGIC,
  sec(131, 0x01, le32(0x11)),
  add(0x22, ints([0, 10])),
  sec(132, 0x01, le32(0x33)),
  add(0x33, titles(["甲", "乙"])),
  TRAILER,
);

// ---- offsets-overrun：偏移越界 → arraycopy 越界 ----
const overrun = cat(
  MAGIC,
  sec(11, 0x01, le32(2000)),
  sec(131, 0x01, le32(0x44)),
  add(0x55, ints([0, 1000])),
  sec(132, 0x01, le32(0x66)),
  add(0x66, titles(["甲", "乙"])),
  TRAILER,
);

// ---- truncated：声明长度大于实际字节 → readBytes 逐字节读到 EOF 补 0 ----
const truncated = cat(MAGIC, Buffer.from("#", "ascii"), le16(2), u8(0x01), u8(13), u16("AB"), TRAILER);

// ---- utf16-surrogate：UTF-16LE 解码的代理边界（与 JDK 实测逐条对齐，见 Oracle.java）----
//   title     00 d8 41 00  → 孤立高位 + 'A'      JDK: 1 个 U+FFFD（吞掉 'A'）
//   author    00 d8 00 d8  → 高位 + 高位          JDK: 1 个 U+FFFD
//   year      00 dc 41 00  → 孤立低位 + 'A'      JDK: U+FFFD + 'A'
//   month     41 00 42     → 奇数尾字节           JDK: 'A' + U+FFFD
//   day       3d d8 00 de  → 合法代理对           JDK: U+1F600
//   bookType  00 d8        → 流尾孤立高位         JDK: 1 个 U+FFFD
const surrogateFx = cat(
  MAGIC,
  sec(2, 0x01, Buffer.from([0x00, 0xd8, 0x41, 0x00])),
  sec(3, 0x01, Buffer.from([0x00, 0xd8, 0x00, 0xd8])),
  sec(4, 0x01, Buffer.from([0x00, 0xdc, 0x41, 0x00])),
  sec(5, 0x01, Buffer.from([0x41, 0x00, 0x42])),
  sec(6, 0x01, Buffer.from([0x3d, 0xd8, 0x00, 0xde])),
  sec(7, 0x01, Buffer.from([0x00, 0xd8])),
  TRAILER,
);

// ---- unknown-section：default 分支按长度原样吞掉 ----
const unknown = cat(MAGIC, sec(200, 0x00, Buffer.from([0x10, 0x20, 0x30])), sec(2, 0x01, u16("X")), TRAILER);

const fixtures = [
  ["full", full],
  ["minimal", minimal],
  ["badmagic", badmagic],
  ["empty-author", emptyAuthor],
  ["titles-only", titlesOnly],
  ["offsets-overrun", overrun],
  ["truncated", truncated],
  ["unknown-section", unknown],
  ["utf16-surrogate", surrogateFx],
];

const hexOf = (buf) => buf.toString("hex").toUpperCase();
const names = fixtures.map(([n]) => n);
const hexes = fixtures.map(([, b]) => hexOf(b));
const sums = fixtures.map(([n, b]) => ({ name: n, bytes: b.length, sha256: createHash("sha256").update(b).digest("hex") }));

const javaLines = [];
javaLines.push("// 由 harness/build-fixtures.mjs 生成，勿手改。");
javaLines.push("public final class Fixtures {");
javaLines.push("    public static final String[] NAMES = {");
for (const n of names) javaLines.push('        "' + n + '",');
javaLines.push("    };");
javaLines.push("    public static final String[] HEX = {");
for (const h of hexes) javaLines.push('        "' + h + '",');
javaLines.push("    };");
javaLines.push("    private Fixtures() {");
javaLines.push("    }");
javaLines.push("}");
javaLines.push("");
writeFileSync(resolve(caseDir, "harness/Fixtures.java"), javaLines.join("\n"), "utf8");

const tsLines = [];
tsLines.push("// 由 harness/build-fixtures.mjs 生成，勿手改。");
tsLines.push("export const FIXTURE_NAMES: string[] = [");
for (const n of names) tsLines.push('  "' + n + '",');
tsLines.push("];");
tsLines.push("export const FIXTURE_HEX: string[] = [");
for (const h of hexes) tsLines.push('  "' + h + '",');
tsLines.push("];");
tsLines.push("");
writeFileSync(resolve(caseDir, "src/fixtures.ts"), tsLines.join("\n"), "utf8");

writeFileSync(resolve(caseDir, "harness/fixtures.sha256.json"), JSON.stringify({ fixtures: sums }, null, 2) + "\n", "utf8");

// 自检：生成的 Java/TS 常量与内存一致
const javaBack = readFileSync(resolve(caseDir, "harness/Fixtures.java"), "utf8");
if (!javaBack.includes(hexes[0])) throw new Error("Java 夹具回读不一致");
const tsBack = readFileSync(resolve(caseDir, "src/fixtures.ts"), "utf8");
if (!tsBack.includes(hexes[0])) throw new Error("TS 夹具回读不一致");

console.log(JSON.stringify({
  ok: true,
  fixtures: sums.length,
  totalBytes: sums.reduce((s, x) => s + x.bytes, 0),
  sha256: sums,
}, null, 2));
