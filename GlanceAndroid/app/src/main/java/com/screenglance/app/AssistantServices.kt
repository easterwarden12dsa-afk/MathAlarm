package com.screenglance.app

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.service.voice.VoiceInteractionService
import android.service.voice.VoiceInteractionSession
import android.service.voice.VoiceInteractionSessionService
import android.speech.RecognitionService
import android.view.View

/** Registers Glance as a "Digital assistant app". */
class GlanceInteractionService : VoiceInteractionService()

class GlanceSessionService : VoiceInteractionSessionService() {
    override fun onNewSession(args: Bundle?): VoiceInteractionSession = GlanceSession(this)
}

/** Android requires an assistant to name a recognition service; Glance doesn't use speech. */
class GlanceRecognitionService : RecognitionService() {
    override fun onStartListening(recognizerIntent: Intent?, listener: RecognitionService.Callback?) {}
    override fun onCancel(listener: RecognitionService.Callback?) {}
    override fun onStopListening(listener: RecognitionService.Callback?) {}
}

/**
 * One press of the assistant button. If an answer is showing, the press hides it.
 * Otherwise Android hands over a screenshot of the current screen, and Glance answers it.
 */
class GlanceSession(context: Context) : VoiceInteractionSession(context) {
    private val handler = Handler(Looper.getMainLooper())
    private var shown = false
    private var done = false
    private var gotScreenshot = false
    private var screenshot: Bitmap? = null

    override fun onCreate() {
        super.onCreate()
        window?.window?.let { w ->
            w.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            w.setDimAmount(0f)
        }
    }

    // No UI of its own: the answer goes in the overlay card.
    override fun onCreateContentView(): View = View(context).apply { setBackgroundColor(Color.TRANSPARENT) }

    override fun onShow(args: Bundle?, showFlags: Int) {
        super.onShow(args, showFlags)
        shown = true
        done = false

        if (Overlay.active) {           // second press: hide the answer
            wrapUp()
            Overlay.hide()
            return
        }
        if (!Overlay.canDraw(context)) {
            done = true
            openSetup()
            return
        }
        if (gotScreenshot) {
            process()
            return
        }
        // The screenshot normally arrives a moment later in onHandleScreenshot.
        // If it never does, "Use screenshot" is probably off.
        val waitMs = if (showFlags and VoiceInteractionSession.SHOW_WITH_SCREENSHOT == 0) 1500L else 4000L
        handler.postDelayed({
            if (!done) {
                wrapUp()
                val gen = Overlay.begin(context)
                Overlay.show(context, gen, Overlay.Kind.ERROR,
                    "Glance can't see the screen. Turn on \"Use screenshot\" in Settings → Apps → Default apps → Digital assistant app.")
            }
        }, waitMs)
    }

    @Deprecated("Still the way the screenshot is delivered to assistants")
    override fun onHandleScreenshot(screenshot: Bitmap?) {
        gotScreenshot = true
        this.screenshot = screenshot
        if (shown) process()
    }

    private fun process() {
        if (done) return
        wrapUp()
        val shot = screenshot
        if (shot == null) {
            val gen = Overlay.begin(context)
            Overlay.show(context, gen, Overlay.Kind.ERROR,
                "Android didn't share the screen. Turn on \"Use screenshot\" for the digital assistant app, or this app blocks screenshots (banking and video apps often do).")
            return
        }
        Assistant.answer(context, shot)
    }

    private fun wrapUp() {
        done = true
        handler.removeCallbacksAndMessages(null)
        hide()
    }

    private fun openSetup() {
        val intent = Intent(context, SettingsActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra(SettingsActivity.EXTRA_REASON, "overlay")
        try {
            startAssistantActivity(intent)
        } catch (_: Exception) {
            hide()
        }
    }
}
