package io.legado.app.base

import android.app.Application
import android.content.Context
import androidx.lifecycle.AndroidViewModel

/** 边界替身：io.legado.app.base.BaseViewModel（D-2 平台基类）；只保留 context 访问面。 */
open class BaseViewModel(application: Application) : AndroidViewModel(application) {
    val context: Context
        get() = application
}
