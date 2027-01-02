package androidx.core.net

import android.net.Uri

/** 边界替身：androidx.core.net.toUri（String.toUri() = Uri.parse(this)）。 */
fun String.toUri(): Uri = Uri(this)
