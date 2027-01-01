package org.jsoup.nodes;

import java.util.ArrayList;
import java.util.List;

/** 边界替身：org.jsoup.nodes.Node（children / parentNode / nextSibling）。 */
public class Node {
    public Node parentNode;
    protected String name;
    public final List<Node> children = new ArrayList<Node>();

    public Node parentNode() {
        return parentNode;
    }

    public Node nextSibling() {
        if (parentNode == null) return null;
        int idx = parentNode.children.indexOf(this);
        return (idx >= 0 && idx + 1 < parentNode.children.size()) ? parentNode.children.get(idx + 1) : null;
    }

    public String nodeName() {
        return name;
    }
}
