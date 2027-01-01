package org.jsoup.nodes;

/** 边界替身：org.jsoup.nodes.Attribute（getKey / getValue）。 */
public class Attribute {
    private final String key;
    private final String value;

    public Attribute(String key, String value) {
        this.key = key;
        this.value = value;
    }

    public String getKey() {
        return key;
    }

    public String getValue() {
        return value;
    }

    public String key() {
        return key;
    }

    public String value() {
        return value;
    }
}
