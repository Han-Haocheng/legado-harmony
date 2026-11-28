// 与 harness/Main.java 的 12 个场景、132 项逐条对应；同一 scenario 的页面追加进同一个 pages。
import {
  collapsePathDots, defaultIfNull, defaultIfNullValue, endsWithIgnoreCase, formatHtml,
  hashCodeValues, isBlank, isEmpty, isNotBlank, reprOf, startsWithIgnoreCase, stringEquals,
  substringAfter, substringAfterLast, substringBefore, substringBeforeLast, toStringPairs,
} from "./epubStringUtil.ts";

interface Page { text: string }
interface Scenario { scenario: string; pages: Page[] }

const scenarios: Scenario[] = [];
let rows: string[] = [];
let current: string = "";

function flush(): void {
  if (current === "") {
    return;
  }
  scenarios.push({ scenario: current, pages: rows.map((text: string): Page => ({ text })) });
  rows = [];
}

function scenario(name: string): void {
  flush();
  current = name;
}

function page(label: string, value: string): void {
  rows.push(label + "=" + value);
}

const repr = (v: string | null): string => reprOf(v);

// s1 collapsePathDots
scenario("s1_collapse_path_dots");
const paths: string[] = [
  "X/foo/../Y", "a//b", ".", "/a/b/../c/", "a/b/", "/", "",
  "..", "a/./b", "//a", "a/b/../../c", "/a/", "a/b/c", "x/././y",
  "a/b/c/../d", "a/../b", "/a/../b", "a/", "/a", "a//", "a/./",
];
for (const p of paths) {
  page("collapse(" + repr(p) + ")", repr(collapsePathDots(p)));
}

// s2 isBlank / isNotBlank
scenario("s2_is_blank");
const blanks: (string | null)[] = [null, "", " ", "\t\n", "  x  ", "\u00a0", "\u3000", "\u001c", "x", "\u000b\f\r"];
for (const t of blanks) {
  page("isBlank(" + repr(t) + ")", String(isBlank(t)));
  page("isNotBlank(" + repr(t) + ")", String(isNotBlank(t)));
}

// s3 isEmpty
scenario("s3_is_empty");
const empties: (string | null)[] = [null, "", " ", "a", "\u00a0"];
for (const t of empties) {
  page("isEmpty(" + repr(t) + ")", String(isEmpty(t)));
}

// s4 endsWithIgnoreCase
scenario("s4_ends_with_ignore_case");
const ends: (string | null)[][] = [
  ["books", "books"], ["books", "ks"], ["books", "KS"], ["books", ""],
  ["", ""], ["", "x"], ["a", "abc"], ["aBcDe", "CDE"], ["中文书", "书"],
  ["abc", "abcd"], ["a", "A"], [null, "a"], ["a", null],
];
for (const e of ends) {
  page("ends(" + repr(e[0]) + "," + repr(e[1]) + ")", String(endsWithIgnoreCase(e[0], e[1])));
}

// s5 startsWithIgnoreCase
scenario("s5_starts_with_ignore_case");
const starts: (string | null)[][] = [
  ["books", "boo"], ["books", "BOO"], ["books", ""], ["", ""],
  ["", "x"], ["a", "abc"], ["aBcDe", "abc"], ["中文书", "中"],
  ["abc", "abcd"], ["a", "A"], [null, "a"], ["a", null],
];
for (const e of starts) {
  page("starts(" + repr(e[0]) + "," + repr(e[1]) + ")", String(startsWithIgnoreCase(e[0], e[1])));
}

// s6 defaultIfNull
scenario("s6_default_if_null");
page("default1(null)", repr(defaultIfNull(null)));
page("default1(x)", repr(defaultIfNull("x")));
page("default2(null,null)", repr(defaultIfNullValue(null, null)));
page("default2(null,d)", repr(defaultIfNullValue(null, "d")));
page("default2(x,d)", repr(defaultIfNullValue("x", "d")));

// s7 equals
scenario("s7_equals");
page("eq(null,null)", String(stringEquals(null, null)));
page("eq(null,empty)", String(stringEquals(null, "")));
page("eq(a,null)", String(stringEquals("a", null)));
page("eq(a,a)", String(stringEquals("a", "a")));
page("eq(a,b)", String(stringEquals("a", "b")));

// s8 toString
scenario("s8_to_string");
page("toString(emptyArray)", toStringPairs([]));
page("toString(k,v)", toStringPairs(["k", "v"]));
page("toString(a,1,b,null,c)", toStringPairs(["a", 1, "b", null, "c"]));
page("toString(null,null)", toStringPairs([null, null]));
page("toString(k,obj)", toStringPairs(["k", 7]));

// s9 hashCode
scenario("s9_hash_code");
page("hash(emptyArray)", String(hashCodeValues([])));
page("hash(a)", String(hashCodeValues(["a"])));
page("hash(a,b)", String(hashCodeValues(["a", "b"])));
page("hash(null)", String(hashCodeValues([null])));
page("hash('中文','abc')", String(hashCodeValues(["中文", "abc"])));
page("hash('')", String(hashCodeValues([""])));

// s10 substringBefore / BeforeLast
scenario("s10_substring_before");
const seps: string[] = ["a/b/c", "abc", "", "/abc", "abc/", "a/b/c/d"];
for (const t of seps) {
  page("before(" + repr(t) + ")", repr(substringBefore(t, "/")));
  page("beforeLast(" + repr(t) + ")", repr(substringBeforeLast(t, "/")));
}
page("before(null)", repr(substringBefore(null, "/")));

// s11 substringAfter / AfterLast
scenario("s11_substring_after");
for (const t of seps) {
  page("after(" + repr(t) + ")", repr(substringAfter(t, "/")));
  page("afterLast(" + repr(t) + ")", repr(substringAfterLast(t, "/")));
}
page("after(null)", repr(substringAfter(null, "/")));
page("afterLast(null)", repr(substringAfterLast(null, "/")));

// s12 formatHtml
scenario("s12_format_html");
const htmls: string[] = [
  "hello",
  "  hello  \n\nworld",
  "<img src=\"a.jpg\"/>",
  "<IMG SRC='a.jpg'>",
  "text\n<img src=\"b.png\" />\nmore",
  "\t \n  ",
  "<img src=a>",
  "a\r\nb",
  "a\rb",
  "  <img src=\"c.png\">  ",
  "<img\nsrc=\"d.png\">",
  "",
  "p1\n\np2\n\np3",
];
for (const h of htmls) {
  page("format(" + repr(h) + ")", repr(formatHtml(h)));
}

flush();
process.stdout.write(JSON.stringify(scenarios));
