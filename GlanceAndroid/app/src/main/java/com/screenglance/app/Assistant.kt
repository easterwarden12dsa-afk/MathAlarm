package com.screenglance.app

import android.content.Context
import android.graphics.Bitmap
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/** Screenshot → Gemini → answer card. */
object Assistant {
    private val worker = Executors.newSingleThreadExecutor()

    fun answer(context: Context, screenshot: Bitmap) {
        val app = context.applicationContext
        val gen = Overlay.begin(app)
        val key = Prefs.apiKey(app)
        if (key.isEmpty()) {
            Overlay.show(app, gen, Overlay.Kind.ERROR, "Add your free Gemini API key in the Glance app first.")
            return
        }
        val model = Prefs.model(app)
        // Copy now: the system may recycle the screenshot once the session closes.
        val bitmap = prepare(screenshot)
        worker.execute {
            val jpeg = encode(bitmap)
            val result = runCatching { Gemini.ask(key, model, jpeg, "Help me with what's on my screen.") }
            result.onSuccess { Overlay.show(app, gen, Overlay.Kind.ANSWER, it) }
            result.onFailure { e ->
                val msg = when (e) {
                    is Gemini.GeminiException -> e.message ?: "Something went wrong."
                    is java.net.UnknownHostException, is java.net.SocketTimeoutException, is java.net.ConnectException ->
                        "No internet connection (or Gemini didn't answer in time)."
                    else -> "Something went wrong: ${e.javaClass.simpleName}"
                }
                Overlay.show(app, gen, Overlay.Kind.ERROR, msg)
            }
        }
    }

    /** Software copy, at most 1600 px on the long side (plenty for reading text, and faster). */
    private fun prepare(src: Bitmap): Bitmap {
        val soft = if (src.config == Bitmap.Config.HARDWARE) src.copy(Bitmap.Config.ARGB_8888, false) else src.copy(src.config ?: Bitmap.Config.ARGB_8888, false)
        val longSide = maxOf(soft.width, soft.height)
        if (longSide <= 1600) return soft
        val scale = 1600f / longSide
        return Bitmap.createScaledBitmap(soft, (soft.width * scale).toInt(), (soft.height * scale).toInt(), true)
    }

    private fun encode(b: Bitmap): ByteArray {
        val out = ByteArrayOutputStream()
        b.compress(Bitmap.CompressFormat.JPEG, 82, out)
        return out.toByteArray()
    }
}
