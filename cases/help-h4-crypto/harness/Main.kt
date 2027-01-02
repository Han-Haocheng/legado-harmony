import io.legado.app.help.config.LocalConfig
import io.legado.app.help.crypto.*
import io.legado.app.help.storage.BackupAES
import java.io.ByteArrayInputStream
import java.util.Base64

/**
 * help 批 H4（加解密 5 文件 + 上游依赖 MD5Utils.kt）JVM golden harness —— 只产证据，不含被测逻辑。
 * 闭包：AsymmetricCrypto.kt / CryptoUtils.kt / Sign.kt / SymmetricCryptoAndroid.kt / storage/BackupAES.kt
 * + utils/MD5Utils.kt（pin 2e2c63c3 真身）；边界替身只经 manual-extractions.json 注入
 * （androidx.annotation.Keep / cn.hutool.core.codec.Base64 共享 stub / io.legado.app.utils.isHex / LocalConfig.password）。
 * 与 cases/help-h4-crypto/src/scenarios.ts 逐场景逐行同构。KAT 固定测试向量（公开测试密钥，非应用密钥）。
 */
private val scenarios = LinkedHashMap<String, MutableList<String>>()

private fun rec(scenario: String, row: String) {
    scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
}

private fun esc(s: String): String {
    val out = StringBuilder()
    for (i in 0 until s.length) {
        val c = s[i]
        when {
            c == '\\' -> out.append("\\\\")
            c == '"' -> out.append("\\\"")
            c.code < 0x20 -> out.append(String.format("\\u%04x", c.code))
            else -> out.append(c)
        }
    }
    return out.toString()
}

private fun bytesOf(vararg v: Int): ByteArray = ByteArray(v.size) { v[it].toByte() }

private fun errText(block: () -> Unit): String = try {
    block()
    "ok"
} catch (e: Throwable) {
    "ERR:" + (e.message ?: e.javaClass.simpleName)
}

private fun threw(block: () -> Unit): Boolean = try {
    block()
    false
} catch (e: Throwable) {
    true
}

private const val KEY16 = "0123456789abcdef"
private const val KEY8 = "01234567"
private const val KEY24 = "0123456789abcdef01234567"
private val IV16 = bytesOf(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15)
private val IV8 = bytesOf(0, 1, 2, 3, 4, 5, 6, 7)

private val RSA2048_PUB: ByteArray = Base64.getDecoder().decode("MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAm7Sd42ESfIoF9tPrco6y0YlwxVuqOmQj4zK7mqd+/CmQl6oEJZQSMSsiFCWNubQNCWIlzVlwyFGO00rBnzA7FLYd190MtLNTGqDOtfC50MWKgXRsm82ZgrcNXJyKYiquUOCRdqqA7mLhmpxBE2e8W9Jq8G+DPjxVzL0BSLO61jbRNAIFvMhbWOqm6m4tu+mtXNsHLa8FYEiWtF5rQFR0sTIMjcQwlxhHCQgWe8KjDYRNUFFb4NWClkpSLNwM/7mHMq6Lm5f+Dm1zO8TThMxs3+Kgudnzg5E5toDuaLtps9MvX+pOE24A1vASXBpDrrNYdG3eWj8h6kUC1Ab+ajxKWQIDAQAB")
private val RSA2048_PRI: ByteArray = Base64.getDecoder().decode("MIIEvgIBADANBgkqhkiG9w0BAQEFAASCBKgwggSkAgEAAoIBAQCbtJ3jYRJ8igX20+tyjrLRiXDFW6o6ZCPjMruap378KZCXqgQllBIxKyIUJY25tA0JYiXNWXDIUY7TSsGfMDsUth3X3Qy0s1MaoM618LnQxYqBdGybzZmCtw1cnIpiKq5Q4JF2qoDuYuGanEETZ7xb0mrwb4M+PFXMvQFIs7rWNtE0AgW8yFtY6qbqbi276a1c2wctrwVgSJa0XmtAVHSxMgyNxDCXGEcJCBZ7wqMNhE1QUVvg1YKWSlIs3Az/uYcyroubl/4ObXM7xNOEzGzf4qC52fODkTm2gO5ou2mz0y9f6k4TbgDW8BJcGkOus1h0bd5aPyHqRQLUBv5qPEpZAgMBAAECggEABk+5cKyQI8UyfbFUY2XeYLj5/b379fb2L3DwgtHUR2Nl7YfiOCW64QxXCssE5iiiuKUmVB8Sf8QyjmUC2TGKy4mgRw46RB7auQMYre5OkeRX+2xdNKmOVeqWm5Dq2RTS0QtxSgaaSE9wxqQbzS4QyAYM+KcEgmLOtYhZw3kpkyJAcpUcdZoljiQgxWqx4rZOd3f/teQ6Hjbusw6FuWa7fonfk5xj1Inp0DaZDwNfK35vE+PDw8H4IH0bpPzhxI3cXW66Os60RMkeBPK9f+TS0VTovwAggqIciPLScWJMuLMolXqweaOWq5YrJgczej1EgYrU+B4T60euwOmJ5lPZ6QKBgQDa3wej37ZLgTxDXs7GoqJ9Dof6kJn+7cWL7uopkcRVCS2WNDYMsl/jbqPk0LGNSqi2sX5XfhGna6uOgSvZhQXI5bKWwk9npeRGj81XOeapTbpe9soe6HBw5egDsxG79T43wAhuvZOwAjuY+iM26Wxy2p/hxXAFldhxmYDYztuVLQKBgQC2HnoEUYU0rOBdIfWGqwPoMlU/mj7MrkE7PsJiKkE1dRmaleJrTv1zWNJpgJ+klzF+NVEyA3u8ej7FArSb/vQ4kAwIvsn0FBSvY0fcZ/gmVSKD+Z42WHpwJqrNruTKOJg3aA8rYsKICFND1OXMsSkk1gzE1m5CBexMjsTmc3UdXQKBgQCKuCq+eW6vokRQqslBahi0TD5w169SvN6k1xMAr8uQ3dVPyt2q5G8T1a74ujCeTYBq8koSJ+wGgZ5lHodtQPsuni63kIYFOkZZVpEdxKvmCEakI6RtPILveze3CIqn50K80PBHR85QEso1JeylxAIhNWF6FcnvME7TiSf5wfm4LQKBgFNJHr3o1gUf5j9RL2qVvOSsWAYNMRkDu7svWU/xSP78fWgPkYtHhWsBvMAY3Wk056JzGZ3IsAai1R/du+D3OJLBdW9uaQchQ9Btk8h9F6PYHT/DoRHzZpLxa/1CNUkxlpMIGJ/bu2DghcuoiisQ/eLlrNM7yRKSiNz+EZfeRznVAoGBAJvLRcR/4k4IJUrnITQA29RPW+qvH9XBuZ3clR59VdgMPxAMpZbs6anHRbgXK8COJkVLpj/Q//TpLc3+Xrlm5REkYtT4Hs3lw8aFv8qG8PGo5zGE5ua899q188hyjmsDaz5ySvtyEN8Dnkr+9Qpt9kJu/CQzXItQFB8riHEFiEWS")
private val RSA1024_PUB: ByteArray = Base64.getDecoder().decode("MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCv+d4cF+2cUlyNft/XjQBuZC7LdSizDappA20cT+EedqEQgAjyNZSXx9HJGlTIgEv2/JfDxAcBF4Y+yMwjDfwu21jsHelol3RIuHeB5HcB5syrm8IQcT0pYbJVKQPPgkyS4ezMydQAN8Gg3WI1/T66SdBxlaPjEOJ5rO6UQREnQwIDAQAB")
private val RSA1024_PRI: ByteArray = Base64.getDecoder().decode("MIICdgIBADANBgkqhkiG9w0BAQEFAASCAmAwggJcAgEAAoGBAK/53hwX7ZxSXI1+39eNAG5kLst1KLMNqmkDbRxP4R52oRCACPI1lJfH0ckaVMiAS/b8l8PEBwEXhj7IzCMN/C7bWOwd6WiXdEi4d4HkdwHmzKubwhBxPSlhslUpA8+CTJLh7MzJ1AA3waDdYjX9PrpJ0HGVo+MQ4nms7pRBESdDAgMBAAECgYB3qyy+4ArGjj/APTJNa+aKK3ijBUYrFTT4esr9QNjvFW8MQHVU+NjWqpzf7BcRziVajYVLLIgy1uOE2JnxkLYXqnmBkNss515fJ/9WZB2y41/n6uHGPdJgH6DQpwWbRNUZHwLRln6IwI0sybjabusBRPXHr7krgKbj4tsCi8nlcQJBANhrs1jvfOnkNnQtBeVu2NArDR9ZSeKpoR0ksWCYxzkG0owQNNe3TV7KSxRP3Vih8zImnIoxRaoPNmWbQKoYXcsCQQDQKKUVwgOa4w3hwLbUv6P0oIghg/TONOFdjV5BqhKm44DigIdHt3TVRG/gQdUUgBoOOD/MC2QX26blMtdLAi1pAkEAhvQqA0RbzXHcrvdAXQCRPMYLyceg9jG24Ph3j3fVi28ArgyRFw8btQdKaCEhMtrSTyyaouX0vgX8csGsQiUtnwJACC6QzpohqiTils0MYrBlsWfd8fNN3A0YDqVP3yTgNs8accy7hIYhgYB/JUFxLq0aWRS87ThFZuqrVLb632fmgQJAA10TsPrOHEtZPakDyhkbpFkBn59OXdmnNwZTMxepsxw7I637L6qrBnnWIvURXrzgYsFyKVsUxpX3JfhBrAELEw==")
private val EC256_PUB: ByteArray = Base64.getDecoder().decode("MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAElJx84NVQFvcoqsCUu+pf/PE25hoi85XVHPKIceknHQcaAYtmq5ZtKRv8njpKzUDLfls21++qMY88l7KA85F5jQ==")
private val EC256_PRI: ByteArray = Base64.getDecoder().decode("MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQglV9gp8Hz0IHp//zsRWcwJ0jdDM47AKfvmShT5bNFGvChRANCAASUnHzg1VAW9yiqwJS76l/88TbmGiLzldUc8ohx6ScdBxoBi2arlm0pG/yeOkrNQMt+WzbX76oxjzyXsoDzkXmN")
private val EC384_PUB: ByteArray = Base64.getDecoder().decode("MHYwEAYHKoZIzj0CAQYFK4EEACIDYgAE4Cm3zFGnMUwg8iZwlmpJGOl+kn3W0mk43MiQ1P5d8xB1lF5vO5w79YjbHklUpyMXoqBpByD4nYSII5q8qEy7bYWe6SFXQK9ehOOe1789MsZR9xTbxfaMh5u5TPkYq7dq")
private val EC384_PRI: ByteArray = Base64.getDecoder().decode("MIG2AgEAMBAGByqGSM49AgEGBSuBBAAiBIGeMIGbAgEBBDDK3eNHxq+dmgMunGZmsmtllisM7mzAugD4I3GSJjKnKxXupPVG5F1T9vKNFNHTyTuhZANiAATgKbfMUacxTCDyJnCWakkY6X6SfdbSaTjcyJDU/l3zEHWUXm87nDv1iNseSVSnIxeioGkHIPidhIgjmryoTLtthZ7pIVdAr16E457Xvz0yxlH3FNvF9oyHm7lM+Rirt2o=")

fun main() {
    // ---------------- cryptoUtils ----------------
    run {
        rec("cryptoUtils", "c01 toHex empty=" + bytesOf().toHexString())
        rec("cryptoUtils", "c02 toHex bin=" + bytesOf(0, 1, 15, 16, 127, 128, 255).toHexString())
        rec("cryptoUtils", "c03 hexToBytes lower=" + "00ff10ab".hexToByteArray().toHexString())
        rec("cryptoUtils", "c04 hexToBytes upper=" + "00FF".hexToByteArray().toHexString())
        rec("cryptoUtils", "c05 hexToBytes empty len=" + "".hexToByteArray().size)
        rec("cryptoUtils", "c06 hexToBytes odd threw=" + threw { "abc".hexToByteArray() })
        rec("cryptoUtils", "c07 hexToBytes odd msg=" + errText { "abc".hexToByteArray() })
        rec("cryptoUtils", "c08 hexToBytes bad threw=" + threw { "zz".hexToByteArray() })
        rec("cryptoUtils", "c09 base64 f=" + bytesOf(0x66).toBase64())
        rec("cryptoUtils", "c10 base64 fo=" + bytesOf(0x66, 0x6f).toBase64())
        rec("cryptoUtils", "c11 base64 foobar=" + "foobar".toByteArray().toBase64())
        rec("cryptoUtils", "c12 base64 empty=" + ByteArray(0).toBase64())
        rec("cryptoUtils", "c13 base64 bin=" + bytesOf(0, 255, 16).toBase64())
        rec("cryptoUtils", "c14 base64ToBytes std=" + "Zm9vYmFy".base64ToByteArray().toHexString())
        rec("cryptoUtils", "c15 base64ToBytes nopad1=" + "Zg".base64ToByteArray().toHexString())
        rec("cryptoUtils", "c16 base64ToBytes nopad2=" + "Zm8".base64ToByteArray().toHexString())
        rec("cryptoUtils", "c17 base64ToBytes urlsafe=" + "-_-_".base64ToByteArray().toHexString())
        rec("cryptoUtils", "c18 base64ToBytes ws=" + " Z m 9 v \nYmFy ".base64ToByteArray().toHexString())
        rec("cryptoUtils", "c19 base64ToBytes empty len=" + "".base64ToByteArray().size)
        rec("cryptoUtils", "c20 digest MD5 abc=" + digest("MD5", "abc".toByteArray()).toHexString())
        rec("cryptoUtils", "c21 digest SHA-1 abc=" + digest("SHA-1", "abc".toByteArray()).toHexString())
        rec("cryptoUtils", "c22 digest SHA-256 abc=" + digest("SHA-256", "abc".toByteArray()).toHexString())
        rec("cryptoUtils", "c23 digest SHA256 abc=" + digest("SHA256", "abc".toByteArray()).toHexString())
        rec("cryptoUtils", "c24 digest SHA-512 abc=" + digest("SHA-512", "abc".toByteArray()).toHexString())
        rec("cryptoUtils", "c25 digest SHA-256 empty=" + digest("SHA-256", ByteArray(0)).toHexString())
        rec("cryptoUtils", "c26 digest SHA-256 bin=" + digest("SHA-256", bytesOf(0, 255, 16, 128)).toHexString())
        rec("cryptoUtils", "c27 digest SHA-256 stream=" + digest("SHA-256", ByteArrayInputStream("abc".toByteArray())).toHexString())
        rec("cryptoUtils", "c28 hmac SHA256 jefe=" + hmac("HmacSHA256", "Jefe".toByteArray(), "what do ya want for nothing?".toByteArray()).toHexString())
        rec("cryptoUtils", "c29 hmac SHA1 jefe=" + hmac("HmacSHA1", "Jefe".toByteArray(), "what do ya want for nothing?".toByteArray()).toHexString())
        rec("cryptoUtils", "c30 hmac MD5 jefe=" + hmac("HmacMD5", "Jefe".toByteArray(), "what do ya want for nothing?".toByteArray()).toHexString())
        rec("cryptoUtils", "c31 hmac SHA512 jefe=" + hmac("HmacSHA512", "Jefe".toByteArray(), "what do ya want for nothing?".toByteArray()).toHexString())
        rec("cryptoUtils", "c32 hmac SHA384 jefe=" + hmac("HmacSHA384", "Jefe".toByteArray(), "what do ya want for nothing?".toByteArray()).toHexString())
        rec("cryptoUtils", "c33 hmac SHA256 longkey=" + hmac("HmacSHA256", ByteArray(131) { 0xaa.toByte() }, "Test Using Larger Than Block-Size Key - Hash Key First".toByteArray()).toHexString())
        rec("cryptoUtils", "c34 hmac SHA256 emptydata=" + hmac("HmacSHA256", "Jefe".toByteArray(), ByteArray(0)).toHexString())
        rec("cryptoUtils", "c35 hmac emptykey threw=" + threw { hmac("HmacSHA256", ByteArray(0), "data".toByteArray()) })
        rec("cryptoUtils", "c36 hmac emptykey msg=" + errText { hmac("HmacSHA256", ByteArray(0), "data".toByteArray()) })
        rec("cryptoUtils", "c37 helper sha256 legado=" + digest("SHA-256", "legado".toByteArray()).toHexString())
        rec("cryptoUtils", "c38 helper sha256 empty=" + digest("SHA-256", ByteArray(0)).toHexString())
        rec("cryptoUtils", "c39 helper sha256 unicode=" + digest("SHA-256", "中文🔒".toByteArray()).toHexString())
        rec("cryptoUtils", "c40 helper sha256Bytes abc=" + digest("SHA-256", "abc".toByteArray()).toHexString())
    }

    // ---------------- symmetric ----------------
    fun aesEcb(): SymmetricCryptoAndroid = SymmetricCryptoAndroid("AES/ECB/PKCS5Padding", KEY16.toByteArray())
    fun aesCbc(): SymmetricCryptoAndroid = SymmetricCryptoAndroid("AES/CBC/PKCS5Padding", KEY16.toByteArray()).setIv(IV16)
    run {
        rec("symmetric", "c01 aes ecb hex=" + aesEcb().encryptHex("hello world"))
        rec("symmetric", "c02 aes default hex=" + SymmetricCryptoAndroid("AES", KEY16.toByteArray()).encryptHex("hello world"))
        rec("symmetric", "c03 aes ecb roundtrip=" + aesEcb().decryptStr(aesEcb().encrypt("hello world")))
        rec("symmetric", "c04 aes ecb decryptStr hex=" + aesEcb().decryptStr(aesEcb().encryptHex("hello world")))
        rec("symmetric", "c05 aes ecb decryptStr base64=" + aesEcb().decryptStr(aesEcb().encryptBase64("hello world")))
        rec("symmetric", "c06 aes ecb decryptHex=" + aesEcb().decryptHex(aesEcb().encryptHex("hello world")).toHexString())
        rec("symmetric", "c07 aes ecb decryptBase64=" + aesEcb().decryptBase64(aesEcb().encryptBase64("hello world")).toHexString())
        rec("symmetric", "c08 aes ecb bytes=" + aesEcb().encryptHex("hello world".toByteArray()))
        rec("symmetric", "c09 aes ecb stream=" + aesEcb().encrypt(ByteArrayInputStream("hello world".toByteArray())).toHexString())
        rec("symmetric", "c10 aes cbc setSelf=" + SymmetricCryptoAndroid("AES/CBC/PKCS5Padding", KEY16.toByteArray()).let { (it.setIv(IV16) === it).toString() })
        rec("symmetric", "c11 aes cbc hex=" + aesCbc().encryptHex("hello world"))
        rec("symmetric", "c12 aes cbc roundtrip=" + aesCbc().decryptStr(aesCbc().encrypt("hello world")))
        rec("symmetric", "c13 aes cbc b64=" + aesCbc().encryptBase64("hello world"))
        rec("symmetric", "c14 aes nopad hex=" + SymmetricCryptoAndroid("AES/ECB/NoPadding", KEY16.toByteArray()).encryptHex("0123456789abcdef"))
        rec("symmetric", "c15 aes nopad roundtrip=" + SymmetricCryptoAndroid("AES/ECB/NoPadding", KEY16.toByteArray()).decryptStr(SymmetricCryptoAndroid("AES/ECB/NoPadding", KEY16.toByteArray()).encryptHex("0123456789abcdef")))
        rec("symmetric", "c16 aes nopad badlen threw=" + threw { SymmetricCryptoAndroid("AES/ECB/NoPadding", KEY16.toByteArray()).encrypt("12345") })
        rec("symmetric", "c17 aes utf8 charset b64=" + aesEcb().encryptBase64("café", "UTF-8"))
        rec("symmetric", "c18 aes iso charset hex=" + aesEcb().encrypt("café", "ISO-8859-1").toHexString())
        rec("symmetric", "c19 aes iso charset b64=" + aesEcb().encryptBase64("café", Charsets.ISO_8859_1))
        rec("symmetric", "c20 aes random key roundtrip=" + SymmetricCryptoAndroid("AES/ECB/PKCS5Padding", null).let { it.decryptStr(it.encrypt("random key")) })
        rec("symmetric", "c21 3des ecb hex=" + SymmetricCryptoAndroid("DESede/ECB/PKCS5Padding", KEY24.toByteArray()).encryptHex("legado crypto"))
        rec("symmetric", "c22 3des ecb roundtrip=" + SymmetricCryptoAndroid("DESede/ECB/PKCS5Padding", KEY24.toByteArray()).let { it.decryptStr(it.encrypt("legado crypto")) })
        rec("symmetric", "c23 3des cbc hex=" + SymmetricCryptoAndroid("DESede/CBC/PKCS5Padding", KEY24.toByteArray()).setIv(IV8).encryptHex("legado crypto"))
        rec("symmetric", "c24 3des trunc hex=" + SymmetricCryptoAndroid("DESede/ECB/PKCS5Padding", (KEY24 + "01234567").toByteArray()).encryptHex("legado crypto"))
        rec("symmetric", "c25 aes cbc base64 decrypt=" + aesCbc().decryptStr(aesCbc().encryptBase64("hello world")))
    }

    // ---------------- backupAes ----------------
    run {
        LocalConfig.password = "test-password"
        val c1 = BackupAES().encryptHex("backup payload")
        rec("backupAes", "c01 password=test-password hex=" + c1)
        rec("backupAes", "c02 roundtrip=" + BackupAES().decryptStr(c1))
        LocalConfig.password = null
        val c3 = BackupAES().encryptHex("backup payload")
        rec("backupAes", "c03 null pwd hex=" + c3)
        LocalConfig.password = ""
        rec("backupAes", "c04 empty pwd equals null=" + (BackupAES().encryptHex("backup payload") == c3))
        LocalConfig.password = "second-password"
        rec("backupAes", "c05 second pwd hex=" + BackupAES().encryptHex("backup payload"))
    }

    // ---------------- asymmetric ----------------
    fun rsa2048Cipher(algorithm: String): AsymmetricCrypto =
        AsymmetricCrypto(algorithm).setPublicKey(RSA2048_PUB).setPrivateKey(RSA2048_PRI)
    fun rsa1024Cipher(algorithm: String): AsymmetricCrypto =
        AsymmetricCrypto(algorithm).setPublicKey(RSA1024_PUB).setPrivateKey(RSA1024_PRI)
    run {
        rec("asymmetric", "c01 pkcs1 setSelf=" + AsymmetricCrypto("RSA/ECB/PKCS1Padding").let {
            (it.setPublicKey(RSA2048_PUB) === it && it.setPrivateKey(RSA2048_PRI) === it).toString()
        })
        rec("asymmetric", "c02 pkcs1 roundtrip=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").let { it.decryptStr(it.encrypt("hello rsa"), false) })
        rec("asymmetric", "c03 pkcs1 cipherLen=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").encrypt("hello rsa").size)
        rec("asymmetric", "c04 pkcs1 multi cipherLen=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").encrypt(ByteArray(600) { (it % 251).toByte() }).size)
        rec("asymmetric", "c05 pkcs1 multi roundtrip=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").let {
            val data = ByteArray(600) { i -> (i % 251).toByte() }
            it.decrypt(it.encrypt(data), false).contentEquals(data)
        })
        rec("asymmetric", "c06 pkcs1 hex roundtrip=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").let { it.decryptStr(it.encryptHex("hello rsa"), false) })
        rec("asymmetric", "c07 pkcs1 b64 roundtrip=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").let { it.decryptStr(it.encryptBase64("hello rsa"), false) })
        rec("asymmetric", "c08 pkcs1 decryptHex=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").let {
            val hex = it.encryptHex("hello rsa")
            String(it.decryptHex(hex, false), Charsets.UTF_8)
        })
        rec("asymmetric", "c09 pkcs1 decryptBase64=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").let {
            val b64 = it.encryptBase64("hello rsa")
            String(it.decryptBase64(b64, false), Charsets.UTF_8)
        })
        rec("asymmetric", "c10 pkcs1 private encrypt roundtrip=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").let {
            it.decryptStr(it.encrypt("hello rsa", false), true)
        })
        rec("asymmetric", "c11 pkcs1 unicode roundtrip=" + rsa2048Cipher("RSA/ECB/PKCS1Padding").let { it.decryptStr(it.encrypt("鸿蒙加密🔒"), false) })
        rec("asymmetric", "c12 rsa1024 cipherLen=" + rsa1024Cipher("RSA/ECB/PKCS1Padding").encrypt("hello rsa").size)
        rec("asymmetric", "c13 rsa1024 roundtrip=" + rsa1024Cipher("RSA/ECB/PKCS1Padding").let { it.decryptStr(it.encrypt("hello rsa"), false) })
        rec("asymmetric", "c14 nopad hex=" + rsa2048Cipher("RSA/ECB/NoPadding").encryptHex(ByteArray(256) { (it and 0xff).toByte() }))
        rec("asymmetric", "c15 nopad decrypt roundtrip=" + rsa2048Cipher("RSA/ECB/NoPadding").let {
            val raw = ByteArray(256) { i -> (i and 0xff).toByte() }
            val ct = it.encryptHex(raw)
            it.decryptHex(ct, false).toHexString() == raw.toHexString()
        })
        rec("asymmetric", "c16 oaep roundtrip=" + rsa2048Cipher("RSA/ECB/OAEPWithSHA-256AndMGF1Padding").let { it.decryptStr(it.encrypt("oaep text"), false) })
        rec("asymmetric", "c17 oaep cipherLen=" + rsa2048Cipher("RSA/ECB/OAEPWithSHA-256AndMGF1Padding").encrypt("oaep text").size)
        rec("asymmetric", "c18 oaep multi cipherLen=" + rsa2048Cipher("RSA/ECB/OAEPWithSHA-256AndMGF1Padding").encrypt(ByteArray(400) { (it % 251).toByte() }).size)
        rec("asymmetric", "c19 oaep multi roundtrip=" + rsa2048Cipher("RSA/ECB/OAEPWithSHA-256AndMGF1Padding").let {
            val data = ByteArray(400) { i -> (i % 251).toByte() }
            it.decrypt(it.encrypt(data), false).contentEquals(data)
        })
        rec("asymmetric", "c20 bad string key threw=" + threw { AsymmetricCrypto("RSA/ECB/PKCS1Padding").setPublicKey("not-a-key") })
        rec("asymmetric", "c21 ctor created=" + (AsymmetricCrypto("RSA/ECB/PKCS1Padding") != null).toString())
    }

    // ---------------- sign ----------------
    run {
        rec("sign", "c01 noPrivate msg=" + errText { Sign("SHA256withRSA").sign("x") })
        rec("sign", "c02 noPublic msg=" + errText { Sign("SHA256withRSA").verify(ByteArray(0), ByteArray(0)) })
        rec("sign", "c03 setSelf=" + Sign("SHA256withRSA").let {
            val a = it.setPublicKey(RSA2048_PUB) === it
            val b = it.setPrivateKey(RSA2048_PRI) === it
            a.toString() + "," + b.toString()
        })
        rec("sign", "c04 sha256withrsa signHex=" + Sign("SHA256withRSA").setPrivateKey(RSA2048_PRI).signHex("legado sign test"))
        rec("sign", "c05 sha256withrsa verify=" + Sign("SHA256withRSA").setPrivateKey(RSA2048_PRI).setPublicKey(RSA2048_PUB).let {
            it.verify("legado sign test".toByteArray(), it.sign("legado sign test"))
        })
        rec("sign", "c06 sha256withrsa tamperedData=" + Sign("SHA256withRSA").setPrivateKey(RSA2048_PRI).setPublicKey(RSA2048_PUB).let {
            val sig = it.sign("legado sign test")
            it.verify("legado sign tesT".toByteArray(), sig)
        })
        rec("sign", "c07 sha256withrsa tamperedSig=" + Sign("SHA256withRSA").setPrivateKey(RSA2048_PRI).setPublicKey(RSA2048_PUB).let {
            val sig = it.sign("legado sign test")
            val bad = sig.copyOf()
            bad[bad.size - 1] = (bad[bad.size - 1].toInt() xor 0x01).toByte()
            it.verify("legado sign test".toByteArray(), bad)
        })
        rec("sign", "c08 sha1withrsa signHex=" + Sign("SHA1withRSA").setPrivateKey(RSA2048_PRI).signHex("legado sign test"))
        rec("sign", "c09 sha384withrsa signHex=" + Sign("SHA384withRSA").setPrivateKey(RSA2048_PRI).signHex("legado sign test"))
        rec("sign", "c10 sha512withrsa signHex=" + Sign("SHA512withRSA").setPrivateKey(RSA2048_PRI).signHex("legado sign test"))
        rec("sign", "c11 md5withrsa signHex=" + Sign("MD5withRSA").setPrivateKey(RSA2048_PRI).signHex("legado sign test"))
        rec("sign", "c12 sha256 signBytes=" + Sign("SHA256withRSA").setPrivateKey(RSA2048_PRI).sign("legado sign test".toByteArray()).toHexString())
        rec("sign", "c13 sha256 signStream=" + Sign("SHA256withRSA").setPrivateKey(RSA2048_PRI).sign(ByteArrayInputStream("legado sign test".toByteArray())).toHexString())
        rec("sign", "c14 rsa1024 signHex=" + Sign("SHA256withRSA").setPrivateKey(RSA1024_PRI).signHex("legado sign test"))
        rec("sign", "c15 rsa1024 verify=" + Sign("SHA256withRSA").setPrivateKey(RSA1024_PRI).setPublicKey(RSA1024_PUB).let {
            it.verify("legado sign test".toByteArray(), it.sign("legado sign test"))
        })
        rec("sign", "c16 ecdsa256 verify=" + Sign("SHA256withECDSA").setPrivateKey(EC256_PRI).setPublicKey(EC256_PUB).let {
            it.verify("legado sign test".toByteArray(), it.sign("legado sign test"))
        })
        rec("sign", "c17 ecdsa256 tamperedData=" + Sign("SHA256withECDSA").setPrivateKey(EC256_PRI).setPublicKey(EC256_PUB).let {
            it.verify("legado sign tesT".toByteArray(), it.sign("legado sign test"))
        })
        rec("sign", "c18 ecdsa256 sigNonEmpty=" + Sign("SHA256withECDSA").setPrivateKey(EC256_PRI).sign("legado sign test").isNotEmpty())
        rec("sign", "c19 ecdsa384 verify=" + Sign("SHA384withECDSA").setPrivateKey(EC384_PRI).setPublicKey(EC384_PUB).let {
            it.verify("legado sign test".toByteArray(), it.sign("legado sign test"))
        })
        rec("sign", "c20 ecdsa384 tamperedData=" + Sign("SHA384withECDSA").setPrivateKey(EC384_PRI).setPublicKey(EC384_PUB).let {
            it.verify("legado sign tesT".toByteArray(), it.sign("legado sign test"))
        })
    }

    val out = StringBuilder("[")
    var firstScenario = true
    for ((name, rows) in scenarios) {
        if (!firstScenario) out.append(",")
        firstScenario = false
        out.append("{\"scenario\":\"").append(name).append("\",\"pages\":[")
        for ((index, row) in rows.withIndex()) {
            if (index > 0) out.append(",")
            out.append("{\"text\":\"").append(esc(row)).append("\"}")
        }
        out.append("]}")
    }
    out.append("]")
    println(out.toString())
}
