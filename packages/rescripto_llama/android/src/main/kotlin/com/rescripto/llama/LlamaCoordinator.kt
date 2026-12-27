package com.rescripto.llama

internal data class ModelConfig(
    val path: String,
    val threads: Int,
    val contextSize: Int,
    val batchSize: Int,
)

/**
 * Shares the process's one native model between Flutter engines.
 *
 * Every Rescripto window has its own Flutter engine, and so its own plugin
 * instance, but they all share one process and one native library. Closing a
 * window does not end the process either: Android keeps it and reuses it for
 * the next window. So nothing a window does here may outlive it or reach
 * another window's work.
 *
 * [Session.load], [Session.unload] and [Session.generate] must run on the one
 * worker thread. Cancellation may come from any thread.
 */
internal class LlamaCoordinator(private val native: Native) {
    interface Native {
        /** Replaces the loaded model. Null on success, otherwise a reason. */
        fun load(config: ModelConfig): String?
        fun unload()

        /** Stops every generation whose native id is [id] or lower, for good. */
        fun cancelUpTo(id: Long)
    }

    private class Running(val session: Session, val id: Long, val nativeId: Long)

    // Worker thread only.
    private var loaded: ModelConfig? = null
    private val sessionsWithModel = mutableSetOf<Session>()

    // Guarded by lock.
    private val lock = Any()
    private var running: Running? = null
    private var lastNativeId = 0L

    fun openSession() = Session()

    inner class Session {
        private var wanted: ModelConfig? = null
        private var cancelledUpTo = 0L

        /** Null on success, otherwise a readable reason. */
        fun load(config: ModelConfig): String? {
            wanted = config
            sessionsWithModel += this
            val error = ensureLoaded(config)
            if (error != null) forgetModel()
            return error
        }

        /** Frees the model unless another window still uses it. */
        fun unload() {
            forgetModel()
            val current = loaded ?: return
            if (sessionsWithModel.any { it.wanted == current }) return
            native.unload()
            loaded = null
        }

        /**
         * Calls [run] with a native id that no other generation in this
         * process has used. Dart numbers generations per engine, so its [id]s
         * repeat between windows. Returns null, or `CODE|message` on failure.
         */
        fun generate(id: Long, run: (nativeId: Long) -> String?): String? {
            val config = wanted ?: return "MODEL_NOT_LOADED|No model is loaded."
            if (isCancelled(id)) return null
            // Another window may have loaded a different model since.
            ensureLoaded(config)?.let { return "MODEL_LOAD_FAILED|$it" }

            val nativeId = synchronized(lock) {
                if (id <= cancelledUpTo) return null
                lastNativeId += 1
                running = Running(this, id, lastNativeId)
                lastNativeId
            }
            try {
                return run(nativeId)
            } finally {
                synchronized(lock) { running = null }
            }
        }

        /** Stops this window's generations numbered [id] or lower. */
        fun cancelUpTo(id: Long) = synchronized(lock) {
            cancelledUpTo = maxOf(cancelledUpTo, id)
            val current = running
            if (current != null && current.session === this && current.id <= id) {
                native.cancelUpTo(current.nativeId)
            }
        }

        fun cancelAll() = cancelUpTo(Long.MAX_VALUE)

        private fun isCancelled(id: Long) = synchronized(lock) { id <= cancelledUpTo }

        private fun forgetModel() {
            wanted = null
            sessionsWithModel -= this
        }
    }

    private fun ensureLoaded(config: ModelConfig): String? {
        if (loaded == config) return null
        loaded = null
        val error = native.load(config)
        if (error == null) loaded = config
        return error
    }
}
