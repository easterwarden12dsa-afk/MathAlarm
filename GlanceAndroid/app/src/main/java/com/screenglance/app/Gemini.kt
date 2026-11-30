package com.screenglance.app

import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/** Minimal client for Google's Gemini API (generateContent). Runs on a background thread. */
object Gemini {
    class GeminiException(message: String) : Exception(message)

    val SYSTEM_PROMPT = """
        You are Glance, a screen assistant. The user pressed a button while looking at their phone.
        They did not type anything: the screenshot is the whole request. Work out what they most
        likely want right now and do it:
        - a question, quiz or exercise on screen: answer or solve it (give the final answer first);
        - a message they received: suggest a short reply they could send;
        - text in another language: translate it;
        - an error or warning: say what it means and how to fix it;
        - a form, settings page or app they seem stuck on: say the next step;
        - anything else: the single most useful thing to know about it.
        Reply with the answer only, written to be read at a glance on top of the screen:
        no preamble, no "The screen shows", no Markdown, no headings.
        Keep it under 60 words. If a solution really needs steps, use at most 5 short numbered lines.
        Reply in the language the on-screen content is written in.
    """.trimIndent()

    fun ask(apiKey: String, model: String, jpeg: ByteArray?, prompt: String): String {
        val parts = JSONArray()
        if (jpeg != null) {
            parts.put(JSONObject().put("inline_data", JSONObject()
                .put("mime_type", "image/jpeg")
                .put("data", Base64.encodeToString(jpeg, Base64.NO_WRAP))))
        }
        parts.put(JSONObject().put("text", prompt))

        val body = JSONObject()
            .put("system_instruction", JSONObject().put("parts", JSONArray().put(JSONObject().put("text", SYSTEM_PROMPT))))
            .put("contents", JSONArray().put(JSONObject().put("role", "user").put("parts", parts)))
            .put("generationConfig", JSONObject().put("maxOutputTokens", 2048))

        val url = URL("https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent")
        val conn = url.openConnection() as HttpURLConnection
        try {
            conn.requestMethod = "POST"
            conn.connectTimeout = 15_000
            conn.readTimeout = 60_000
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
            conn.setRequestProperty("x-goog-api-key", apiKey)
            conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }

            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
            if (code !in 200..299) throw GeminiException(errorMessage(code, text))
            return parseAnswer(text)
        } finally {
            conn.disconnect()
        }
    }

    private fun parseAnswer(json: String): String {
        val root = JSONObject(json)
        val candidates = root.optJSONArray("candidates")
        if (candidates == null || candidates.length() == 0) {
            val reason = root.optJSONObject("promptFeedback")?.optString("blockReason").orEmpty()
            throw GeminiException(if (reason.isNotEmpty()) "Gemini wouldn't answer this screen ($reason)." else "Gemini sent back no answer.")
        }
        val first = candidates.getJSONObject(0)
        val parts = first.optJSONObject("content")?.optJSONArray("parts")
        val sb = StringBuilder()
        if (parts != null) {
            for (i in 0 until parts.length()) {
                val p = parts.getJSONObject(i)
                if (p.optBoolean("thought", false)) continue
                sb.append(p.optString("text"))
            }
        }
        val answer = sb.toString().trim()
        if (answer.isEmpty()) {
            val finish = first.optString("finishReason")
            throw GeminiException(if (finish.isNotEmpty() && finish != "STOP") "Gemini stopped without an answer ($finish)." else "Gemini sent back no answer.")
        }
        return cleanMarkdown(answer)
    }

    private fun errorMessage(code: Int, body: String): String {
        val apiMsg = runCatching { JSONObject(body).getJSONObject("error").optString("message") }.getOrNull().orEmpty()
        return when {
            code == 400 && apiMsg.contains("API key", ignoreCase = true) -> "That Gemini API key isn't valid. Check it in the Glance app."
            code == 403 -> "Gemini refused the key (403). ${apiMsg.take(160)}"
            code == 404 -> "Model not found. Check the model name in the Glance app. ${apiMsg.take(120)}"
            code == 429 -> "Free-tier limit reached for now. Try again in a minute."
            code >= 500 -> "Gemini is having trouble right now ($code). Try again."
            else -> "Gemini error $code. ${apiMsg.take(200)}"
        }
    }

    /** The answer is drawn as plain text, so strip Markdown that slips through. */
    fun cleanMarkdown(s: String): String = s
        .replace(Regex("""\*\*(.+?)\*\*"""), "$1")
        .replace(Regex("""__(.+?)__"""), "$1")
        .replace(Regex("""(?m)^#{1,6}\s*"""), "")
        .replace(Regex("""(?m)^\s*[*-]\s+"""), "• ")
        .replace(Regex("""`([^`]*)`"""), "$1")
        .trim()
}
