package org.jsoup.select;

import org.jsoup.nodes.Element;
import java.util.ArrayList;
import java.util.Collection;
import java.util.List;

/** 边界替身：org.jsoup.select.Elements（List<Element>）。 */
public class Elements extends ArrayList<Element> {
    public Elements() {
        super();
    }

    public Elements(Collection<Element> elements) {
        super(elements);
    }

    public Elements(List<Element> elements) {
        super(elements);
    }
}
