// 与 harness/Main.java 的 10 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
// 本文件不进 adapt-arkts（inline object type 会假红），adapt 只吃 src/store-only/。
import {
  Author,
  EpubBook,
  EpubDate as Date,
  Guide,
  GuideReference,
  Identifier,
  MediaTypes,
  Metadata,
  Resource,
  Resources,
  Spine,
  TableOfContents,
  TOCReference,
  DATE_FORMAT,
} from "./epubEpubBook.ts";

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

// s1 EpubBook 默认态
scenario("s1_defaults");
const book: EpubBook = new EpubBook();
page("version", book.getVersion());
page("isEpub3.2.0", book.isEpub3());
book.setVersion("3.0");
page("isEpub3.3.0", book.isEpub3());
page("spine.empty", book.getSpine().isEmpty());
page("resources.empty", book.getResources().isEmpty());
page("toc.size", book.getTableOfContents().size());
page("guide.refs", book.getGuide().getReferences().length);
page("metadata.firstTitle", repr(book.getTitle()));
page("metadata.language", book.getMetadata().getLanguage());
page("metadata.format", book.getMetadata().getFormat());
page("opfResource", repr(book.getOpfResource() === null ? null : "found"));
page("ncxResource", repr(book.getNcxResource() === null ? null : "found"));
page("coverImage", repr(book.getCoverImage() === null ? null : "found"));
page("coverPage", repr(book.getCoverPage() === null ? null : "found"));

// s2 addSection(String, Resource[, fragmentId])
scenario("s2_add_section_root");
const book2: EpubBook = new EpubBook();
const r2a: Resource = new Resource(null, "", "c1.xhtml", MediaTypes.XHTML);
const r2b: Resource = new Resource(null, "", "c2.xhtml", MediaTypes.XHTML);
const t2a: TOCReference = book2.addSection("Chapter 1", r2a);
const t2b: TOCReference = book2.addSection("Chapter 2", r2b, "frag2");
page("t1.title", repr(t2a.getTitle()));
page("t1.childrenEmpty", t2a.getChildren().length);
page("t2.completeHref", repr(t2b.getCompleteHref()));
page("resources.size", book2.getResources().size());
page("spine.size", book2.getSpine().size());
page("spine.0", repr((book2.getSpine().getResource(0) as Resource).getHref()));
page("toc.size", book2.getTableOfContents().size());
const r2aAgain: Resource = new Resource("c1dup", "", "c1.xhtml", MediaTypes.XHTML);
book2.addSection("Chapter 1 again", r2aAgain);
page("afterDup.resources", book2.getResources().size());
page("afterDup.spine", book2.getSpine().size());
page("afterDup.firstById", book2.getSpine().findFirstResourceById("c1"));

// s3 addSection(parent, title, resource[, fragmentId])
scenario("s3_add_section_child");
const book3: EpubBook = new EpubBook();
const r3a: Resource = new Resource(null, "", "p1.xhtml", MediaTypes.XHTML);
const r3b: Resource = new Resource(null, "", "p1s1.xhtml", MediaTypes.XHTML);
const parent3: TOCReference = book3.addSection("Part 1", r3a);
const r3c: Resource = new Resource(null, "", "p1s2.xhtml", MediaTypes.XHTML);
const child3: TOCReference = book3.addSection(parent3, "Section 1", r3b);
const child3b: TOCReference = book3.addSection(parent3, "Section 2", r3c, "s2");
page("parent.title", repr(parent3.getTitle()));
page("child.title", repr(child3.getTitle()));
page("child2.fragmentId", repr(child3b.getFragmentId()));
page("child2.completeHref", repr(child3b.getCompleteHref()));
page("parent.children", parent3.getChildren().length);
page("toc.totalSize", book3.getTableOfContents().size());
page("resources.size", book3.getResources().size());
page("spine.size", book3.getSpine().size());

// s4 generateSpineFromTableOfContents
scenario("s4_generate_spine");
const book4: EpubBook = new EpubBook();
const r4a: Resource = new Resource(null, "", "a.xhtml", MediaTypes.XHTML);
const r4b: Resource = new Resource(null, "", "b.xhtml", MediaTypes.XHTML);
book4.addSection("A", r4a);
book4.addSection("B", r4b);
const tocRes4: Resource = new Resource("toc4", "", "toc.ncx", MediaTypes.NCX);
book4.getSpine().setTocResource(tocRes4);
book4.generateSpineFromTableOfContents();
page("spine.size", book4.getSpine().size());
page("spine.0", repr((book4.getSpine().getResource(0) as Resource).getHref()));
page("spine.1", repr((book4.getSpine().getResource(1) as Resource).getHref()));
page("tocResource.kept", repr((book4.getSpine().getTocResource() as Resource).getHref()));
const r4c: Resource = new Resource(null, "", "c.xhtml", MediaTypes.XHTML);
book4.addSection("C", r4c);
page("afterAdd.spine", book4.getSpine().size());
book4.generateSpineFromTableOfContents();
page("regen.spine", book4.getSpine().size());
page("regen.2", repr((book4.getSpine().getResource(2) as Resource).getHref()));
page("regen.tocResource.kept", repr((book4.getSpine().getTocResource() as Resource).getHref()));

// s5 coverPage/coverImage 语义
scenario("s5_cover_semantics");
const book5: EpubBook = new EpubBook();
const cover5: Resource = new Resource(null, "", "cover.xhtml", MediaTypes.XHTML);
book5.setCoverPage(cover5);
page("coverPage.href", repr((book5.getCoverPage() as Resource).getHref()));
page("resources.has", book5.getResources().containsByHref("cover.xhtml"));
page("guide.index0.type", repr(book5.getGuide().getReferences()[0].getType()));
const img5: Resource = new Resource(null, "", "cover.jpg", MediaTypes.JPG);
book5.setCoverImage(img5);
page("coverImage.href", repr((book5.getCoverImage() as Resource).getHref()));
page("resources.hasImage", book5.getResources().containsByHref("cover.jpg"));
book5.setCoverPage(null);
page("coverPageAfterNull.same", (book5.getCoverPage() as Resource).getHref() === "cover.xhtml");
const again5: Resource = new Resource("cv2", "", "cover.xhtml", MediaTypes.XHTML);
book5.setCoverPage(again5);
page("existingHref.noDup", book5.getResources().size());
const noCover5: EpubBook = new EpubBook();
const spineOnly5: Resource = new Resource(null, "", "first.xhtml", MediaTypes.XHTML);
noCover5.addSection("First", spineOnly5);
page("fallbackCover.spine0", repr((noCover5.getCoverPage() as Resource).getHref()));

// s6 metadata 面经 EpubBook
scenario("s6_metadata_via_book");
const book6: EpubBook = new EpubBook();
page("empty.title", repr(book6.getTitle()));
book6.getMetadata().addTitle("");
page("blankTitle.first", repr(book6.getTitle()));
book6.getMetadata().addTitle("Test Book");
page("afterAdd.title", repr(book6.getTitle()));
const a6: Author = new Author("Jane", "Doe");
book6.getMetadata().addAuthor(a6);
page("author.str", a6.toString());
page("author.relator", a6.getRelator().getCode());
a6.setRole("aut");
page("author.role.aut", a6.getRelator().getCode());
a6.setRole("zzz");
page("author.role.unknown", a6.getRelator().getCode());
a6.setRole("EDT");
page("author.role.upper", a6.getRelator().getCode());
book6.getMetadata().setLanguage("zh");
page("language", book6.getMetadata().getLanguage());
book6.getMetadata().setFormat("application/epub+zip-custom");
page("format", book6.getMetadata().getFormat());

// s7 opf/ncx resource 字段
scenario("s7_opf_ncx");
const book7: EpubBook = new EpubBook();
const opf7: Resource = new Resource("opf", "", "content.opf", MediaTypes.XHTML);
const ncx7: Resource = new Resource("ncx", "", "toc.ncx", MediaTypes.NCX);
book7.setOpfResource(opf7);
book7.setNcxResource(ncx7);
page("opf.href", repr((book7.getOpfResource() as Resource).getHref()));
page("ncx.href", repr((book7.getNcxResource() as Resource).getHref()));
book7.setOpfResource(null);
page("opf.afterNull", repr(book7.getOpfResource() === null ? null : "found"));

// s8 getContents 的可达去重序
scenario("s8_get_contents");
const book8: EpubBook = new EpubBook();
const c8cover: Resource = new Resource(null, "", "cover.xhtml", MediaTypes.XHTML);
const c8ch1: Resource = new Resource(null, "", "ch1.xhtml", MediaTypes.XHTML);
const c8ch2: Resource = new Resource(null, "", "ch2.xhtml", MediaTypes.XHTML);
const c8glos: Resource = new Resource(null, "", "glossary.xhtml", MediaTypes.XHTML);
book8.setCoverPage(c8cover);
const t8a: TOCReference = book8.addSection("Ch 1", c8ch1);
book8.addSection(t8a, "Ch 1 s1", c8ch2, null);
book8.getGuide().addReference(new GuideReference(c8glos, GuideReference.GLOSSARY, "Glossary"));
const c8coverAgain: Resource = new Resource(null, "", "cover.xhtml", MediaTypes.XHTML);
book8.getGuide().addReference(new GuideReference(c8coverAgain, GuideReference.COVER, Guide.DEFAULT_COVER_TITLE));
let contents: string = "";
for (const r of book8.getContents()) {
  contents += (r.getHref() as string) + ",";
}
page("contents", contents);
page("contents.size", book8.getContents().length);
page("resources.size", book8.getResources().size());

// s9 setSpine/setResources/setTableOfContents/setMetadata 替换面
scenario("s9_setter_swap");
const book9: EpubBook = new EpubBook();
const r9: Resource = new Resource("x", "", "x.xhtml", MediaTypes.XHTML);
const freshRes9: Resources = new Resources();
freshRes9.add(r9);
book9.setResources(freshRes9);
const freshSpine9: Spine = new Spine();
freshSpine9.addResource(r9);
book9.setSpine(freshSpine9);
const freshToc9: TableOfContents = new TableOfContents();
freshToc9.addTOCReference(new TOCReference("X", r9, null));
book9.setTableOfContents(freshToc9);
const freshMeta9: Metadata = new Metadata();
freshMeta9.addTitle("Swapped");
book9.setMetadata(freshMeta9);
page("res.ById", repr((book9.getResources().getById("x") as Resource).getHref()));
page("spine.0", repr((book9.getSpine().getResource(0) as Resource).getHref()));
page("toc.unique", book9.getTableOfContents().getAllUniqueResources().length);
page("title", repr(book9.getTitle()));
book9.addResource(new Resource(null, "", "y.xhtml", MediaTypes.XHTML));
page("res.afterAdd", book9.getResources().size());

// s10 Date/Identifier 经登记族消费面
scenario("s10_date_identifier");
const d10a: Date = new Date("2026-12-11", Date.Event.CREATION);
page("date.creation", d10a.toString());
const d10b: Date = new Date("2026-01-01", "publication");
page("date.publication", d10b.toString());
page("date.event.fromValue", repr(Date.eventFromValue("modification") === null ? null : Date.eventFromValue("modification")));
page("date.event.miss", repr(Date.eventFromValue("zzz") === null ? null : Date.eventFromValue("zzz")));
const id10a: Identifier = new Identifier(Identifier.Scheme.ISBN, "978-0-00-000000-0");
id10a.setBookId(true);
const id10b: Identifier = new Identifier(Identifier.Scheme.URL, "https://example.invalid/");
page("id.a.str", id10a.toString());
page("id.b.str", id10b.toString());
const picked: Identifier | null = Identifier.getBookIdIdentifier([id10b, id10a]);
page("bookId.picked", picked === null ? "<null>" : picked.toString());
const fallback: Identifier | null = Identifier.getBookIdIdentifier([id10b]);
page("bookId.fallback", fallback === null ? "<null>" : fallback.toString());
page("bookId.empty", repr(Identifier.getBookIdIdentifier([]) === null ? null : "found"));
page("bookId.nullList", repr(Identifier.getBookIdIdentifier(null) === null ? null : "found"));
const book10: EpubBook = new EpubBook();
book10.getMetadata().addTitle("T");
page("book.title", book10.getTitle());
page("default.date.format", DATE_FORMAT);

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
