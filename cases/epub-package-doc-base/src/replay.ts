// 与 harness/Main.java 的 1 个场景逐条对应。
import { PackageDocumentBase } from "./epubPackageDocBase.ts";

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

scenario("s1_public_constants");
page("BOOK_ID_ID", PackageDocumentBase.BOOK_ID_ID);
page("NAMESPACE_OPF", PackageDocumentBase.NAMESPACE_OPF);
page("NAMESPACE_DUBLIN_CORE", PackageDocumentBase.NAMESPACE_DUBLIN_CORE);
page("PREFIX_DUBLIN_CORE", PackageDocumentBase.PREFIX_DUBLIN_CORE);
page("PREFIX_OPF", "[" + PackageDocumentBase.PREFIX_OPF + "]");
page("version", PackageDocumentBase.version);
page("dateFormat", PackageDocumentBase.dateFormat);

flush();
process.stdout.write(JSON.stringify(scenarios));
