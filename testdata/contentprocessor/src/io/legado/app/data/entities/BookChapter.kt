package io.legado.app.data.entities

/**
 * ContentProcessor.getContent 路径用到的 BookChapter 字段的最小抽取版。
 *
 * 抽取时删掉：Room/Parcelable 注解、目录导航字段、getAbsoluteURL()（网络）、
 * getFileName()（MD5Utils + String.format，鸿蒙端没有下载阶段，调用方直接传文件名）。
 * getDisplayTitle() 是对外行为的一部分，但需要 ChineseConverter 与日志注入，
 * 因此整体搬进 ContentProcessor 作为私有方法（注释放在那里，逻辑逐行保留）。
 */
class BookChapter(
    val title: String = "",
    val index: Int = 0,
    val url: String = "",
)
