package org.jsoup.select;

import org.jsoup.nodes.Node;

/** 边界替身：org.jsoup.select.NodeVisitor。 */
public interface NodeVisitor {
    void head(Node node, int depth);

    void tail(Node node, int depth);
}
