package org.jsoup.nodes;

// [case-glue] 边界替身，理由同 org/jsoup/Jsoup.java：只提供编译所需的 text() 签名，调用即抛。
public class Element {
    public String text() {
        throw new UnsupportedOperationException("jsoup 不在闭包内：XML 简介分支不在转写面");
    }
}
