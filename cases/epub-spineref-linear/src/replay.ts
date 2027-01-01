// 与 harness/Main.java 的 4 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
import { MediaTypes, Resource, SpineReference } from "./epubSpineRefLinear.ts";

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

function text(v: string | null): string {
  return v === null ? "null" : v;
}

// s1
scenario("s1_linear_default_and_set");
const r1 = new Resource("chapter1.xhtml");
const sr1 = new SpineReference(r1);
page("s1.linear.default", boolText(sr1.isLinear()));
sr1.setLinear(false);
page("s1.linear.afterSetFalse", boolText(sr1.isLinear()));
sr1.setLinear(true);
page("s1.linear.afterSetTrue", boolText(sr1.isLinear()));

// s2
scenario("s2_explicit_linear");
const r2 = new Resource("id2", [], "chap2.xhtml", MediaTypes.XHTML);
const sr2 = new SpineReference(r2, false);
page("s2.linear.false", boolText(sr2.isLinear()));
const sr3 = new SpineReference(r2, true);
page("s2.linear.true", boolText(sr3.isLinear()));

// s3
scenario("s3_getset_resource");
const got = sr3.getResource();
page("s3.href", text(got.getHref()));
page("s3.id", text(got.getId()));
const r4 = new Resource("id4", [], "chap4.xhtml", MediaTypes.XHTML);
sr3.setResource(r4);
page("s3.afterHref", text(sr3.getResource().getHref()));

// s4
scenario("s4_multiple_refs");
const ra = new Resource("a.xhtml");
const rb = new Resource("b.xhtml");
const sra = new SpineReference(ra);
const srb = new SpineReference(rb, false);
page("s4.a.linear", boolText(sra.isLinear()));
page("s4.b.linear", boolText(srb.isLinear()));
page("s4.a.href", text(sra.getResource().getHref()));
page("s4.b.href", text(srb.getResource().getHref()));
sra.setLinear(false);
srb.setLinear(true);
page("s4.a.linear.after", boolText(sra.isLinear()));
page("s4.b.linear.after", boolText(srb.isLinear()));

flush();
process.stdout.write(JSON.stringify(scenarios));
