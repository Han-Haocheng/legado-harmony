package org.jsoup.nodes;

import org.jsoup.select.Elements;
import java.util.ArrayList;
import java.util.List;

/** 边界替身：org.jsoup.nodes.Element（可手工构造的节点树 + 本切片 select("[^xmlns:]" / "*|tag")）。 */
public class Element extends Node {
    private final Tag tag;
    private final Attributes attributes = new Attributes();
    private final boolean block;

    public Element(String tagName, boolean block) {
        this(tagName, block, false);
    }

    public Element(String tagName, boolean block, boolean preserveWhitespace) {
        this.name = tagName;
        this.tag = new Tag(tagName, preserveWhitespace);
        this.block = block;
    }

    public Element addChild(Node child) {
        child.parentNode = this;
        this.children.add(child);
        return this;
    }

    public Element attr(String key, String value) {
        attributes.put(key, value);
        return this;
    }

    public Tag tag() {
        return tag;
    }

    public String tagName() {
        return tag.getName();
    }

    public boolean isBlock() {
        return block;
    }

    public Attributes attributes() {
        return attributes;
    }

    public Element parent() {
        return (parentNode instanceof Element) ? (Element) parentNode : null;
    }

    private static void collectByLocalName(Element el, String target, List<Element> out) {
        String name = el.tagName();
        int idx = name.indexOf(':');
        String local = idx >= 0 ? name.substring(idx + 1) : name;
        if (local.equals(target)) out.add(el);
        for (Node child : el.children) {
            if (child instanceof Element) collectByLocalName((Element) child, target, out);
        }
    }

    private static void collectXmlnsPrefix(Element el, List<Element> out) {
        boolean has = false;
        for (Attribute attribute : el.attributes()) {
            if (attribute.getKey().startsWith("xmlns:")) {
                has = true;
                break;
            }
        }
        if (has) out.add(el);
        for (Node child : el.children) {
            if (child instanceof Element) collectXmlnsPrefix((Element) child, out);
        }
    }

    private static void collectAll(Element el, List<Element> out) {
        out.add(el);
        for (Node child : el.children) {
            if (child instanceof Element) collectAll((Element) child, out);
        }
    }

    public Elements select(String query) {
        List<Element> out = new ArrayList<Element>();
        if (query.startsWith("*|")) {
            collectByLocalName(this, query.substring(2), out);
        } else if (query.equals("[^xmlns:]")) {
            collectXmlnsPrefix(this, out);
        } else if (query.equals("*")) {
            collectAll(this, out);
        } else {
            throw new IllegalArgumentException("jsoup stub select unsupported query: " + query);
        }
        return new Elements(out);
    }
}
