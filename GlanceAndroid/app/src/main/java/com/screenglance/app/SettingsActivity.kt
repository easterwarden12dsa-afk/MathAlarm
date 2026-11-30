package com.screenglance.app

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.voice.VoiceInteractionService
import android.text.InputType
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView
import java.util.concurrent.Executors

/** The only screen: setup checklist and options. */
class SettingsActivity : Activity() {
    companion object {
        const val EXTRA_REASON = "reason"
        private const val BG = "#0F0E17"
        private const val CARD = "#1B1928"
        private const val ACCENT = "#FF7A45"
        private const val OK = "#3DDC97"
        private const val MUTED = "#A09DB5"
    }

    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()

    private lateinit var keyInput: EditText
    private lateinit var keyStatus: TextView
    private lateinit var overlayStatus: TextView
    private lateinit var assistantStatus: TextView
    private lateinit var modelInput: EditText
    private lateinit var positionButton: Button
    private lateinit var sizeLabel: TextView

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = Color.parseColor(BG)
        window.navigationBarColor = Color.parseColor(BG)

        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20f), dp(28f), dp(20f), dp(40f))
        }

        col.addView(text("Glance", 34f, bold = true))
        col.addView(text("Press your assistant button anywhere. Glance looks at the screen, works out what you need, and writes the answer on top of it. Press again to hide it.",
            16f, color = MUTED, top = 6f))

        // Step 1: key
        val keyCard = card(col, "1", "Free Gemini API key")
        keyCard.addView(text("Get one free at aistudio.google.com → Get API key. Paste it here.", 14f, color = MUTED))
        keyInput = EditText(this).apply {
            setText(Prefs.apiKey(this@SettingsActivity))
            hint = "AIza…"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            setSingleLine(true)
            setTextColor(Color.WHITE)
            setHintTextColor(Color.parseColor("#66FFFFFF"))
            textSize = 16f
        }
        keyCard.addView(keyInput, matchWrap(top = 8f))
        val keyRow = row()
        keyRow.addView(button("Get a key") { openUrl("https://aistudio.google.com/apikey") }, weight())
        keyRow.addView(View(this), LinearLayout.LayoutParams(dp(10f), 1))
        keyRow.addView(button("Save & test", primary = true) { saveAndTest() }, weight())
        keyCard.addView(keyRow, matchWrap(top = 8f))
        keyStatus = text("", 14f, color = MUTED, top = 8f)
        keyCard.addView(keyStatus)

        // Step 2: overlay
        val ovCard = card(col, "2", "Allow drawing over other apps")
        ovCard.addView(text("This is how the answer appears on top of whatever you're looking at. It never blocks your taps.", 14f, color = MUTED))
        overlayStatus = text("", 15f, bold = true, top = 8f)
        ovCard.addView(overlayStatus)
        ovCard.addView(button("Open setting") {
            startSafely(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
        }, matchWrap(top = 8f))

        // Step 3: assistant
        val asCard = card(col, "3", "Make Glance your digital assistant")
        asCard.addView(text("Settings → Apps → Default apps → Digital assistant app → choose Glance. On the same page, turn on \"Use screenshot\" (and \"Use text from screen\" if you see it).",
            14f, color = MUTED))
        assistantStatus = text("", 15f, bold = true, top = 8f)
        asCard.addView(assistantStatus)
        asCard.addView(button("Open assistant settings") { openAssistantSettings() }, matchWrap(top = 8f))

        // Step 4: button
        val btnCard = card(col, "4", "Your shortcut button")
        btnCard.addView(text(
            "• Pixel and most phones: hold the power button (set it to \"Digital assistant\" in Settings → System → Gestures → Press and hold power button), or swipe up diagonally from a bottom corner.\n" +
            "• Samsung: Settings → Advanced features → Side button → Press and hold → Digital assistant.\n" +
            "• 3-button navigation: hold the Home button.",
            14f, color = MUTED))

        // Options
        val optCard = card(col, "", "Options")
        positionButton = button("") {
            Prefs.setPosition(this, if (Prefs.position(this) == "top") "bottom" else "top")
            refreshOptions()
        }
        optCard.addView(positionButton, matchWrap())
        sizeLabel = text("", 14f, color = MUTED, top = 12f)
        optCard.addView(sizeLabel)
        optCard.addView(SeekBar(this).apply {
            max = 11
            progress = Prefs.textSize(this@SettingsActivity) - 13
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(sb: SeekBar?, p: Int, fromUser: Boolean) {
                    Prefs.setTextSize(this@SettingsActivity, 13 + p)
                    refreshOptions()
                }
                override fun onStartTrackingTouch(sb: SeekBar?) {}
                override fun onStopTrackingTouch(sb: SeekBar?) {}
            })
        }, matchWrap(top = 4f))
        optCard.addView(text("Gemini model", 14f, color = MUTED, top = 12f))
        modelInput = EditText(this).apply {
            setText(Prefs.model(this@SettingsActivity))
            setSingleLine(true)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            setTextColor(Color.WHITE)
            textSize = 16f
        }
        optCard.addView(modelInput, matchWrap())
        optCard.addView(text("\"${Prefs.DEFAULT_MODEL}\" always points to Google's newest fast model on the free tier.", 13f, color = MUTED))

        col.addView(text("Privacy: each press sends a screenshot of your screen to Google's Gemini API. On the free tier Google may use it to improve its products, so hide anything private before pressing.",
            13f, color = MUTED, top = 20f))

        val scroll = ScrollView(this).apply {
            setBackgroundColor(Color.parseColor(BG))
            isFillViewport = true
            fitsSystemWindows = true   // keep clear of the status and navigation bars
            addView(col)
        }
        setContentView(scroll)

        if (intent?.getStringExtra(EXTRA_REASON) == "overlay") {
            keyStatus.text = "Glance needs permission to draw over other apps first (step 2)."
        }
    }

    override fun onResume() {
        super.onResume()
        refreshStatus()
        refreshOptions()
    }

    override fun onPause() {
        super.onPause()
        Prefs.setModel(this, modelInput.text.toString())
        Prefs.setApiKey(this, keyInput.text.toString())
    }

    private fun refreshStatus() {
        val canDraw = Overlay.canDraw(this)
        setStatus(overlayStatus, canDraw, "Allowed", "Not allowed yet")
        val isAssistant = try {
            VoiceInteractionService.isActiveService(this, ComponentName(this, GlanceInteractionService::class.java))
        } catch (_: Exception) {
            false
        }
        setStatus(assistantStatus, isAssistant, "Glance is your assistant", "Not selected yet")
    }

    private fun refreshOptions() {
        positionButton.text = if (Prefs.position(this) == "top") "Answer appears at the top" else "Answer appears at the bottom"
        sizeLabel.text = "Answer text size: ${Prefs.textSize(this)}"
    }

    private fun setStatus(v: TextView, ok: Boolean, yes: String, no: String) {
        v.text = if (ok) "✓ $yes" else "○ $no"
        v.setTextColor(Color.parseColor(if (ok) OK else ACCENT))
    }

    private fun saveAndTest() {
        val key = keyInput.text.toString().trim()
        Prefs.setApiKey(this, key)
        Prefs.setModel(this, modelInput.text.toString())
        if (key.isEmpty()) {
            keyStatus.text = "Paste your key first."
            keyStatus.setTextColor(Color.parseColor(ACCENT))
            return
        }
        keyStatus.text = "Testing…"
        keyStatus.setTextColor(Color.parseColor(MUTED))
        val model = Prefs.model(this)
        worker.execute {
            val r = runCatching { Gemini.ask(key, model, null, "This is a connection test, there is no screenshot. Reply with exactly: Ready") }
            main.post {
                if (r.isSuccess) {
                    keyStatus.text = "✓ Key works ($model)."
                    keyStatus.setTextColor(Color.parseColor(OK))
                } else {
                    keyStatus.text = r.exceptionOrNull()?.message ?: "Test failed."
                    keyStatus.setTextColor(Color.parseColor(ACCENT))
                }
            }
        }
    }

    private fun openAssistantSettings() {
        val tries = listOf(
            Intent(Settings.ACTION_VOICE_INPUT_SETTINGS),
            Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS),
            Intent(Settings.ACTION_SETTINGS),
        )
        for (i in tries) if (startSafely(i)) return
    }

    private fun openUrl(url: String) {
        startSafely(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
    }

    private fun startSafely(i: Intent): Boolean = try {
        startActivity(i)
        true
    } catch (_: Exception) {
        false
    }

    // --- tiny view helpers ---

    private fun text(s: String, size: Float, color: String = "#FFFFFF", bold: Boolean = false, top: Float = 0f) =
        TextView(this).apply {
            text = s
            textSize = size
            setTextColor(Color.parseColor(color))
            if (bold) typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            setLineSpacing(0f, 1.15f)
            if (top > 0) setPadding(0, dp(top), 0, 0)
        }

    private fun button(label: String, primary: Boolean = false, onClick: () -> Unit) =
        Button(this).apply {
            text = label
            isAllCaps = false
            textSize = 15f
            setTextColor(if (primary) Color.BLACK else Color.WHITE)
            background = GradientDrawable().apply {
                cornerRadius = dp(14f).toFloat()
                setColor(Color.parseColor(if (primary) ACCENT else "#2C2940"))
            }
            minHeight = dp(48f)
            setOnClickListener { onClick() }
        }

    private fun row() = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
    }

    private fun weight() = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)

    private fun matchWrap(top: Float = 0f) =
        LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            topMargin = dp(top)
        }

    /** A numbered step card; returns the container to add its contents to. */
    private fun card(parent: LinearLayout, number: String, title: String): LinearLayout {
        val c = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16f), dp(14f), dp(16f), dp(16f))
            background = GradientDrawable().apply {
                cornerRadius = dp(18f).toFloat()
                setColor(Color.parseColor(CARD))
            }
        }
        c.addView(text(if (number.isEmpty()) title else "$number · $title", 18f, bold = true), matchWrap())
        val inner = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        c.addView(inner, matchWrap(top = 6f))
        parent.addView(c, matchWrap(top = 16f))
        return inner
    }
}
