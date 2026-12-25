// 与 harness/Main.java 的 4 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
import { Date, Event, IllegalArgumentException, formatDay } from "./epubDateEvent.ts";
import type { JsDate } from "./epubDateEvent.ts";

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

function str(v: { toString(): string } | string | null): string {
  if (v === null) {
    return "<null>";
  }
  return v.toString();
}

function exceptionName(e: unknown): string {
  if (e instanceof IllegalArgumentException) {
    return "IllegalArgumentException";
  }
  return "RuntimeException";
}

// s1
scenario("s1_event_enum");
for (const e of Event.values()) {
  page("event." + e.name(), e.toString());
}
page("fromValue.publication", str(Event.fromValue("publication")));
page("fromValue.modification", str(Event.fromValue("modification")));
page("fromValue.creation", str(Event.fromValue("creation")));
page("fromValue.other", str(Event.fromValue("other")));
page("fromValue.null", str(Event.fromValue(null)));

// s2
scenario("s2_string_ctors");
const d1 = Date.of("2021-07-01");
page("d1.value", str(d1.getValue()));
page("d1.event", str(d1.getEvent()));
page("d1.toString", str(d1.toString()));
const d2 = Date.ofEvent("2021-07-02", Event.MODIFICATION);
page("d2.value", str(d2.getValue()));
page("d2.event", str(d2.getEvent()));
page("d2.toString", str(d2.toString()));
const d3 = Date.ofStringEvent("2021-07-03", "creation");
page("d3.value", str(d3.getValue()));
page("d3.event", str(d3.getEvent()));
page("d3.toString", str(d3.toString()));
const d4 = Date.ofStringEvent("2021-07-04", "unknown-event");
page("d4.value", str(d4.getValue()));
page("d4.event", str(d4.getEvent()));
page("d4.toString", str(d4.toString()));

// s3
scenario("s3_date_ctors");
const fixed: JsDate = new globalThis.Date(2020, 2, 5, 0, 0, 0);
const d5 = Date.ofJsDate(fixed);
page("d5.value", str(d5.getValue()));
page("d5.event", str(d5.getEvent()));
page("d5.toString", str(d5.toString()));
const d6 = Date.ofJsDateEvent(fixed, Event.PUBLICATION);
page("d6.value", str(d6.getValue()));
page("d6.event", str(d6.getEvent()));
page("d6.toString", str(d6.toString()));
const d7 = Date.ofJsDateString(fixed, "modification");
page("d7.value", str(d7.getValue()));
page("d7.event", str(d7.getEvent()));
page("d7.toString", str(d7.toString()));

// s4
scenario("s4_mutation_and_check");
const d8 = Date.of("2022-01-01");
page("d8.event.before", str(d8.getEvent()));
d8.setEvent(Event.CREATION);
page("d8.event.after", str(d8.getEvent()));
page("d8.toString.after", str(d8.toString()));
try {
  Date.of(null as unknown as string);
  page("d8.nullString", "no-exception");
} catch (e: unknown) {
  page("d8.nullString", exceptionName(e));
}

flush();
process.stdout.write(JSON.stringify(scenarios));
