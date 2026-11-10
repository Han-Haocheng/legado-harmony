// batch1 扩展 golden 重放：场景与 src-batch1/MainBatch1.kt 一一对应。
// text 直接输出实际字符串；projection 输出与 Kotlin snapshot() 完全相同的 ASCII 快照。
//
// 运行（在本目录）：node replay-ets.ts [golden.json] [actual-batch1-ets.json]

import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { TextProjection, TextProjectionEdit, TextProjectionPiece, TextRange } from "./ets-parity/TextProjection.ts";
import { replaceMapped, unescapeHtml4, unescapeHtml4Mapped } from "./ets-parity/TextProjectionExtensions.ts";
import { format, formatKeepImgMapped } from "./ets-parity/HtmlFormatter.ts";
import { BASIC_UNESCAPE, HTML40_EXTENDED_UNESCAPE, ISO8859_1_UNESCAPE } from "./ets-parity/HtmlEntities.ts";

interface GoldenPage {
  text: string;
  projection: string;
}

interface GoldenEntry {
  scenario: string;
  pages: GoldenPage[];
}

interface ProjectionFields {
  starts: number[];
  ends: number[];
  inherited: boolean[];
  originLengthValue: number;
}

const here: string = dirname(fileURLToPath(import.meta.url));
const goldenPath: string = process.argv[2] !== undefined ? process.argv[2] : join(here, "golden.json");
const actualPath: string = process.argv[3] !== undefined ? process.argv[3] : join(here, "actual-batch1-ets.json");
const NAMED_REPLACEMENT: string = "$" + "{num}-$" + "{num}";

function snapshot(projection: TextProjection): string {
  const raw: ProjectionFields = projection as unknown as ProjectionFields;
  let inherited: string = "";
  for (let i = 0; i < raw.inherited.length; i++) {
    if (i > 0) inherited += ",";
    inherited += raw.inherited[i] ? "true" : "false";
  }
  return "len=" + projection.length +
    ";origin=" + projection.originLength +
    ";starts=[" + raw.starts.join(",") + "]" +
    ";ends=[" + raw.ends.join(",") + "]" +
    ";inherited=[" + inherited + "]";
}

function page(name: string, text: string, projection: TextProjection | null = null): GoldenEntry {
  return {
    scenario: name,
    pages: [{ text: text, projection: projection === null ? "" : snapshot(projection) }]
  };
}

function keep(name: string, html: string | null, redirectUrl: string | null = null): GoldenEntry {
  const projection = new TextProjection(html === null ? 0 : html.length);
  return page(name, formatKeepImgMapped(html, redirectUrl, projection), projection);
}

function unescape(name: string, input: string): GoldenEntry {
  const projection = new TextProjection(input.length);
  return page(name, unescapeHtml4Mapped(input, projection), projection);
}

function unescapeSafe(name: string, input: string): GoldenEntry {
  let text: string;
  try {
    text = unescapeHtml4Mapped(input, null);
  } catch (error) {
    text = "<ERROR>";
  }
  return page(name, text);
}

function mapped(name: string, input: string, regex: RegExp, replacement: string): GoldenEntry {
  const projection = new TextProjection(input.length);
  return page(name, replaceMapped(input, regex, replacement, projection), projection);
}

function mappedNull(name: string, input: string, regex: RegExp, replacement: string): GoldenEntry {
  return page(name, replaceMapped(input, regex, replacement, null));
}

const out: GoldenEntry[] = [];

// ---- format ----
out.push(page("f01_tail_ascii_ws", format("a \t\n")));
out.push(page("f02_nbsp_u2028", format("a\u00a0b \u2028")));
out.push(page("f03_unicode_ws", format("a\u00a0\u2000\u2007\u202f\ufeff\u3000b")));
out.push(page("f04_comment_gt", format("前<!-- a > b -->后")));
out.push(page("f05_tag_prefix", format("<division>x</division>")));
out.push(page("f06_upper_img", format("<IMG SRC=\"a.png\">x")));
out.push(page("f07_tag_no_space", format("<br>x</br>")));
out.push(page("f08_attr_gt2", format("<a title='x>y' href='z'>T</a>")));
out.push(page("f09_entities", format("&#65; &apos; &amp;")));
out.push(page("f10_multiline", format(" a\n \n b ")));
out.push(page("f11_only_ws", format(" \n\t ")));
out.push(page("f12_crlf", format("a\r\nb")));
out.push(page("f13_lone_surrogate", format("\uD800a\uDC00")));
out.push(page("f14_fullwidth", format("　a　")));
out.push(page("f15_trailing_u2028_space", format("a \u2028")));
out.push(page("f16_trailing_nel_space", format("a \u0085")));
out.push(page("f17_trailing_ls", format("a\u2028")));
out.push(page("f18_bom", format("a\ufeff b")));
out.push(page("f19_br_attr", format("a<br class=x>b")));
out.push(page("f20_img_upper_attr", format("<img SRC='a.png'>")));

// ---- formatKeepImg ----
out.push(keep("k01_basic", "<p>甲</p><img src=\"a.png\">乙"));
out.push(keep("k02_relative_base", "<img src=\"b.png\">", "http://example.com/a/"));
out.push(keep("k03_absolute", "<img src=\"https://cdn/x.png\">", "http://example.com/a/"));
out.push(keep("k04_data_src", "<img data-src=\"a.png\">"));
out.push(keep("k05_data_attr", "<img data-original=\"o.png\">"));
out.push(keep("k06_curly", "<img src=\"http://x/{a}.png\">"));
out.push(keep("k07_curly_param", "<img src=\"http://x/cover,{bookId}\">"));
out.push(keep("k08_curly_param_space", "<img src=\"http://x/cover , {bookId}\">"));
out.push(keep("k09_upper_src_attr", "<img SRC=\"A.PNG\">"));
out.push(keep("k10_upper_tag", "<IMG SRC=\"A.PNG\">"));
out.push(keep("k11_empty_data", "<img data-x=\"\">"));
out.push(keep("k12_data_url", "<img src=\"data:image/png;base64,AAAA\">"));
out.push(keep("k13_javascript_null_base", "<img src=\"javascript:alert(1)\">"));
out.push(keep("k14_two_imgs", "甲<img src=\"a.png\">乙<img data-src=\"b.png\">丙"));
out.push(keep("k15_no_img", "<p>纯文本</p>"));
out.push(keep("k16_gt_in_attr", "<img alt=\">\" src=\"a.png\">"));
out.push(keep("k17_src_and_data_src", "<img src=\"a.png\" data-src=\"b.png\">"));
out.push(keep("k18_projection_long", "<div>前言</div><img src=\"img/1.png\"><p>后记</p>"));
out.push(keep("k19_param_braces", "<img src=\"http://x/cover,{a}{b}\">"));
out.push(keep("k20_upper_tag_lower_src", "<IMG src=\"a.png\">"));
out.push(keep("k21_null", null));
out.push(keep("k22_base_no_slash", "<img src=\"b.png\">", "http://example.com/a"));
out.push(keep("k23_base_query", "<img src=\"../c.png?q=2\">", "http://example.com/a/b?x=1#f"));
out.push(keep("k24_root", "<img src=\"/root.png\">", "http://example.com/a/"));
out.push(keep("k25_network_path", "<img src=\"//cdn/x.png\">", "http://example.com/a/"));
out.push(keep("k26_query_only", "<img src=\"?q=1\">", "http://example.com/a/"));
out.push(keep("k27_fragment", "<img src=\"#frag\">", "http://example.com/a/"));
out.push(keep("k28_dot_segments", "<img src=\"./x/../y.png\">", "http://example.com/a/"));
out.push(keep("k29_space", "<img src=\"x y.png\">", "http://example.com/a/"));
out.push(keep("k30_empty_data_base", "<img data-x=\"\">", "http://example.com/a/"));
out.push(keep("k31_base_fragment", "<img src=\"b.png\">", "http://example.com/a/b?x=1#f"));
out.push(keep("k32_dotdot_no_slash", "<img src=\"../x.png\">", "http://example.com/a"));
out.push(keep("k33_unicode", "<img src=\"中.png\">", "http://example.com/a/"));
out.push(keep("k34_dotdot2", "<img src=\"../../x.png\">", "http://example.com/a/"));
out.push(keep("k35_empty_base_path", "<img src=\"./x/../y.png\">", "http://example.com"));
out.push(keep("k36_query_no_slash", "<img src=\"?q=1\">", "http://example.com/a"));
out.push(keep("k37_mixed_dot", "<img src=\"x/../../y.png\">", "http://example.com/a"));
out.push(keep("k38_empty_base_root_dotdot", "<img src=\"/../x.png\">", "http://example.com"));

// ---- unescapeHtml4Mapped ----
out.push(unescape("u01_named", "&amp;&lt;&gt;&quot;&nbsp;&copy;"));
out.push(unescape("u02_apos_unknown", "&apos; &AMP; &foo; &copy"));
out.push(unescape("u03_longest", "&not; &notin; &notit; &notin"));
out.push(unescape("u04_numeric", "&#65;&#x41;&#X41;&#00065;&#x0041;"));
out.push(unescape("u05_no_semicolon", "&#65 &#x41 &#;&#x;"));
out.push(unescape("u06_surrogates", "&#xD800;&#55296;&#xDFFF;&#x1F600;&#x10FFFF;"));
out.push(unescape("u07_mixed", "x&#x41;y&amp;z\uD83D\uDE00&nbsp;"));
out.push(unescape("u08_overflow", "&#xFFFFFFFF;"));
out.push(unescapeSafe("u09_error", "&#x110000;"));
out.push(unescape("u10_empty", ""));
out.push(unescape("u11_entity_at_end", "abc&amp;"));
out.push(unescape("u12_repeated", "&amp;&amp;&amp;&nbsp;&nbsp;"));
out.push(unescape("u13_iso", "&Auml;&szlig;&yen;&frac12;"));
out.push(unescape("u14_html40", "&Alpha;&rarr;&hearts;&OElig;&thetasym;"));
const allNamed: string[] = [];
for (const entry of BASIC_UNESCAPE) allNamed.push(entry.entity);
for (const entry of ISO8859_1_UNESCAPE) allNamed.push(entry.entity);
for (const entry of HTML40_EXTENDED_UNESCAPE) allNamed.push(entry.entity);
allNamed.sort();
out.push(unescape("u15_all_named", allNamed.join(" ")));
out.push(unescape("u16_lone_before", "\uD800&amp;\uDC00"));
out.push(unescape("u17_bad_numeric", "&#-1;&#+1;&# 65;&#xG;&#12a;&#xZZ;"));

// ---- TextProjection ----
out.push(page("p01_new", snapshot(new TextProjection(5))));
{
  const p = new TextProjection(6);
  p.replace(1, 4, 2);
  out.push(page("p02_replace", snapshot(p)));
}
{
  const p = new TextProjection(6);
  p.replace(2, 5, 3, false);
  out.push(page("p03_replace_no_inherit", snapshot(p)));
}
{
  const p = new TextProjection(6);
  p.replaceEdits([new TextProjectionEdit(1, 3, 2), new TextProjectionEdit(4, 4, 1)]);
  out.push(page("p04_replace_list", snapshot(p)));
}
{
  const p = new TextProjection(6);
  p.rebuild([new TextProjectionPiece(0, 2), new TextProjectionPiece(2, 4, 3), new TextProjectionPiece(4, 6)]);
  out.push(page("p05_rebuild", snapshot(p)));
}
out.push(page("p06_slice", snapshot(new TextProjection(10).slice(2, 7))));
{
  const p = new TextProjection(10);
  p.join([p.slice(0, 3), p.slice(5, 7)], 2, 1);
  out.push(page("p07_join", snapshot(p)));
}
{
  const p = new TextProjection(4);
  const ok: boolean = p.bindWhitespace("a\u3000 b", "a b");
  out.push(page("p08_bind_true", snapshot(p) + ";ok=" + ok));
}
{
  const p = new TextProjection(3);
  const ok: boolean = p.bindWhitespace("a\u00a0b", "a b");
  out.push(page("p09_bind_false", snapshot(p) + ";ok=" + ok));
}
{
  const p = new TextProjection(8);
  p.replace(2, 6, 2);
  const ranges: TextRange[] = p.ranges(0, p.originLength);
  const parts: string[] = [];
  for (const range of ranges) parts.push(range.start + "-" + range.endInclusive);
  out.push(page("p10_ranges", snapshot(p) + ";ranges=" + parts.join(",")));
}
{
  const p = new TextProjection(6);
  p.replace(1, 3, 1);
  const boundaries: string[] = [];
  for (let i = 0; i <= p.originLength; i++) {
    const value: number | null = p.boundary(i);
    boundaries.push(value === null ? "null" : String(value));
  }
  out.push(page("p11_boundary", snapshot(p) + ";boundary=" + boundaries.join(",")));
}
out.push(page("p12_empty", snapshot(new TextProjection(0))));
{
  const p = new TextProjection(4);
  p.rebuild([new TextProjectionPiece(0, 1), new TextProjectionPiece(1, 3, 0), new TextProjectionPiece(3, 4)]);
  out.push(page("p13_rebuild_zero", snapshot(p)));
}
{
  const p = new TextProjection(5);
  p.replaceEdits([new TextProjectionEdit(2, 4, 1, true, true)]);
  out.push(page("p14_replace_previous", snapshot(p)));
}
{
  const p = new TextProjection(6);
  p.replace(1, 4, 2);
  const styling: TextRange[] = p.ranges(0, 6, true);
  const parts: string[] = [];
  for (const range of styling) parts.push(range.start + "-" + range.endInclusive);
  out.push(page("p15_ranges_styling", snapshot(p) + ";ranges=" + parts.join(",")));
}

// ---- replaceMapped ----
out.push(mapped("e01_group", "a1b22c", /(\d+)/, "<$1>"));
out.push(mapped("e02_whole", "a1b", /(\d)/, "[$0|$1]"));
out.push(mapped("e03_dollar_escape", "a1b", /(\d)/, "\\$1"));
out.push(mapped("e04_backslash", "a1b", /\d/, "\\\\"));
out.push(mapped("e05_named", "a1b", /(?<num>\d)/, NAMED_REPLACEMENT));
out.push(mapped("e06_unmatched", "ab", /(a)|(b)/, "$2$1"));
out.push(mapped("e07_no_match", "abc", /z/, "$1"));
out.push(mapped("e08_empty_replacement", "abc", /b/, ""));
out.push(mapped("e09_zero_width", "abc", /(?=b)/, "X"));
out.push(mapped("e10_multi_zero", "abc", /\b/, "-"));
out.push(mappedNull("n01_group", "a1b22c", /(\d+)/, "<$1>"));
out.push(mappedNull("n02_whole", "a1b", /(\d)/, "[$0|$1]"));
out.push(mappedNull("n03_dollar_escape", "a1b", /(\d)/, "\\$1"));
out.push(mappedNull("n04_backslash", "a1b", /\d/, "\\\\"));
out.push(mappedNull("n05_named", "a1b", /(?<num>\d)/, NAMED_REPLACEMENT));
out.push(mappedNull("n06_zero_width", "abc", /(?=b)/, "X"));

const golden: GoldenEntry[] = JSON.parse(readFileSync(goldenPath, "utf8")) as GoldenEntry[];
if (golden.length !== out.length) {
  throw new Error("场景数量不一致: golden=" + golden.length + " actual=" + out.length);
}
for (let i = 0; i < golden.length; i++) {
  if (golden[i].scenario !== out[i].scenario) {
    throw new Error("场景顺序/名称不一致: golden=" + golden[i].scenario + " actual=" + out[i].scenario);
  }
}
writeFileSync(actualPath, JSON.stringify(out) + "\n", "utf8");
console.log("replay-batch1: " + out.length + " 个场景 -> " + actualPath);
