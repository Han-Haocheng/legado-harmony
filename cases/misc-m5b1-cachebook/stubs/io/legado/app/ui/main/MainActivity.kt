package io.legado.app.ui.main

import android.content.Context
import android.content.Intent

/** 边界替身：MainActivity.createCacheIntent(context)。 */
class MainActivity {
    companion object {
        fun createCacheIntent(context: Context): Intent = Intent(context, MainActivity::class.java)
    }
}
