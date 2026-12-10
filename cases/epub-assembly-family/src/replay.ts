// 与 harness/Main.java 的 10 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
// 本文件不进 adapt-arkts（inline object type 会假红），adapt 只吃 src/store-only/。
import {
  Guide,
  GuideReference,
  javaHashMapOrder,
  MediaType,
  MediaTypes,
  Resource,
  ResourceReference,
  Resources,
  Spine,
  SpineReference,
  TOCReference,
  TableOfContents,
} from "./epubAssemblyFamily.ts";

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

function page(label: string, value: string | number | boolean | null): void {
  rows.push(label + "=" + String(value));
}

const repr = (v: string | null): string => (v === null ? "<null>" : v);

/** 确定性遍历：javaHashMapOrder 模拟器重排 resources（与 harness 的 dumpResources 同一规则）。 */
function dumpResources(resources: Resources): Resource[] {
  const map: Map<string, Resource> = resources.getResourceMap();
  const keys: string[] = Array.from(map.keys());
  const orderedKeys: string[] = javaHashMapOrder(keys, (k: string): string => k);
  const ordered: Resource[] = [];
  for (const key of orderedKeys) {
    ordered.push(map.get(key) as Resource);
  }
  return ordered;
}

function dumpHrefs(resources: Resources): string {
  const parts: string[] = [];
  for (const r of dumpResources(resources)) {
    parts.push(r.getHref() + "(" + repr(r.getId()) + ")");
  }
  return parts.join("|");
}

function dumpPos(resources: Resources, target: Resource): number {
  return dumpResources(resources).indexOf(target);
}

// s1 add + id/href 自动修复
scenario("s1_add_and_fix_id");
const res1: Resources = new Resources();
res1.add(new Resource(null, "", "text/chapter1.xhtml", MediaTypes.XHTML));
res1.add(new Resource(null, "", "images/cover.jpg", MediaTypes.JPG));
res1.add(new Resource(null, "", "text/chapter2.xhtml", MediaTypes.XHTML));
const dup: Resource = new Resource(null, "", "text/chapter3.xhtml", MediaTypes.XHTML);
dup.setId("chapter1");
res1.add(dup);
const bad: Resource = new Resource(null, "", "style.css", MediaTypes.CSS);
bad.setId("1style");
res1.add(bad);
page("dump", dumpHrefs(res1));
page("size", res1.size());
page("containsId.chapter1", res1.containsId("chapter1"));
page("containsId.blank", res1.containsId(""));
page("containsId.null", res1.containsId(null));

// s2 href 自动生成
scenario("s2_fix_href_generated");
const res2: Resources = new Resources();
const img: Resource = new Resource(null, "", null, MediaTypes.JPG);
res2.add(img);
const img2: Resource = new Resource(null, "", null, MediaTypes.PNG);
res2.add(img2);
const item: Resource = new Resource(null, "", null, MediaTypes.XHTML);
res2.add(item);
page("img.href", repr(img.getHref()));
page("img.id", repr(img.getId()));
page("img2.href", repr(img2.getHref()));
page("item.href", repr(item.getHref()));
page("dump", dumpHrefs(res2));
const noMtNoHref: Resource = new Resource(null, "", null, null);
try {
  res2.add(noMtNoHref);
  page("noMtNoHref", "no-exception");
} catch (e) {
  page("noMtNoHref", "IAE:" + (e instanceof Error ? e.message : String(e)));
}

// s3 查找族
scenario("s3_lookups");
const res3: Resources = new Resources();
res3.add(new Resource("chap1", "", "c1.xhtml", MediaTypes.XHTML));
const b3: Resource = res3.add(new Resource("chap2", "", "c2.xhtml", MediaTypes.XHTML));
b3.setProperties("nav");
page("getById.chap1", repr((res3.getById("chap1") as Resource).getHref()));
page("getById.missing", repr(res3.getById("zzz") === null ? null : "found"));
page("getById.blank", repr(res3.getById("") === null ? null : "found"));
page("getByHref.frag", repr((res3.getByHref("c1.xhtml#frag") as Resource).getHref()));
page("getByHref.missing", repr(res3.getByHref("zzz.xhtml") === null ? null : "found"));
page("getByIdOrHref.id", repr((res3.getByIdOrHref("chap2") as Resource).getHref()));
page("getByIdOrHref.href", repr((res3.getByIdOrHref("c1.xhtml") as Resource).getHref()));
page("getByProperties.nav", repr((res3.getByProperties("nav") as Resource).getHref()));
page("getByProperties.missing", repr(res3.getByProperties("zzz") === null ? null : "found"));
const removed: Resource | null = res3.remove("c1.xhtml");
page("remove", repr(removed === null ? null : removed.getHref()));
page("afterRemove.dump", dumpHrefs(res3));
page("afterRemove.getByIdOrHref", repr(res3.getByIdOrHref("chap1") === null ? null : "found"));
page("isEmpty", res3.isEmpty());
page("size", res3.size());

// s4 notContainsByHref / containsByHref
scenario("s4_contains_by_href");
const res4: Resources = new Resources();
res4.add(new Resource("chap1", "", "c1.xhtml", MediaTypes.XHTML));
page("notContains.exact", res4.notContainsByHref("c2.xhtml"));
page("notContains.frag", res4.notContainsByHref("c1.xhtml#x"));
page("contains.exact", res4.containsByHref("c1.xhtml"));
page("notContains.blank", res4.notContainsByHref(""));
page("notContains.null", res4.notContainsByHref(null));

// s5 media type 查找族
scenario("s5_mediatype_queries");
const res5: Resources = new Resources();
res5.add(new Resource("i1", "", "a.jpg", MediaTypes.JPG));
res5.add(new Resource("i2", "", "b.png", MediaTypes.PNG));
res5.add(new Resource("i3", "", "c.jpg", MediaTypes.JPG));
res5.add(new Resource("t1", "", "d.xhtml", MediaTypes.XHTML));
page("findFirst.jpg", repr((res5.findFirstResourceByMediaType(MediaTypes.JPG) as Resource).getHref()));
page("findFirstStatic.png", repr((Resources.findFirstResourceByMediaType(res5.getAll(), MediaTypes.PNG) as Resource).getHref()));
page("findFirst.missing", repr(res5.findFirstResourceByMediaType(MediaTypes.MP3) === null ? null : "found"));
page("findFirstStatic.empty", repr(Resources.findFirstResourceByMediaType([], MediaTypes.JPG) === null ? null : "found"));
let byType: string = "";
for (const r of res5.getResourcesByMediaType(MediaTypes.JPG)) {
  byType += dumpPos(res5, r) + ",";
}
page("byMediaType.jpg", byType);
let byTypes: string = "";
for (const r of res5.getResourcesByMediaTypes([MediaTypes.JPG, MediaTypes.PNG])) {
  byTypes += dumpPos(res5, r) + ",";
}
page("byMediaTypes.jpgpng", byTypes);
page("byMediaType.null", res5.getResourcesByMediaType(null).length);
page("byMediaTypes.null", res5.getResourcesByMediaTypes(null).length);
page("allHrefs", dumpHrefs(res5));

// s6 data-URI getByHref
scenario("s6_data_uri");
const res6: Resources = new Resources();
const dataRes: Resource = res6.getByHref("data:image/png;base64,aGVsbG8=") as Resource;
page("dataUri.href", repr(dataRes.getHref()));
page("dataUri.hrefIsNull", dataRes.getHref() === null);
page("dataUri.mediaType", (dataRes.getMediaType() as MediaType).getName());
page("dataUri.defaultExtension", (dataRes.getMediaType() as MediaType).getDefaultExtension());
page("dataUri.data", dataRes.getData());
page("dataUri.size", dataRes.getSize());
page("dataUri.regularFallback", repr(res6.getByHref("data-no-match") === null ? null : "found"));
page("dataUri.blank", repr(res6.getByHref("") === null ? null : "found"));

// s7 Spine
scenario("s7_spine");
const toc7: TableOfContents = new TableOfContents();
const r7a: Resource = new Resource("s1", "", "s1.xhtml", MediaTypes.XHTML);
const r7b: Resource = new Resource("s2", "", "s2.xhtml", MediaTypes.XHTML);
const r7c: Resource = new Resource(null, "", "s3.xhtml", MediaTypes.XHTML);
toc7.addSection(r7a, ["Chapter 1"]);
toc7.addSection(r7b, ["Chapter 2"]);
toc7.addSection(r7c, ["Chapter 3"]);
const spine7: Spine = new Spine(toc7);
page("size", spine7.size());
page("isEmpty", spine7.isEmpty());
page("getResource.0", repr((spine7.getResource(0) as Resource).getHref()));
page("getResource.2", repr((spine7.getResource(2) as Resource).getHref()));
page("getResource.-1", repr(spine7.getResource(-1) === null ? null : "found"));
page("getResource.3", repr(spine7.getResource(3) === null ? null : "found"));
page("findFirst.s2", spine7.findFirstResourceById("s2"));
page("findFirst.missing", spine7.findFirstResourceById("zz"));
page("findFirst.blank", spine7.findFirstResourceById(""));
page("findFirst.null", spine7.findFirstResourceById(null));
const ref0: SpineReference = spine7.getSpineReferences()[0];
page("ref0.linear", ref0.isLinear());
ref0.setLinear(false);
page("ref0.linearAfter", ref0.isLinear());
page("ref0.resourceId", repr(ref0.getResourceId()));
page("index.byResource", spine7.getResourceIndex(spine7.getResource(1) as Resource));
page("index.byHref", spine7.getResourceIndex("s3.xhtml"));
page("index.byHrefMissing", spine7.getResourceIndex("zz.xhtml"));
page("index.byBlank", spine7.getResourceIndex(""));
page("index.byNullResource", spine7.getResourceIndex(null as unknown as Resource));
const emptySpine: Spine = new Spine();
page("empty.isEmpty", emptySpine.isEmpty());
emptySpine.addResource(r7a);
page("empty.afterAdd.size", emptySpine.size());
const listSpine: Spine = new Spine(new Array<SpineReference>());
listSpine.addSpineReference(new SpineReference(r7b, false));
page("list.size", listSpine.size());
page("list.linear", String(listSpine.getSpineReferences()[0].isLinear()));
page("list.setRef.size", listSpine.getSpineReferences().length);
const tocSpine: Spine = new Spine(new TableOfContents());
tocSpine.setTocResource(r7a);
page("tocResource", repr((tocSpine.getTocResource() as Resource).getHref()));

// s8 Guide
scenario("s8_guide");
const guide: Guide = new Guide();
const g1: Resource = new Resource("g1", "", "g1.xhtml", MediaTypes.XHTML);
const g2: Resource = new Resource("g2", "", "g2.xhtml", MediaTypes.XHTML);
const g3: Resource = new Resource("g3", "", "g3.xhtml", MediaTypes.XHTML);
page("empty.coverPage", repr(guide.getCoverPage() === null ? null : "found"));
guide.addReference(new GuideReference(g1, GuideReference.TEXT, "Text"));
page("afterText.coverPage", repr(guide.getCoverPage() === null ? null : (guide.getCoverPage() as Resource).getHref()));
guide.setCoverPage(g2);
page("afterSetCover.coverPage", repr((guide.getCoverPage() as Resource).getHref()));
page("afterSetCover.index0", repr(guide.getReferences()[0].getType()));
page("afterSetCover.title", repr(guide.getReferences()[0].getTitle()));
page("coverReference.type", repr((guide.getCoverReference() as GuideReference).getType()));
guide.setCoverPage(g3);
page("afterSecondSet.size", guide.getReferences().length);
page("afterSecondSet.coverPage", repr((guide.getCoverPage() as Resource).getHref()));
let types: string = "";
for (const gr of guide.getGuideReferencesByType("COVER")) {
  types += (gr.getResource() as Resource).getHref() + ",";
}
page("byType.cover", types);
page("byType.caseInsensitive", guide.getGuideReferencesByType("cOvEr").length);
page("byType.missing", guide.getGuideReferencesByType("glossary").length);
const titleRef: GuideReference = new GuideReference(g1, "Title-Page", "Title Page");
page("typeLowered", repr(titleRef.getType()));
const blankTypeRef: GuideReference = new GuideReference(g1, "", "T");
page("typeBlank", repr(blankTypeRef.getType()));
const nullTypeRef: GuideReference = new GuideReference(g1, null, "T2");
page("typeNull", repr(nullTypeRef.getType()));
page("typeConst.cover", GuideReference.COVER);
page("typeConst.loi", GuideReference.LOI);
page("defaultCoverTitle", Guide.DEFAULT_COVER_TITLE);
const refs8: GuideReference[] = [new GuideReference(g1, GuideReference.INDEX, "Index")];
guide.setReferences(refs8);
page("afterSetReferences.size", guide.getReferences().length);
page("afterSetReferences.coverPage", repr(guide.getCoverPage() === null ? null : "found"));

// s9 TableOfContents 装配面
scenario("s9_toc_assembly");
const toc9: TableOfContents = new TableOfContents();
const t9a: Resource = new Resource("t1", "", "t1.xhtml", MediaTypes.XHTML);
const t9b: Resource = new Resource("t2", "", "t2.xhtml", MediaTypes.XHTML);
const t9c: Resource = new Resource("t3", "", "t3.xhtml", MediaTypes.XHTML);
toc9.addSection(t9a, ["Part 1", "Chapter 1"]);
toc9.addSection(t9b, ["Part 1", "Chapter 2"]);
toc9.addSection(t9c, ["Part 2"]);
page("size", toc9.size());
page("depth", toc9.calculateDepth());
page("uniqueResources", toc9.getAllUniqueResources().map((r: Resource): string => r.getHref() as string).join(",") + ",");
const added: TOCReference = toc9.addTOCReference(new TOCReference("Solo", t9a, "frag1"));
page("added.title", repr(added.getTitle()));
page("added.completeHref", repr(added.getCompleteHref()));
page("added.childrenEmpty", added.getChildren().length);
page("sizeAfter", toc9.size());
page("uniqueAfterAdd", toc9.getAllUniqueResources().map((r: Resource): string => r.getHref() as string).join(",") + ",");
const empty9: TableOfContents = new TableOfContents();
page("empty.size", empty9.size());
page("empty.depth", empty9.calculateDepth());
page("empty.unique", empty9.getAllUniqueResources().length);

// s10 装配消费面交叉检索（EpubBook 无 Metadata 等价）
scenario("s10_cross_family");
const res10: Resources = new Resources();
const toc10: TableOfContents = new TableOfContents();
const guide10: Guide = new Guide();
const c10a: Resource = new Resource(null, "", "cover.xhtml", MediaTypes.XHTML);
const c10b: Resource = new Resource(null, "", "ch1.xhtml", MediaTypes.XHTML);
const c10c: Resource = new Resource(null, "", "ch2.xhtml", MediaTypes.XHTML);
const c10d: Resource = new Resource(null, "", "glossary.xhtml", MediaTypes.XHTML);
res10.add(c10a);
res10.add(c10b);
res10.add(c10c);
res10.add(c10d);
const coverRef10: ResourceReference = new GuideReference(c10a, GuideReference.COVER, Guide.DEFAULT_COVER_TITLE);
guide10.addReference(coverRef10 as GuideReference);
toc10.addSection(c10b, ["Chapter 1"]);
toc10.addSection(c10c, ["Chapter 2"]);
const spine10: Spine = new Spine(toc10);
spine10.addResource(c10d);
page("res.dump", dumpHrefs(res10));
page("guide.coverPage", repr((guide10.getCoverPage() as Resource).getHref()));
page("spine.size", spine10.size());
page("spine.0", repr((spine10.getResource(0) as Resource).getHref()));
page("spine.1", repr((spine10.getResource(1) as Resource).getHref()));
page("spine.firstById.ch1", spine10.findFirstResourceById((res10.getByIdOrHref("ch1.xhtml") as Resource).getId() as string));
page("toc.uniqueCount", toc10.getAllUniqueResources().length);
const reachable: Resource[] = [];
const coverPage10: Resource | null = guide10.getCoverPage();
if (coverPage10 !== null) {
  reachable.push(coverPage10);
}
for (const sr of spine10.getSpineReferences()) {
  if (reachable.indexOf(sr.getResource() as Resource) < 0) {
    reachable.push(sr.getResource() as Resource);
  }
}
for (const r of toc10.getAllUniqueResources()) {
  if (reachable.indexOf(r) < 0) {
    reachable.push(r);
  }
}
for (const gr of guide10.getReferences()) {
  if (reachable.indexOf(gr.getResource() as Resource) < 0) {
    reachable.push(gr.getResource() as Resource);
  }
}
page("reachable", reachable.map((r: Resource): string => r.getHref() as string).join(",") + ",");
page("res.containsCoverFrag", res10.containsByHref("cover.xhtml#top"));
page("res.notContainsFrag", res10.notContainsByHref("missing.xhtml#top"));

flush();
const jsonEsc = (s: string): string => {
  let b: string = "";
  for (let i: number = 0; i < s.length; i++) {
    const c: number = s.charCodeAt(i);
    if (c === 0x22) {
      b += String.fromCharCode(0x5c) + String.fromCharCode(c);
    } else if (c === 0x5c) {
      b += String.fromCharCode(0x5c) + String.fromCharCode(0x5c);
    } else {
      b += s.charAt(i);
    }
  }
  return b;
};
const parts: string[] = [];
for (const s of scenarios) {
  const pageParts: string[] = [];
  for (const p of s.pages) {
    pageParts.push('{"text":"' + jsonEsc(p.text) + '"}');
  }
  parts.push('{"scenario":"' + jsonEsc(s.scenario) + '","pages":[' + pageParts.join(",") + "]}");
}
console.log("[" + parts.join(",") + "]");
