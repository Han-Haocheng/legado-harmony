package splitties.systemservices

import android.net.ConnectivityManager

/** 边界替身：splitties.systemservices.connectivityManager（全局单例，harness 直接读写其计数）。 */
val connectivityManager: ConnectivityManager = ConnectivityManager()
