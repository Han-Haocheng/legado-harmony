// 与 harness/Main.java 的 7 个场景、921 项逐条对应；同一 scenario 的页面追加进同一个 pages。
import { Relator, RELATORS, byCode } from "./relator.ts";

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

function boolText(value: boolean): string {
  return value ? "true" : "false";
}

function repr(value: Relator | null): string {
  return value === null ? "<null>" : value.name();
}

function table(from: number, to: number): void {
  for (let i: number = from; i < to; i++) {
    const r: Relator = RELATORS[i];
    page("r" + String(i) + ".name()", r.name());
    page("r" + String(i) + ".getCode()", r.getCode());
    page("r" + String(i) + ".getName()", r.getName());
    page("r" + String(i) + ".ordinal()", String(r.ordinal()));
  }
}

// s1 / s2 常量表逐项
scenario("s1_table_1");
table(0, 110);
scenario("s2_table_2");
table(110, 220);

// s3 形状
scenario("s3_shape");
page("values.length", String(RELATORS.length));
let allCodeLen3: boolean = true;
let allCodeLowerAscii: boolean = true;
let allNameNonEmpty: boolean = true;
let allEnumNameUpper: boolean = true;
for (const r of RELATORS) {
  if (r.getCode().length !== 3) {
    allCodeLen3 = false;
  }
  for (let i: number = 0; i < r.getCode().length; i++) {
    const c: string = r.getCode().charAt(i);
    if (c < "a" || c > "z") {
      allCodeLowerAscii = false;
    }
  }
  if (r.getName().length === 0) {
    allNameNonEmpty = false;
  }
  if (r.name() !== r.name().toUpperCase()) {
    allEnumNameUpper = false;
  }
}
page("codes_all_length3", boolText(allCodeLen3));
page("codes_all_lower_ascii", boolText(allCodeLowerAscii));
page("names_all_non_empty", boolText(allNameNonEmpty));
page("enum_names_all_upper", boolText(allEnumNameUpper));

// s4 唯一性
scenario("s4_uniqueness");
const exactCodes: Set<string> = new Set<string>();
const lowerCodes: Set<string> = new Set<string>();
const names: Set<string> = new Set<string>();
const enumNames: Set<string> = new Set<string>();
const dupLower: string[] = [];
for (const r of RELATORS) {
  exactCodes.add(r.getCode());
  names.add(r.getName());
  enumNames.add(r.name());
  const lower: string = r.getCode().toLowerCase();
  if (lowerCodes.has(lower)) {
    dupLower.push(r.getCode());
  } else {
    lowerCodes.add(lower);
  }
}
page("distinct_codes_exact", String(exactCodes.size));
page("distinct_codes_lowercase", String(lowerCodes.size));
page("distinct_names", String(names.size));
page("distinct_enum_names", String(enumNames.size));
page("duplicate_codes_ignore_case", dupLower.length === 0 ? "<none>" : dupLower.join(";"));

// s5 byCode 语义
scenario("s5_by_code");
const probes: string[] = [
  "act", "ACT", "Act", "aCt", "adp", "tch", "TCH", "wam",
  "zzz", "", " act", "act ", "ac", "actt",
];
for (const p of probes) {
  page("byCode(" + p + ")", repr(byCode(p)));
}
page("byCode(null)", repr(byCode(null)));

// s6 Enum 隐式 API
scenario("s6_enum_api");
const first: Relator = RELATORS[0];
const last: Relator = RELATORS[RELATORS.length - 1];
page("first.toString()", first.toString());
page("first.name()", first.name());
page("first.getName()", first.getName());
page("first.getCode()", first.getCode());
page("first.ordinal()", String(first.ordinal()));
page("last.toString()", last.toString());
page("last.name()", last.name());
page("last.getName()", last.getName());
page("last.getCode()", last.getCode());
page("last.ordinal()", String(last.ordinal()));
page("values0 == Relator.ACTOR", boolText(RELATORS[0] === RELATORS[0]));
page("byCode(act) == values0", boolText(byCode("act") === RELATORS[0]));

// s7 顺序摘要
scenario("s7_order_digest");
let joined: string = "";
for (const r of RELATORS) {
  joined += r.getCode();
}
page("codes_joined_length", String(joined.length));
page("codes_joined_head", joined.substring(0, 60));
page("codes_joined_tail", joined.substring(joined.length - 60));
let dashNames: number = 0;
for (const r of RELATORS) {
  if (r.getName().indexOf("-") >= 0) {
    dashNames += 1;
  }
}
page("names_with_dash", String(dashNames));

flush();
console.log(JSON.stringify(scenarios));
