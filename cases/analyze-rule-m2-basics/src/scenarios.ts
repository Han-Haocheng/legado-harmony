// 重放：与 harness/Main.kt 的 7 个场景一一对应，输入相同、行格式相同。
// 被测主体 = 产品 .ets 复制出的 .ts（prepare 落在 .tmp/tree）；期望值冻结在 golden.json。
import { CustomUrl } from '../.tmp/tree/entry/src/main/ets/model/analyzeRule/CustomUrl.ts';
import { QueryTTF } from '../.tmp/tree/entry/src/main/ets/model/analyzeRule/QueryTTF.ts';

interface Scenario {
  scenario: string;
  pages: { text: string }[];
}

const out: Scenario[] = [];
function scenario(name: string, lines: string[]): void {
  out.push({ scenario: name, pages: lines.map((text) => ({ text })) });
}

const FONT_A_B64 = 'AAEAAAAGAAAAAAAAbmFtZQAAAAAAAABsAAAABmhlYWQAAAAAAAAAcgAAADZjbWFwAAAAAAAAAKgAAAFQbG9jYQAAAAAAAAH4AAAADG1heHAAAAAAAAACBAAAACBnbHlmAAAAAAAAAiQAAABWAAAAAAAAAAEAAAABAAAAAAAAXw889QAAA+gAAAAAAAAAAAAAAAAAAAAAAAD/zgDIASwAAAAIAAIAAAAAAAAAAwADAAAAAAAcAAMAAQAAASIAAwAKAAABMAAAAQYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAQIDAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABgAOAABOAAACAAQAAAAEACAAAAAEAAAAAAAAAEP//wAAAEH////AAAEAAAAAAAAAAAALABcAIQArAAEAAAAFAAMAAQAEAAEAAQAAAAAAAAAAAAAAAAABAAEAAQAAAAAAZABkAAEAAAEGAAoFABQD//8AAAAAAGQAZAAgAAEAAAAIAAEAAEAAAAEAAAAAADIAMgACAAA9AgUGBwAAAQAHAAgABwAIAAAAAAEABwAIAA==';
const FONT_B_B64 = 'AAEAAAAGAAAAAAAAbmFtZQAAAAAAAABsAAAABmhlYWQAAAAAAAAAcgAAADZjbWFwAAAAAAAAAKgAAAAsbG9jYQAAAAAAAADUAAAADG1heHAAAAAAAAAA4AAAACBnbHlmAAAAAAAAAQAAAAAYAAAAAAAAAAEAAAABAAAAAAAAXw889QAAA+gAAAAAAAAAAAAAAAAAAAAAAAD/zgDIASwAAAAIAAIAAQAAAAAAAQADAAEAAAAMAAQAIAAAAAQAAAAAAAAAWv//AAAAWv///6cAAQAAAAAAAAAAAAAAAAAAABgAAQAAAAIAAwABAAQAAQABAAAAAAAAAAAAAAAAAAEAAQABAAAAAAAKABQAAQAAAQEACgAKABQAFA==';
function fontB64(b64: string): Uint8Array {
  return Uint8Array.from(Buffer.from(b64, 'base64'));
}

// s01
{
  const u = new CustomUrl('https://example.com/path?q=1');
  scenario('s01_custom_url_plain', [
    's01.url=' + u.getUrl(),
    's01.size=' + u.getAttr().size,
    's01.str=' + u.toString(),
  ]);
}

// s02
{
  const u = new CustomUrl('https://example.com/path , {"a":"1"}');
  scenario('s02_custom_url_attr', [
    's02.url=' + u.getUrl(),
    's02.size=' + u.getAttr().size,
    's02.a=' + u.getAttr().get('a'),
    's02.str=' + u.toString(),
  ]);
}

// s03
{
  const u = new CustomUrl('https://example.com/p');
  const seg = u.putAttribute('k', 'v');
  const same = seg === u;
  u.putAttribute('n', 5);
  const sorted = Array.from(u.getAttr().keys()).sort().map((k) => k + '=' + u.getAttr().get(k)).join(',');
  u.putAttribute('k', null);
  const sorted2 = Array.from(u.getAttr().keys()).sort().map((k) => k + '=' + u.getAttr().get(k)).join(',');
  scenario('s03_custom_url_put_attr', [
    's03.same=' + same,
    's03.sorted=' + sorted,
    's03.sorted2=' + sorted2,
    's03.str=' + u.toString(),
  ]);
}

// s04
{
  const bad = new CustomUrl('http://h/p,{bad json}');
  const noBrace = new CustomUrl('http://h/p,notjson');
  const nested = new CustomUrl('http://h/p,{"o":{"y":true}}');
  const array = new CustomUrl('http://h/p,{"z":[1,2]}');
  scenario('s04_custom_url_invalid_nested', [
    's04.bad-url=' + bad.getUrl(),
    's04.bad-size=' + bad.getAttr().size,
    's04.bad-str=' + bad.toString(),
    's04.nobrace-url=' + noBrace.getUrl(),
    's04.nobrace-str=' + noBrace.toString(),
    's04.nested-str=' + nested.toString(),
    's04.array-str=' + array.toString(),
  ]);
}

// s05
{
  const f = new QueryTTF(fontB64(FONT_A_B64));
  scenario('s05_queryttf_maps', [
    's05.id-A=' + f.getGlyfIdByUnicode(0x41),
    's05.id-B=' + f.getGlyfIdByUnicode(0x42),
    's05.id-C=' + f.getGlyfIdByUnicode(0x43),
    's05.id-4e00=' + f.getGlyfIdByUnicode(0x4E00),
    's05.id-4e01=' + f.getGlyfIdByUnicode(0x4E01),
    's05.id-missing=' + f.getGlyfIdByUnicode(0x9FFF),
    's05.glyf-A=' + f.getGlyfByUnicode(0x41),
    's05.glyf-B=' + f.getGlyfByUnicode(0x42),
    's05.glyf-C=' + f.getGlyfByUnicode(0x43),
    's05.glyf-4e00=' + f.getGlyfByUnicode(0x4E00),
    's05.glyf-4e01=' + f.getGlyfByUnicode(0x4E01),
    's05.by-0=' + f.getGlyfById(0),
    's05.by-1=' + f.getGlyfById(1),
    's05.by-2=' + f.getGlyfById(2),
    's05.by-3=' + f.getGlyfById(3),
    's05.by-4=' + f.getGlyfById(4),
  ]);
}

// s06
{
  const f = new QueryTTF(fontB64(FONT_A_B64));
  const composite = f.getGlyfByUnicode(0x42);
  const blanks = [0x0009, 0x0020, 0x00A0, 0x2002, 0x2003, 0x2007, 0x200A, 0x200B, 0x200C, 0x200D, 0x202F, 0x205F];
  const nonBlanks = [0x0041, 0x0030, 0x2000, 0x2001, 0x3000, 0x0000, 0xFFFF];
  scenario('s06_queryttf_reverse_blank', [
    's06.uni-1=' + f.getUnicodeByGlyf(f.getGlyfById(1) as string),
    's06.uni-2=' + f.getUnicodeByGlyf(composite as string),
    's06.uni-3=' + f.getUnicodeByGlyf(f.getGlyfById(3) as string),
    's06.uni-4=' + f.getUnicodeByGlyf(f.getGlyfById(4) as string),
    's06.uni-missing=' + f.getUnicodeByGlyf('no-such'),
    's06.blank=' + blanks.map((u) => f.isBlankUnicode(u)).join(','),
    's06.nonblank=' + nonBlanks.map((u) => f.isBlankUnicode(u)).join(','),
  ]);
}

// s07
{
  const f = new QueryTTF(fontB64(FONT_B_B64));
  scenario('s07_queryttf_long_loca', [
    's07.id-Z=' + f.getGlyfIdByUnicode(0x5A),
    's07.glyf-Z=' + f.getGlyfByUnicode(0x5A),
    's07.uni=' + f.getUnicodeByGlyf('10,20|10,20'),
    's07.by-0=' + f.getGlyfById(0),
    's07.missing=' + f.getGlyfByUnicode(0x41),
  ]);
}

console.log(JSON.stringify(out));
