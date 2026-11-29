package io.legado.app.stub.pdf

// [case-glue] 边界替身：替代 android.graphics.pdf.PdfRenderer。
// 转录的 3 个方法块只读它的 pageCount（PdfFile.kt:150 / :176 / :177）；
// openPage / getPageCount 之后的渲染、closePdf 全在转写面之外。
class PageSource(val pageCount: Int)
