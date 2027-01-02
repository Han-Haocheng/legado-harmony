package io.legado.app.help.crypto

import java.security.MessageDigest

/** 边界替身：io.legado.app.help.crypto.digest（上游 CryptoUtils.kt:37-38 同实现）。只供 AppConst.kt 编译。 */
fun digest(algorithm: String, data: ByteArray): ByteArray =
    MessageDigest.getInstance(algorithm).digest(data)
