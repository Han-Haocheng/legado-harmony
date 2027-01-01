package org.jsoup.select;

import org.jsoup.nodes.Node;

/** 边界替身：org.jsoup.select.NodeTraversor（前序 head / 后序 tail）。 */
public class NodeTraversor {
    public static void traverse(NodeVisitor visitor, Node root) {
        walk(visitor, root, 0);
    }

    private static void walk(NodeVisitor visitor, Node node, int depth) {
        visitor.head(node, depth);
        for (Node child : node.children) {
            walk(visitor, child, depth + 1);
        }
        visitor.tail(node, depth);
    }
}
