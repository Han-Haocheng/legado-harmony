package io.legado.app.data.entities

class BookSourceDisplayHost(var variableComment: String?) {
    fun getDisplayVariableComment(otherComment: String): String {
        return if (variableComment.isNullOrBlank()) {
            otherComment
        } else {
            "${variableComment}\n$otherComment"
        }
    }

}
