package com.bumptech.glide

import probe.Probe

object ProbeCover {
    var fail: Boolean = false
    var path: String = "/cover.jpg"

    fun reset() {
        fail = false
        path = "/cover.jpg"
    }
}

class GlideFuture {
    fun get(): java.io.File {
        if (ProbeCover.fail) throw RuntimeException("cover fail")
        return java.io.File(ProbeCover.path)
    }
}

class GlideRequest {
    fun asFile(): GlideRequest = this

    fun load(model: Any?): GlideRequest {
        Probe.record("glide.load:" + (model?.toString() ?: "null"))
        return this
    }

    fun submit(): GlideFuture = GlideFuture()
}

object Glide {
    fun with(context: Any?): GlideRequest = GlideRequest()
}
