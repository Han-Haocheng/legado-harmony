// 与 harness/Main.java 的 5 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
import { encode, encodeDefault } from "./epubUrlEncodeUtil.ts";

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

// s1
scenario("s1_charset_classes");
const marks: string = "-_.!~*'()";
const reversed: string = ";/?:@&=+$,#";
for (let i: number = 0; i < marks.length; i++) {
  const one: string = marks.charAt(i);
  page("mark." + one, encode(one));
}
for (let i: number = 0; i < reversed.length; i++) {
  const one: string = reversed.charAt(i);
  page("rev." + one, encode(one));
}
page("space", encode(" "));
page("percent", encode("%"));
page("alnum", encode("azAZ09"));

// s2
scenario("s2_cjk");
page("zh-book", encode("书"));
page("zh-src", encode("书籍"));
page("mixed", encode("a书b"));

// s3
scenario("s3_surrogate_pair");
page("emoji", encode("\uD83D\uDE00"));
page("emoji-plus", encode("a\uD83D\uDE00b"));

// s4
scenario("s4_nochange_shortcut");
const safe: string = "abcXYZ018-_.!~*()";
const encoded: string = encode(safe);
page("sameRef", String(encoded === safe));
page("value", encoded);
page("empty", encode(""));

// s5
scenario("s5_default_utf8");
page("oneArg", encodeDefault("书 %"));
page("twoArg", encode("书 %", "UTF-8"));

flush();
process.stdout.write(JSON.stringify(scenarios));
