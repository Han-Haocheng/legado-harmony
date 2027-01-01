// 与 harness/Main.java 的 5 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
import {
  GuideReference, MediaTypes, Resource, TitledResourceReference,
} from "./epubGuideRefChain.ts";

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

// s1
scenario("s1_type_constants");
page("COVER", GuideReference.COVER);
page("TITLE_PAGE", GuideReference.TITLE_PAGE);
page("TOC", GuideReference.TOC);
page("INDEX", GuideReference.INDEX);
page("GLOSSARY", GuideReference.GLOSSARY);
page("ACKNOWLEDGEMENTS", GuideReference.ACKNOWLEDGEMENTS);
page("BIBLIOGRAPHY", GuideReference.BIBLIOGRAPHY);
page("COLOPHON", GuideReference.COLOPHON);
page("COPYRIGHT_PAGE", GuideReference.COPYRIGHT_PAGE);
page("DEDICATION", GuideReference.DEDICATION);
page("EPIGRAPH", GuideReference.EPIGRAPH);
page("FOREWORD", GuideReference.FOREWORD);
page("LOI", GuideReference.LOI);
page("LOT", GuideReference.LOT);
page("NOTES", GuideReference.NOTES);
page("PREFACE", GuideReference.PREFACE);
page("TEXT", GuideReference.TEXT);

// s2
scenario("s2_type_normalization");
const r1 = new Resource("ch1.xhtml");
const g1 = new GuideReference(r1, "Cover", "封面");
page("g1.type", str(g1.getType()));
page("g1.title", str(g1.getTitle()));
const g2 = new GuideReference(r1, "TOC", "目录");
page("g2.type", str(g2.getType()));
const g3 = new GuideReference(r1, "", null);
page("g3.type.blank", str(g3.getType()));
const g4 = new GuideReference(r1, "   ", null);
page("g4.type.spaces", str(g4.getType()));
const g5 = new GuideReference(r1, null, null);
page("g5.type.null", str(g5.getType()));

// s3
scenario("s3_ctor_and_settype");
const g6 = new GuideReference(r1);
page("g6.type", str(g6.getType()));
page("g6.title", str(g6.getTitle()));
const g7 = new GuideReference(r1, "título");
page("g7.title", str(g7.getTitle()));
page("g7.type", str(g7.getType()));
g7.setType("Text");
page("g7.type.after", str(g7.getType()));

// s4
scenario("s4_complete_href");
const r2 = new Resource("id2", [], "chapter2.xhtml", MediaTypes.XHTML);
const g8 = new GuideReference(r2, "TOC", "目录2", "sect-1");
page("g8.completeHref", str(g8.getCompleteHref()));
page("g8.fragmentId", str(g8.getFragmentId()));
const g9 = new GuideReference(r2, null, "目录2b");
page("g9.completeHref", str(g9.getCompleteHref()));
page("g9.fragmentId", str(g9.getFragmentId()));

// s5
scenario("s5_title_writeback");
const r3 = new Resource("id3", [], "chapter3.xhtml", MediaTypes.XHTML);
const t1: TitledResourceReference = new GuideReference(r3, null, "第三章");
const got = t1.getResource();
page("t1.res.title", str(got.getTitle()));
page("t1.res.href", str(got.getHref()));
t1.setResource(r2, "frag-x");
page("t1.after.href", str(t1.getResource().getHref()));
page("t1.after.frag", str(t1.getFragmentId()));
const t2: TitledResourceReference = new GuideReference(null, null, null);
page("t2.res", str(t2.getResource()));

flush();
process.stdout.write(JSON.stringify(scenarios));
