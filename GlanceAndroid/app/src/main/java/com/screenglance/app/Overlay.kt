package com.screenglance.app

import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView

/**
 * The answer card drawn on top of every app. It ignores touches, so the phone
 * keeps working underneath it, and stays until the assistant button is pressed again.
 */
object Overlay {
    enum class Kind { THINKING, ANSWER, ERROR }

    private val main = Handler(Looper.getMainLooper())
    private var root: View? = null
    private var label: TextView? = null
    private var body: TextView? = null
    private var dots = 0
    private var thinking = false

    /** Bumped on every new request and every hide, so stale answers are dropped. */
    @Volatile var generation = 0
        private set

    /** True from the moment a request starts until the card is hidden. */
    @Volatile var active = false
        private set

    fun canDraw(c: Context): Boolean = Settings.canDrawOverlays(c)

    /** Starts a new request: shows "Thinking…" and returns its generation number. */
    fun begin(c: Context): Int {
        val gen = ++generation
        active = true
        onMain { render(c.applicationContext, Kind.THINKING, "Reading your screen…") }
        return gen
    }

    fun show(c: Context, gen: Int, kind: Kind, text: String) {
        onMain {
            if (gen == generation && active) render(c.applicationContext, kind, text)
        }
    }

    fun hide() {
        generation++
        active = false
        onMain { removeNow() }
    }

    private fun onMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) block() else main.post(block)
    }

    private fun dp(c: Context, v: Float) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, c.resources.displayMetrics).toInt()

    private fun render(c: Context, kind: Kind, text: String) {
        if (!canDraw(c)) return
        if (root == null) create(c)
        val accent = when (kind) {
            Kind.THINKING -> Color.parseColor("#FFB38A")
            Kind.ANSWER -> Color.parseColor("#FF7A45")
            Kind.ERROR -> Color.parseColor("#FF5C6C")
        }
        label?.setTextColor(accent)
        label?.text = when (kind) {
            Kind.THINKING -> "Glance · thinking"
            Kind.ANSWER -> "Glance"
            Kind.ERROR -> "Glance · problem"
        }
        val size = Prefs.textSize(c).toFloat()
        body?.setTextSize(TypedValue.COMPLEX_UNIT_SP, if (text.length > 380) size - 2 else size)
        body?.text = text
        body?.alpha = if (kind == Kind.THINKING) 0.75f else 1f

        thinking = kind == Kind.THINKING
        if (thinking) animateDots()
    }

    private fun animateDots() {
        main.postDelayed({
            if (!thinking || root == null) return@postDelayed
            dots = (dots + 1) % 4
            label?.text = "Glance · thinking" + ".".repeat(dots)
            animateDots()
        }, 400)
    }

    private fun create(c: Context) {
        val wm = c.getSystemService(WindowManager::class.java) ?: return
        val top = Prefs.position(c) != "bottom"

        val card = LinearLayout(c).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(c, 18f), dp(c, 14f), dp(c, 18f), dp(c, 16f))
            background = GradientDrawable().apply {
                cornerRadius = dp(c, 22f).toFloat()
                setColor(Color.parseColor("#F0141220"))
                setStroke(dp(c, 1f), Color.parseColor("#33FFFFFF"))
            }
        }
        val l = TextView(c).apply {
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            letterSpacing = 0.04f
        }
        val b = TextView(c).apply {
            setTextColor(Color.WHITE)
            setLineSpacing(0f, 1.15f)
            maxLines = 16
            ellipsize = TextUtils.TruncateAt.END
            setPadding(0, dp(c, 6f), 0, 0)
        }
        card.addView(l)
        card.addView(b)

        val frame = LinearLayout(c).apply {
            setPadding(dp(c, 12f), 0, dp(c, 12f), 0)
            addView(card, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        }

        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = (if (top) Gravity.TOP else Gravity.BOTTOM) or Gravity.CENTER_HORIZONTAL
            y = dp(c, if (top) 44f else 72f)
            // Android 12+ only passes touches through overlays that are at most 80 % opaque.
            alpha = 0.8f
            windowAnimations = android.R.style.Animation_Toast
        }
        try {
            wm.addView(frame, lp)
            root = frame
            label = l
            body = b
        } catch (e: Exception) {
            root = null
        }
    }

    private fun removeNow() {
        thinking = false
        val r = root ?: return
        root = null
        label = null
        body = null
        try {
            r.context.getSystemService(WindowManager::class.java)?.removeView(r)
        } catch (_: Exception) {
        }
    }
}
