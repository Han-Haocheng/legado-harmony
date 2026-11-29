package org.jsoup;

import org.jsoup.nodes.Element;

// [case-glue] 边界替身：jsoup 不在闭包内。上游 upBookInfo 的 XML 简介分支
// （Jsoup.parse(desc).text()）因此**不在转写面内**，见 README「转写面（重要）」。
// 刻意抛出而不是返回近似值：任何场景误入该分支都会把 golden 直接打红，不会假绿。
public class Jsoup {
    public static Element parse(String html) {
        throw new UnsupportedOperationException("jsoup 不在闭包内：XML 简介分支不在转写面");
    }
}
