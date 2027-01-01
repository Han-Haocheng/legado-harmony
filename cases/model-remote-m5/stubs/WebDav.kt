package io.legado.app.lib.webdav

import java.io.ByteArrayInputStream
import java.io.InputStream
import android.net.Uri

class Authorization(val username: String = "", val password: String = "")

class WebDavFile(
    val displayName: String,
    val path: String,
    val size: Long,
    val lastModify: Long,
    val isDir: Boolean,
)

object WebDavStubState {
    val makeAsDirCalls: MutableList<String> = mutableListOf()
    val listFilesByPath: MutableMap<String, List<WebDavFile>> = mutableMapOf()
    val fileByPath: MutableMap<String, WebDavFile?> = mutableMapOf()
    val downloadBytesByPath: MutableMap<String, ByteArray> = mutableMapOf()
    val uploadContent: MutableList<String> = mutableListOf()
    val uploadFiles: MutableList<String> = mutableListOf()
    val deleteCalls: MutableList<String> = mutableListOf()
    val contentBytesByUri: MutableMap<String, ByteArray> = mutableMapOf()
    fun reset() {
        makeAsDirCalls.clear(); listFilesByPath.clear(); fileByPath.clear(); downloadBytesByPath.clear()
        uploadContent.clear(); uploadFiles.clear(); deleteCalls.clear(); contentBytesByUri.clear()
    }
}

class WebDav(val url: String, val authorization: Authorization) {
    suspend fun makeAsDir(): Boolean {
        WebDavStubState.makeAsDirCalls.add(url)
        return true
    }
    suspend fun listFiles(): List<WebDavFile> = WebDavStubState.listFilesByPath[url] ?: emptyList()
    suspend fun getWebDavFile(): WebDavFile? = WebDavStubState.fileByPath[url]
    suspend fun downloadInputStream(): InputStream {
        return ByteArrayInputStream(WebDavStubState.downloadBytesByPath[url] ?: ByteArray(0))
    }
    suspend fun upload(uri: Uri) {
        val bytes = WebDavStubState.contentBytesByUri[uri.toString()] ?: ByteArray(0)
        WebDavStubState.uploadContent.add(url + "|" + bytes.toString(Charsets.UTF_8))
    }
    suspend fun upload(path: String) {
        WebDavStubState.uploadFiles.add(url + "|" + path)
    }
    suspend fun delete(): Boolean {
        WebDavStubState.deleteCalls.add(url)
        return true
    }
}
