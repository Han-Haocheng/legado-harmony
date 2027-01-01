package org.jsoup.nodes;

import java.util.ArrayList;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** 边界替身：org.jsoup.nodes.Attributes（插入序 + Iterable<Attribute>）。 */
public class Attributes implements Iterable<Attribute> {
    private final Map<String, Attribute> map = new LinkedHashMap<String, Attribute>();

    public void put(String key, String value) {
        map.put(key, new Attribute(key, value));
    }

    public String getIgnoreCase(String key) {
        for (Attribute attribute : map.values()) {
            if (attribute.getKey().equalsIgnoreCase(key)) return attribute.getValue();
        }
        return "";
    }

    public List<Attribute> asList() {
        return new ArrayList<Attribute>(map.values());
    }

    public int size() {
        return map.size();
    }

    @Override
    public Iterator<Attribute> iterator() {
        return map.values().iterator();
    }
}
