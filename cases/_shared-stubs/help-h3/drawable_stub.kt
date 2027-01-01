package android.graphics.drawable

/** 边界替身：android.graphics.drawable.Drawable（desc 供同形替身对拍可观察） */
class Drawable(val desc: String) {
    override fun toString(): String = desc
}