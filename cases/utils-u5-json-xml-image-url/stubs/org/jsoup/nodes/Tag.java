package org.jsoup.nodes;

/** 边界替身：org.jsoup.nodes.Tag（name / preserveWhitespace）。 */
public class Tag {
    private final String name;
    private final boolean preserveWhitespace;

    public Tag(String name, boolean preserveWhitespace) {
        this.name = name;
        this.preserveWhitespace = preserveWhitespace;
    }

    public String getName() {
        return name;
    }

    public String name() {
        return name;
    }

    public boolean preserveWhitespace() {
        return preserveWhitespace;
    }
}
