package com.caverock.androidsvg

import android.graphics.Bitmap
import android.graphics.Typeface

/** 边界替身：com.caverock.androidsvg.SVGExternalFileResolver（PackageSvgResourceResolver 的父类面） */
open class SVGExternalFileResolver {
    open fun resolveImage(filename: String): Bitmap? = null
    open fun resolveFont(fontName: String, fontWeight: Int, fontStyle: String): Typeface? = null
    open fun isFormatSupported(mimeType: String): Boolean = false
}