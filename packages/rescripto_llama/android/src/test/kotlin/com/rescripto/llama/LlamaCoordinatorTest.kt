package com.rescripto.llama

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LlamaCoordinatorTest {
    /** Cancels like the native side: every id up to the highest one given. */
    private class FakeNative : LlamaCoordinator.Native {
        val calls = mutableListOf<String>()
        var loadError: String? = null
        private var cancelledUpTo = 0L

        override fun load(config: ModelConfig): String? {
            calls += "load ${config.path}"
            return loadError
        }

        override fun unload() {
            calls += "unload"
        }

        override fun cancelUpTo(id: Long) {
            cancelledUpTo = maxOf(cancelledUpTo, id)
        }

        fun isCancelled(id: Long) = id <= cancelledUpTo
    }

    private val native = FakeNative()
    private val coordinator = LlamaCoordinator(native)
    private val modelA = ModelConfig("a.gguf", 4, 2048, 512)
    private val modelB = ModelConfig("b.gguf", 4, 2048, 512)

    /** Runs a generation; [during] happens while it is running. */
    private fun LlamaCoordinator.Session.rewrite(id: Long, during: () -> Unit = {}): String {
        var output = ""
        val error = generate(id) { nativeId ->
            during()
            if (!native.isCancelled(nativeId)) output = "text"
            null
        }
        return error ?: output
    }

    @Test
    fun `a window opened after another closed can still rewrite`() {
        val first = coordinator.openSession()
        first.load(modelA)
        assertEquals("text", first.rewrite(1))
        first.cancelAll()
        first.unload()

        val second = coordinator.openSession()
        second.load(modelA)
        assertEquals("text", second.rewrite(1))
    }

    @Test
    fun `closing one window leaves the other window's model and rewrites alone`() {
        val main = coordinator.openSession()
        val textMenu = coordinator.openSession()
        main.load(modelA)
        textMenu.load(modelA)
        textMenu.cancelAll()
        textMenu.unload()

        assertEquals("text", main.rewrite(1))
        assertEquals(listOf("load a.gguf"), native.calls)
    }

    @Test
    fun `closing one window does not stop a rewrite running in another`() {
        val main = coordinator.openSession()
        val textMenu = coordinator.openSession()
        main.load(modelA)
        assertEquals("text", main.rewrite(1) { textMenu.cancelAll() })
    }

    @Test
    fun `cancelling stops the window's own running and waiting rewrites only`() {
        val main = coordinator.openSession()
        main.load(modelA)
        assertEquals("", main.rewrite(1) { main.cancelUpTo(2) })
        assertEquals("", main.rewrite(2))
        assertEquals("text", main.rewrite(3))
    }

    @Test
    fun `a window gets its own model back after another window loaded a different one`() {
        val main = coordinator.openSession()
        val textMenu = coordinator.openSession()
        main.load(modelA)
        textMenu.load(modelB)
        assertEquals("text", main.rewrite(1))
        assertEquals(listOf("load a.gguf", "load b.gguf", "load a.gguf"), native.calls)
    }

    @Test
    fun `the last window to close frees the model`() {
        val main = coordinator.openSession()
        val textMenu = coordinator.openSession()
        main.load(modelA)
        textMenu.load(modelA)
        main.unload()
        textMenu.unload()
        textMenu.unload()
        assertEquals(listOf("load a.gguf", "unload"), native.calls)
    }

    @Test
    fun `generating without a model or after a failed load reports it`() {
        val main = coordinator.openSession()
        assertTrue(main.rewrite(1).startsWith("MODEL_NOT_LOADED|"))
        native.loadError = "bad file"
        assertEquals("bad file", main.load(modelA))
        assertTrue(main.rewrite(2).startsWith("MODEL_NOT_LOADED|"))
        native.loadError = null
        assertNull(main.load(modelA))
        assertEquals("text", main.rewrite(3))
    }
}
