package me.ag2s.epublib.domain;

// [case-glue] 边界替身：上游 EpubBook.java（:43-57）还带 Resources / Spine / TableOfContents /
// Guide / opfResource / ncxResource / coverImage / version，全部是 EPUB 解析链路的容器。
// 本切片只用 metadata（upBookInfo 里唯一的读取点）。
public class EpubBook {
    private Metadata metadata = new Metadata();

    public Metadata getMetadata() {
        return metadata;
    }

    public void setMetadata(Metadata metadata) {
        this.metadata = metadata;
    }
}
