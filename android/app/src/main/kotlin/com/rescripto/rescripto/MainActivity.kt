package com.rescripto.rescripto

import android.content.ClipboardManager
import android.content.Intent
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The app's one and only Flutter engine/Activity, and the single place
 * every external entry point (ACTION_PROCESS_TEXT, ACTION_SEND, the Quick
 * Settings tile) hands text into the running app — deliberately not three
 * separate activities. Nothing about "process this selected text" or
 * "share this text in" needs a second Flutter engine or a duplicated
 * provider tree; it only needs this activity to notice a new intent and
 * tell Dart about it. See [RescriptoTileService] for the third caller.
 *
 * [CHANNEL] carries two things, kept deliberately small:
 *   - native -> Dart: "incomingText" (pushed on [onNewIntent], where the
 *     Dart side is already running and its handler is already registered)
 *     and "getInitialIntent" (Dart calls this once at startup to pull
 *     whatever launched a cold start — a push at that point would race
 *     Dart's handler registration, since the engine is still being stood
 *     up when [configureFlutterEngine] runs).
 *   - Dart -> native: "finishProcessText", the one native action a
 *     PROCESS_TEXT round-trip needs — returning EXTRA_PROCESS_TEXT and
 *     finishing the activity. Declining is not a separate message: if the
 *     activity finishes without ever calling setResult(), Android's own
 *     default delivers RESULT_CANCELED to the caller, which is already
 *     the correct behaviour.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** The tile was tapped and its clipboard text hasn't been read yet. */
    private var clipboardRequested = false

    /** Dart has registered its handler, so a push will be received. */
    private var dartReady = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialIntent" -> {
                    result.success(extractIncomingText(intent)?.toMap())
                    dartReady = true
                    noteTileRequest(intent)
                    deliverClipboardIfReady()
                }
                "finishProcessText" -> {
                    val text = call.argument<String>("text")
                    setResult(RESULT_OK, Intent().putExtra(Intent.EXTRA_PROCESS_TEXT, text))
                    finish()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        channel = ch
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        noteTileRequest(intent)
        deliverClipboardIfReady()
        val incoming = extractIncomingText(intent) ?: return
        channel?.invokeMethod("incomingText", incoming.toMap())
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) deliverClipboardIfReady()
    }

    private fun noteTileRequest(intent: Intent?) {
        if (intent?.action != ACTION_TILE_REWRITE) return
        clipboardRequested = true
        // Android hands the same intent back when it recreates the activity.
        // Without this, that would load the clipboard again unasked.
        intent.action = Intent.ACTION_MAIN
    }

    /**
     * Android only lets the focused app read the clipboard, so a tile request
     * waits for both window focus and Dart. Whichever comes last delivers it.
     */
    private fun deliverClipboardIfReady() {
        if (!clipboardRequested || !dartReady || !hasWindowFocus()) return
        clipboardRequested = false
        val clip = getSystemService(ClipboardManager::class.java)?.primaryClip
        val text = if (clip != null && clip.itemCount > 0) {
            clip.getItemAt(0).coerceToText(this)?.toString()?.trim()
        } else {
            null
        }
        if (text.isNullOrEmpty()) {
            Toast.makeText(this, R.string.tile_clipboard_empty, Toast.LENGTH_SHORT).show()
            return
        }
        channel?.invokeMethod("incomingText", IncomingText(text, "tile", false).toMap())
    }

    private data class IncomingText(val text: String, val source: String, val readOnly: Boolean) {
        fun toMap(): Map<String, Any> = mapOf("text" to text, "source" to source, "readOnly" to readOnly)
    }

    private fun extractIncomingText(intent: Intent?): IncomingText? {
        intent ?: return null
        return when {
            intent.action == Intent.ACTION_PROCESS_TEXT && intent.type == "text/plain" -> {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString() ?: return null
                val readOnly = intent.getBooleanExtra(Intent.EXTRA_PROCESS_TEXT_READONLY, false)
                IncomingText(text, "process_text", readOnly)
            }
            intent.action == Intent.ACTION_SEND && intent.type == "text/plain" -> {
                val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return null
                IncomingText(text, "share", false)
            }
            else -> null
        }
    }

    companion object {
        const val CHANNEL = "com.rescripto.rescripto/system"

        /** Fired by [RescriptoTileService] to rewrite the clipboard's text. */
        const val ACTION_TILE_REWRITE = "com.rescripto.rescripto.ACTION_TILE_REWRITE"
    }
}
