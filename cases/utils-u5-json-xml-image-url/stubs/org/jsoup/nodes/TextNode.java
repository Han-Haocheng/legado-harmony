package org.jsoup.nodes;

/** 边界替身：org.jsoup.nodes.TextNode（wholeText）。 */
public class TextNode extends Node {
    private final String text;

    public TextNode(String text) {
        this.text = text;
        this.name = "#text";
    }

    public String getWholeText() {
        return text;
    }

    public String getData() {
        return text;
    }
}
