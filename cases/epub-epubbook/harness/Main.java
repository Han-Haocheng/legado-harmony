import java.util.ArrayList;
import java.util.List;

import me.ag2s.epublib.Constants;
import me.ag2s.epublib.domain.Author;
import me.ag2s.epublib.domain.Date;
import me.ag2s.epublib.domain.EpubBook;
import me.ag2s.epublib.domain.Guide;
import me.ag2s.epublib.domain.GuideReference;
import me.ag2s.epublib.domain.Identifier;
import me.ag2s.epublib.domain.MediaTypes;
import me.ag2s.epublib.domain.Metadata;
import me.ag2s.epublib.domain.Resource;
import me.ag2s.epublib.domain.Resources;
import me.ag2s.epublib.domain.Spine;
import me.ag2s.epublib.domain.SpineReference;
import me.ag2s.epublib.domain.TOCReference;
import me.ag2s.epublib.domain.TableOfContents;

/**
 * epub-epubbook 的 JVM harness（批 C：EpubBook 装配收尾 + 登记族消费面）。
 * 登记族（Metadata/Author/Relator/Date/Identifier）全量行为面已由 cases/epub-metadata（15 场景 / 293 项）覆盖；
 * 本 harness 只断言 EpubBook 真正消费的登记族面 + EpubBook 自身的全部公开入口。
 * 输出 [{scenario, pages:[{text}]}] JSON。无时间戳、无随机、无绝对路径、无 Iterator 裸序。
 */
public class Main {

    private static final StringBuilder OUT = new StringBuilder();
    private static final List<String> ROWS = new ArrayList<>();
    private static String current = null;

    private static String repr(String s) {
        return s == null ? "<null>" : s;
    }

    private static void page(String label, String value) {
        ROWS.add(label + "=" + value);
    }

    private static void flush() {
        if (current == null) {
            return;
        }
        if (OUT.length() > 0) {
            OUT.append(',');
        }
        OUT.append("{\"scenario\":\"").append(esc(current)).append("\",\"pages\":[");
        for (int i = 0; i < ROWS.size(); i++) {
            if (i > 0) {
                OUT.append(',');
            }
            OUT.append("{\"text\":\"").append(esc(ROWS.get(i))).append("\"}");
        }
        OUT.append("]}");
        ROWS.clear();
    }

    private static void scenario(String name) {
        flush();
        current = name;
    }

    private static String esc(String s) {
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c == 0x22) {
                b.append((char) 0x5c).append((char) c);
            } else if (c == 0x5c) {
                b.append((char) 0x5c).append((char) 0x5c);
            } else if (c < 0x20) {
                b.append(String.format("\\u%04x", (int) c));
            } else {
                b.append(c);
            }
        }
        return b.toString();
    }

    public static void main(String[] args) {
        // s1 EpubBook 默认态 + version 面
        scenario("s1_defaults");
        EpubBook book = new EpubBook();
        page("version", book.getVersion());
        page("isEpub3.2.0", String.valueOf(book.isEpub3()));
        book.setVersion("3.0");
        page("isEpub3.3.0", String.valueOf(book.isEpub3()));
        page("spine.empty", String.valueOf(book.getSpine().isEmpty()));
        page("resources.empty", String.valueOf(book.getResources().isEmpty()));
        page("toc.size", String.valueOf(book.getTableOfContents().size()));
        page("guide.refs", String.valueOf(book.getGuide().getReferences().size()));
        page("metadata.firstTitle", repr(book.getTitle()));
        page("metadata.language", book.getMetadata().getLanguage());
        page("metadata.format", book.getMetadata().getFormat());
        page("opfResource", repr(book.getOpfResource() == null ? null : "found"));
        page("ncxResource", repr(book.getNcxResource() == null ? null : "found"));
        page("coverImage", repr(book.getCoverImage() == null ? null : "found"));
        page("coverPage", repr(book.getCoverPage() == null ? null : "found"));

        // s2 addSection(String, Resource[, fragmentId])：resources/spine/toc 三面联动 + spine 去重
        scenario("s2_add_section_root");
        EpubBook book2 = new EpubBook();
        Resource r2a = new Resource(null, new byte[0], "c1.xhtml", MediaTypes.XHTML);
        Resource r2b = new Resource(null, new byte[0], "c2.xhtml", MediaTypes.XHTML);
        TOCReference t2a = book2.addSection("Chapter 1", r2a);
        TOCReference t2b = book2.addSection("Chapter 2", r2b, "frag2");
        page("t1.title", repr(t2a.getTitle()));
        page("t1.childrenEmpty", String.valueOf(t2a.getChildren().size()));
        page("t2.completeHref", repr(t2b.getCompleteHref()));
        page("resources.size", String.valueOf(book2.getResources().size()));
        page("spine.size", String.valueOf(book2.getSpine().size()));
        page("spine.0", repr(book2.getSpine().getResource(0).getHref()));
        page("toc.size", String.valueOf(book2.getTableOfContents().size()));
        Resource r2aAgain = new Resource("c1dup", new byte[0], "c1.xhtml", MediaTypes.XHTML);
        book2.addSection("Chapter 1 again", r2aAgain);
        page("afterDup.resources", String.valueOf(book2.getResources().size()));
        page("afterDup.spine", String.valueOf(book2.getSpine().size()));
        page("afterDup.firstById", String.valueOf(book2.getSpine().findFirstResourceById("c1")));

        // s3 addSection(parent, title, resource[, fragmentId])：子章节挂载
        scenario("s3_add_section_child");
        EpubBook book3 = new EpubBook();
        Resource r3a = new Resource(null, new byte[0], "p1.xhtml", MediaTypes.XHTML);
        Resource r3b = new Resource(null, new byte[0], "p1s1.xhtml", MediaTypes.XHTML);
        TOCReference parent3 = book3.addSection("Part 1", r3a);
        Resource r3c = new Resource(null, new byte[0], "p1s2.xhtml", MediaTypes.XHTML);
        TOCReference child3 = book3.addSection(parent3, "Section 1", r3b);
        TOCReference child3b = book3.addSection(parent3, "Section 2", r3c, "s2");
        page("parent.title", repr(parent3.getTitle()));
        page("child.title", repr(child3.getTitle()));
        page("child2.fragmentId", repr(child3b.getFragmentId()));
        page("child2.completeHref", repr(child3b.getCompleteHref()));
        page("parent.children", String.valueOf(parent3.getChildren().size()));
        page("toc.totalSize", String.valueOf(book3.getTableOfContents().size()));
        page("resources.size", String.valueOf(book3.getResources().size()));
        page("spine.size", String.valueOf(book3.getSpine().size()));

        // s4 generateSpineFromTableOfContents（toc 序重建 spine + tocResource 保留）
        scenario("s4_generate_spine");
        EpubBook book4 = new EpubBook();
        Resource r4a = new Resource(null, new byte[0], "a.xhtml", MediaTypes.XHTML);
        Resource r4b = new Resource(null, new byte[0], "b.xhtml", MediaTypes.XHTML);
        book4.addSection("A", r4a);
        book4.addSection("B", r4b);
        Resource tocRes4 = new Resource("toc4", new byte[0], "toc.ncx", MediaTypes.NCX);
        book4.getSpine().setTocResource(tocRes4);
        book4.generateSpineFromTableOfContents();
        page("spine.size", String.valueOf(book4.getSpine().size()));
        page("spine.0", repr(book4.getSpine().getResource(0).getHref()));
        page("spine.1", repr(book4.getSpine().getResource(1).getHref()));
        page("tocResource.kept", repr(book4.getSpine().getTocResource().getHref()));
        Resource r4c = new Resource(null, new byte[0], "c.xhtml", MediaTypes.XHTML);
        book4.addSection("C", r4c);
        page("afterAdd.spine", String.valueOf(book4.getSpine().size()));
        book4.generateSpineFromTableOfContents();
        page("regen.spine", String.valueOf(book4.getSpine().size()));
        page("regen.2", repr(book4.getSpine().getResource(2).getHref()));
        page("regen.tocResource.kept", repr(book4.getSpine().getTocResource().getHref()));

        // s5 coverPage/coverImage 语义（set 后 resources 反向注册 + guide 置顶；null 静默）
        scenario("s5_cover_semantics");
        EpubBook book5 = new EpubBook();
        Resource cover5 = new Resource(null, new byte[0], "cover.xhtml", MediaTypes.XHTML);
        book5.setCoverPage(cover5);
        page("coverPage.href", repr(book5.getCoverPage().getHref()));
        page("resources.has", String.valueOf(book5.getResources().containsByHref("cover.xhtml")));
        page("guide.index0.type", repr(book5.getGuide().getReferences().get(0).getType()));
        Resource img5 = new Resource(null, new byte[0], "cover.jpg", MediaTypes.JPG);
        book5.setCoverImage(img5);
        page("coverImage.href", repr(book5.getCoverImage().getHref()));
        page("resources.hasImage", String.valueOf(book5.getResources().containsByHref("cover.jpg")));
        book5.setCoverPage(null);
        page("coverPageAfterNull.same", String.valueOf(book5.getCoverPage().getHref().equals("cover.xhtml")));
        Resource again5 = new Resource("cv2", new byte[0], "cover.xhtml", MediaTypes.XHTML);
        book5.setCoverPage(again5);
        page("existingHref.noDup", String.valueOf(book5.getResources().size()));
        EpubBook noCover5 = new EpubBook();
        Resource spineOnly5 = new Resource(null, new byte[0], "first.xhtml", MediaTypes.XHTML);
        noCover5.addSection("First", spineOnly5);
        page("fallbackCover.spine0", repr(noCover5.getCoverPage().getHref()));

        // s6 metadata 面经 EpubBook（title/addTitle/author/format 消费）
        scenario("s6_metadata_via_book");
        EpubBook book6 = new EpubBook();
        page("empty.title", repr(book6.getTitle()));
        book6.getMetadata().addTitle("");
        page("blankTitle.first", repr(book6.getTitle()));
        book6.getMetadata().addTitle("Test Book");
        page("afterAdd.title", repr(book6.getTitle()));
        Author a6 = new Author("Jane", "Doe");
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

        // s7 opf/ncx resource 字段（getter/setter 直传）
        scenario("s7_opf_ncx");
        EpubBook book7 = new EpubBook();
        Resource opf7 = new Resource("opf", new byte[0], "content.opf", MediaTypes.XHTML);
        Resource ncx7 = new Resource("ncx", new byte[0], "toc.ncx", MediaTypes.NCX);
        book7.setOpfResource(opf7);
        book7.setNcxResource(ncx7);
        page("opf.href", repr(book7.getOpfResource().getHref()));
        page("ncx.href", repr(book7.getNcxResource().getHref()));
        book7.setOpfResource(null);
        page("opf.afterNull", repr(book7.getOpfResource() == null ? null : "found"));

        // s8 getContents 的可达去重序（coverPage -> spine -> toc -> guide，href 去重保首现）
        scenario("s8_get_contents");
        EpubBook book8 = new EpubBook();
        Resource c8cover = new Resource(null, new byte[0], "cover.xhtml", MediaTypes.XHTML);
        Resource c8ch1 = new Resource(null, new byte[0], "ch1.xhtml", MediaTypes.XHTML);
        Resource c8ch2 = new Resource(null, new byte[0], "ch2.xhtml", MediaTypes.XHTML);
        Resource c8glos = new Resource(null, new byte[0], "glossary.xhtml", MediaTypes.XHTML);
        book8.setCoverPage(c8cover);
        TOCReference t8a = book8.addSection("Ch 1", c8ch1);
        book8.addSection(t8a, "Ch 1 s1", c8ch2, null);
        book8.getGuide().addReference(new GuideReference(c8glos, GuideReference.GLOSSARY, "Glossary"));
        Resource c8coverAgain = new Resource(null, new byte[0], "cover.xhtml", MediaTypes.XHTML);
        book8.getGuide().addReference(new GuideReference(c8coverAgain, GuideReference.COVER, Guide.DEFAULT_COVER_TITLE));
        StringBuilder contents = new StringBuilder();
        for (Resource r : book8.getContents()) {
            contents.append(r.getHref()).append(',');
        }
        page("contents", contents.toString());
        page("contents.size", String.valueOf(book8.getContents().size()));
        page("resources.size", String.valueOf(book8.getResources().size()));

        // s9 setSpine/setResources/setTableOfContents/setMetadata 替换面
        scenario("s9_setter_swap");
        EpubBook book9 = new EpubBook();
        Resource r9 = new Resource("x", new byte[0], "x.xhtml", MediaTypes.XHTML);
        Resources freshRes9 = new Resources();
        freshRes9.add(r9);
        book9.setResources(freshRes9);
        Spine freshSpine9 = new Spine();
        freshSpine9.addResource(r9);
        book9.setSpine(freshSpine9);
        TableOfContents freshToc9 = new TableOfContents();
        freshToc9.addTOCReference(new TOCReference("X", r9, null));
        book9.setTableOfContents(freshToc9);
        Metadata freshMeta9 = new Metadata();
        freshMeta9.addTitle("Swapped");
        book9.setMetadata(freshMeta9);
        page("res.ById", repr(book9.getResources().getById("x").getHref()));
        page("spine.0", repr(book9.getSpine().getResource(0).getHref()));
        page("toc.unique", String.valueOf(book9.getTableOfContents().getAllUniqueResources().size()));
        page("title", repr(book9.getTitle()));
        book9.addResource(new Resource(null, new byte[0], "y.xhtml", MediaTypes.XHTML));
        page("res.afterAdd", String.valueOf(book9.getResources().size()));

        // s10 Date/Identifier 经登记族消费面（事件枚举 + toString + bookId 优先）
        scenario("s10_date_identifier");
        Date d10a = new Date("2026-12-11", Date.Event.CREATION);
        page("date.creation", d10a.toString());
        Date d10b = new Date("2026-01-01", "publication");
        page("date.publication", d10b.toString());
        page("date.event.fromValue", repr(Date.Event.fromValue("modification") == null ? null : Date.Event.fromValue("modification").toString()));
        page("date.event.miss", repr(Date.Event.fromValue("zzz") == null ? null : Date.Event.fromValue("zzz").toString()));
        Identifier id10a = new Identifier(Identifier.Scheme.ISBN, "978-0-00-000000-0");
        id10a.setBookId(true);
        Identifier id10b = new Identifier(Identifier.Scheme.URL, "https://example.invalid/");
        page("id.a.str", id10a.toString());
        page("id.b.str", id10b.toString());
        Identifier picked = Identifier.getBookIdIdentifier(new ArrayList<>(List.of(id10b, id10a)));
        page("bookId.picked", picked.toString());
        Identifier fallback = Identifier.getBookIdIdentifier(new ArrayList<>(List.of(id10b)));
        page("bookId.fallback", fallback.toString());
        page("bookId.empty", repr(Identifier.getBookIdIdentifier(new ArrayList<Identifier>()) == null ? null : "found"));
        page("bookId.nullList", repr(Identifier.getBookIdIdentifier(null) == null ? null : "found"));
        EpubBook book10 = new EpubBook();
        book10.getMetadata().addTitle("T");
        page("book.title", book10.getTitle());
        page("default.date.format", me.ag2s.epublib.epub.PackageDocumentBase.dateFormat);

        flush();
        System.out.println("[" + OUT + "]");
    }
}
