package com.google.android.material.color

import android.content.Context

/** 边界替身：com.google.android.material.color.MaterialColors（返回调用方给的默认色 Color.WHITE） */
object MaterialColors {
    fun getColor(context: Context, attr: Int, defaultColor: Int): Int = defaultColor
}