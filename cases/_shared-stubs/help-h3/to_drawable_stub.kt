package androidx.core.graphics.drawable

import android.graphics.Bitmap
import android.graphics.drawable.Drawable

/** 边界替身：androidx.core.graphics.drawable.toDrawable（Int.toDrawable / Bitmap.toDrawable(resources)） */
fun Int.toDrawable(): Drawable = Drawable("color:$this")

fun Bitmap.toDrawable(resources: Any?): Drawable = Drawable("bitmap:${this.desc}")