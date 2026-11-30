package com.screenglance.app

import android.content.Context

/** Settings, stored privately on the phone. */
object Prefs {
    const val DEFAULT_MODEL = "gemini-flash-latest"

    private fun sp(c: Context) = c.applicationContext.getSharedPreferences("glance", Context.MODE_PRIVATE)

    fun apiKey(c: Context): String = sp(c).getString("apiKey", "")!!.trim()
    fun setApiKey(c: Context, v: String) = sp(c).edit().putString("apiKey", v.trim()).apply()

    fun model(c: Context): String =
        sp(c).getString("model", DEFAULT_MODEL)!!.trim().removePrefix("models/").ifEmpty { DEFAULT_MODEL }
    fun setModel(c: Context, v: String) = sp(c).edit().putString("model", v.trim()).apply()

    /** "top" or "bottom": where the answer card sits. */
    fun position(c: Context): String = sp(c).getString("position", "top")!!
    fun setPosition(c: Context, v: String) = sp(c).edit().putString("position", v).apply()

    fun textSize(c: Context): Int = sp(c).getInt("textSize", 17)
    fun setTextSize(c: Context, v: Int) = sp(c).edit().putInt("textSize", v).apply()
}
