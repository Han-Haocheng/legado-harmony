// 与 harness/Main.java 的 4 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
import {
  ManifestItemProperties, ManifestItemRefProperties,
  IllegalArgumentException,
} from "./epubManifestProps.ts";
import type { ManifestProperties } from "./epubManifestProps.ts";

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

function enumName(value: { name(): string } | null): string {
  return value === null ? "<null>" : value.name();
}

function nameOf(p: ManifestProperties | null): string {
  return p === null ? "<null>" : p.getName();
}

function exceptionName(e: unknown): string {
  if (e instanceof IllegalArgumentException) {
    return "IllegalArgumentException";
  }
  return "RuntimeException";
}

// s1
scenario("s1_item_props_values");
for (const p of ManifestItemProperties.values()) {
  page("item." + enumName(p) + ".name", nameOf(p));
}

// s2
scenario("s2_ref_props_values");
for (const p of ManifestItemRefProperties.values()) {
  page("ref." + enumName(p) + ".name", nameOf(p));
}

// s3
scenario("s3_value_of");
page("item.COVER_IMAGE", enumName(ManifestItemProperties.valueOf("COVER_IMAGE")));
page("item.SCRIPTED", enumName(ManifestItemProperties.valueOf("SCRIPTED")));
page("ref.PAGE_SPREAD_LEFT", enumName(ManifestItemRefProperties.valueOf("PAGE_SPREAD_LEFT")));
try {
  ManifestItemProperties.valueOf("NOPE");
  page("item.NOPE", "no-exception");
} catch (e: unknown) {
  page("item.NOPE", exceptionName(e));
}

// s4
scenario("s4_interface_polymorphism");
const all: ManifestProperties[] = [
  ManifestItemProperties.COVER_IMAGE,
  ManifestItemProperties.NAV,
  ManifestItemRefProperties.PAGE_SPREAD_RIGHT,
];
const classNames: string[] = ["ManifestItemProperties", "ManifestItemProperties", "ManifestItemRefProperties"];
for (let i: number = 0; i < all.length; i++) {
  page("poly." + classNames[i], nameOf(all[i]));
}
page("poly.ordinal.COVER_IMAGE", String(ManifestItemProperties.COVER_IMAGE.ordinal));
page("poly.ordinal.PAGE_SPREAD_RIGHT", String(ManifestItemRefProperties.PAGE_SPREAD_RIGHT.ordinal));

flush();
process.stdout.write(JSON.stringify(scenarios));
