package me.ag2s.umdlib.domain

/** [case-glue] 边界替身：me.ag2s.umdlib 的读方向数据类（UmdBook/UmdHeader/UmdChapters/UmdCover）。 */
class UmdHeader {
    var title: String = ""
    var author: String = ""
    var bookType: String = ""
}

class UmdChapters {
    val titles = ArrayList<String>()
    val contents = ArrayList<String>()
    fun getTitle(index: Int): String = titles[index]
    fun getTitles(): List<String> = titles
    fun getContentString(index: Int): String = contents[index]
}

class UmdCover(var coverData: ByteArray = ByteArray(0))

class UmdBook {
    val header = UmdHeader()
    val chapters = UmdChapters()
    var cover = UmdCover()
}
