// 与 harness/Main.java 的 12 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
// 本文件不进 adapt-arkts（inline object type 会假红），adapt 只吃 src/store-only/。
import {
  MediaTypes,
  MediaType,
  Resource,
  ResourceReference,
  TOCReference,
  TableOfContents,
  TitledResourceReference,
} from "./epubTocDomain.ts";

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

const repr = (v: string | null): string => (v === null ? "<null>" : v);

const res = (href: string): Resource => new Resource(href);

// s1 addSection(String[] path)
scenario("s1_add_section_path");
const toc1: TableOfContents = new TableOfContents();
const r1a: Resource = res("c1.xhtml");
const ret1: TOCReference | null = toc1.addSection(r1a, ["Chapter 1"]);
page("addSection.path=Chapter 1", "title=" + repr(ret1 === null ? null : ret1.getTitle()) + " href=" + repr(ret1 === null || ret1.getResource() === null ? null : (ret1.getResource() as Resource).getHref()));
const r1b: Resource = res("c1s1.xhtml");
const ret2: TOCReference | null = toc1.addSection(r1b, ["Chapter 1", "Section 1"]);
page("addSection.path=Chapter 1/Section 1", "title=" + repr(ret2 === null ? null : ret2.getTitle()) + " href=" + repr(ret2 === null || ret2.getResource() === null ? null : (ret2.getResource() as Resource).getHref()));
const r1c: Resource = res("c1s2.xhtml");
const ret3: TOCReference | null = toc1.addSection(r1c, ["Chapter 1", "Section 2"]);
page("addSection.path=Chapter 1/Section 2", "title=" + repr(ret3 === null ? null : ret3.getTitle()) + " href=" + repr(ret3 === null || ret3.getResource() === null ? null : (ret3.getResource() as Resource).getHref()));
page("size", String(toc1.size()));
page("depth", String(toc1.calculateDepth()));
const r1d: Resource = res("c2.xhtml");
toc1.addSection(r1d, ["Chapter 2"]);
page("afterSecondRoot.size", String(toc1.size()));
page("afterSecondRoot.depth", String(toc1.calculateDepth()));

// s2 addSection 复用同名标题
scenario("s2_add_section_reuses_title");
const toc2: TableOfContents = new TableOfContents();
toc2.addSection(res("old.xhtml"), ["Dup"]);
const reused: TOCReference | null = toc2.addSection(res("new.xhtml"), ["Dup"]);
page("reuse.title", repr(reused === null ? null : reused.getTitle()));
page("reuse.href", repr(reused === null || reused.getResource() === null ? null : (reused.getResource() as Resource).getHref()));
page("reuse.size", String(toc2.size()));
page("reuse.rootCount", String(toc2.getTocReferences().length));

// s3 addSection 空路径与默认分隔符
scenario("s3_add_section_empty_path");
const toc3: TableOfContents = new TableOfContents();
const empty1: TOCReference | null = toc3.addSection(res("a.xhtml"), []);
page("addSection(empty).returnsNull", String(empty1 === null));
const nullPath: TOCReference | null = toc3.addSection(res("b.xhtml"), null);
page("addSection(null).returnsNull", String(nullPath === null));
const sep: TOCReference | null = toc3.addSectionByPathSep(res("c.xhtml"), "Part1/Ch1", "/");
page("addSection(path,sep).title", repr(sep === null ? null : sep.getTitle()));
page("addSection(path,sep).href", repr(sep === null || sep.getResource() === null ? null : (sep.getResource() as Resource).getHref()));
page("addSection(path,sep).size", String(toc3.size()));

// s4 addSection(int[] path, prefix, separator)
scenario("s4_add_section_indexed");
const toc4: TableOfContents = new TableOfContents();
const i1: TOCReference | null = toc4.addSectionIndexed(res("i0.xhtml"), [0, 0], "Section ", ".");
page("indexed[0,0].title", repr(i1 === null ? null : i1.getTitle()));
const i2: TOCReference | null = toc4.addSectionIndexed(res("i1.xhtml"), [0, 1], "Section ", ".");
page("indexed[0,1].title", repr(i2 === null ? null : i2.getTitle()));
const i3: TOCReference | null = toc4.addSectionIndexed(res("i2.xhtml"), [1, 0], "Section ", ".");
page("indexed[1,0].title", repr(i3 === null ? null : i3.getTitle()));
page("indexed.size", String(toc4.size()));
page("indexed.depth", String(toc4.calculateDepth()));

// s5 addTOCReference
scenario("s5_add_toc_reference");
const bare: TOCReference = TOCReference.of("bare", null);
page("bare.childrenEmpty", String(bare.getChildren() !== null && (bare.getChildren() as TOCReference[]).length === 0));
const toc5: TableOfContents = new TableOfContents();
const back: TOCReference = toc5.addTocReference(bare);
page("addTOCReference.sameInstance", String(back === bare));
page("addTOCReference.size", String(toc5.size()));
page("addTOCReference.rootCount", String(toc5.getTocReferences().length));

// s6 getTocReferences / setTocReferences
scenario("s6_get_set_toc_references");
const toc6: TableOfContents = new TableOfContents();
page("default.tocReferencesEmpty", String(toc6.getTocReferences().length === 0));
const external: TOCReference[] = new Array<TOCReference>();
external.push(TOCReference.of("x", res("x.xhtml")));
toc6.setTocReferences(external);
page("setTocReferences.sameList", String(toc6.getTocReferences() === external));
page("setTocReferences.size", String(toc6.size()));
toc6.getTocReferences().push(TOCReference.of("y", null));
page("externalListMutates", String(external.length));

// s7 TOCReference / TitledResourceReference getCompleteHref / fragmentId
scenario("s7_titled_reference_complete_href");
const plain: TOCReference = TOCReference.of("p", res("p.xhtml"));
page("completeHref.noFragment", repr(plain.getCompleteHref()));
const frag: TOCReference = TOCReference.ofFragment("f", res("f.xhtml"), "sec1");
page("completeHref.fragment", repr(frag.getCompleteHref()));
const blankFrag: TOCReference = TOCReference.ofFragment("bf", res("bf.xhtml"), "  ");
page("completeHref.blankFragment", repr(blankFrag.getCompleteHref()));
page("frag.getFragmentId", repr(frag.getFragmentId()));
page("frag.title", repr(frag.getTitle()));
const rr: ResourceReference = new ResourceReference(res("r.xhtml"));
page("resourceRef.href", repr(rr.getResource() === null ? null : (rr.getResource() as Resource).getHref()));
page("resourceRef.resourceId", repr(rr.getResourceId()));
page("resourceRef.nullResource", repr(new ResourceReference(null).getResourceId()));

// s8 getResource() 写回 title 副作用
scenario("s8_get_resource_writes_title");
const side: Resource = res("side.xhtml");
const tr: TitledResourceReference = new TitledResourceReference(side, "Side Title", null);
page("before.resourceTitle", repr(side.getTitle()));
const got: Resource | null = tr.getResource();
page("after.resourceTitle", repr(side.getTitle()));
page("got.sameInstance", String(got === side));
const nullTitle: Resource = res("nt.xhtml");
const gotNull: Resource | null = new TitledResourceReference(nullTitle, null, null).getResource();
page("nullTitle.resourceTitle", repr(nullTitle.getTitle()));
page("nullTitle.sameInstance", String(gotNull === nullTitle));
const none: TitledResourceReference = new TitledResourceReference(null, "t", null);
page("nullResource.getResource", String(none.getResource() === null));

// s9 setResource 家族 + addChildSection / setChildren
scenario("s9_set_resource_family");
const s9: TitledResourceReference = new TitledResourceReference(res("a.xhtml"), "t", "frag1");
s9.setResource(res("b.xhtml"));
page("setResource.fragmentId", repr(s9.getFragmentId()));
page("setResource.completeHref", repr(s9.getCompleteHref()));
s9.setResourceWithFragment(res("c.xhtml"), "frag2");
page("setResource2.fragmentId", repr(s9.getFragmentId()));
page("setResource2.completeHref", repr(s9.getCompleteHref()));
const s9t: TOCReference = TOCReference.of("t", null);
const added: TOCReference = s9t.addChildSection(TOCReference.of("child", res("child.xhtml")));
page("addChildSection.sameInstance", String(added.getTitle() === "child"));
page("addChildSection.childrenSize", String((s9t.getChildren() as TOCReference[]).length));
s9t.setChildren(new Array<TOCReference>());
page("setChildren.size", String((s9t.getChildren() as TOCReference[]).length));
s9t.setChildren(null);
page("setChildren.null", String(s9t.getChildren() === null));

// s10 getAllUniqueResources 去重保序 + null resource
scenario("s10_all_unique_resources");
const toc10: TableOfContents = new TableOfContents();
toc10.addSection(res("dup.xhtml"), ["A"]);
toc10.addSection(res("dup.xhtml"), ["B"]);
toc10.addSection(res("s.xhtml"), ["C", "C1"]);
toc10.addSection(res("s.xhtml"), ["C", "C2"]);
const nRef: TOCReference | null = toc10.addSection(res("null.xhtml"), ["N"]);
if (nRef !== null) {
  nRef.setResource(null);
}
const uniq: Resource[] = toc10.getAllUniqueResources();
page("unique.count", String(uniq.length));
for (let i: number = 0; i < uniq.length; i++) {
  page("unique[" + i + "]", repr(uniq[i].getHref()));
}

// s11 size / calculateDepth 多层树
scenario("s11_size_depth");
const toc11: TableOfContents = new TableOfContents();
page("empty.size", String(toc11.size()));
page("empty.depth", String(toc11.calculateDepth()));
toc11.addSection(res("a.xhtml"), ["A"]);
toc11.addSection(res("b.xhtml"), ["A", "B"]);
toc11.addSection(res("c.xhtml"), ["A", "B", "C"]);
toc11.addSection(res("d.xhtml"), ["A2"]);
page("deep.size", String(toc11.size()));
page("deep.depth", String(toc11.calculateDepth()));

// s12 Resource 基础面
scenario("s12_resource_basics");
const xh: Resource = res("page.xhtml");
const xhMt: MediaType | null = xh.getMediaType();
page("resource.xhtml.mediaType", repr(xhMt === null ? null : xhMt.getName()));
const jpg: Resource = res("img.JPG");
const jpgMt: MediaType | null = jpg.getMediaType();
page("resource.JPG.mediaType", repr(jpgMt === null ? null : jpgMt.getName()));
const noExt: Resource = res("blob");
const noMt: MediaType | null = noExt.getMediaType();
page("resource.noext.mediaType", repr(noMt === null ? "null" : noMt.getName()));
const idr: Resource = res("i.xhtml");
page("initial.id", repr(idr.getId()));
page("initial.title", repr(idr.getTitle()));
idr.setId("id-1");
idr.setTitle("T1");
page("after.id", repr(idr.getId()));
page("after.title", repr(idr.getTitle()));
idr.setHref("moved.xhtml");
page("after.href", repr(idr.getHref()));
page("getSize", String(idr.getSize()));

flush();
console.log(JSON.stringify(scenarios));
