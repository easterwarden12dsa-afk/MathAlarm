package com.screenhelper.app;

import android.graphics.Bitmap;
import android.util.Base64;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.List;

/** Sends the screen to Gemini and reads back what to show. Runs on a background thread. */
final class GeminiClient {

    /** What Gemini decided. Boxes are on Gemini's 0 to 1000 scale, [ymin, xmin, ymax, xmax]. */
    static final class Answer {
        String kind = "none";
        int answerId = -1;
        int[] answerBox;
        int inputId = -1;
        int[] inputBox;
        String answerText = "";
        String why = "";
        String note = "";
    }

    static final class GeminiException extends Exception {
        GeminiException(String message) { super(message); }
    }

    private static final int MAX_IMAGE_SIDE = 1280;

    static Answer ask(String apiKey, String model, boolean explain,
                      Bitmap screenshot, List<ScreenElement> elements) throws GeminiException {
        try {
            JSONArray parts = new JSONArray();
            parts.put(new JSONObject().put("text", prompt(explain, elements, screenshot != null)));
            if (screenshot != null) {
                parts.put(new JSONObject().put("inline_data", new JSONObject()
                        .put("mime_type", "image/jpeg")
                        .put("data", toJpegBase64(screenshot))));
            }
            JSONObject body = new JSONObject()
                    .put("contents", new JSONArray().put(new JSONObject()
                            .put("role", "user")
                            .put("parts", parts)))
                    .put("generationConfig", new JSONObject()
                            .put("responseMimeType", "application/json")
                            .put("temperature", 0.2));

            String url = "https://generativelanguage.googleapis.com/v1beta/models/"
                    + model + ":generateContent";
            String response = post(url, apiKey, body.toString());
            return parse(response);
        } catch (GeminiException e) {
            throw e;
        } catch (Exception e) {
            throw new GeminiException("Couldn't read Gemini's answer (" + e.getClass().getSimpleName() + ").");
        }
    }

    private static String prompt(boolean explain, List<ScreenElement> elements, boolean hasImage) {
        StringBuilder sb = new StringBuilder();
        sb.append("You help a student with the question on their tablet screen. ");
        if (hasImage) sb.append("The image is a screenshot of the whole screen. Ignore any red box or red text drawn by the helper itself. ");
        sb.append("Below is a numbered list of the text and input boxes on the screen, read from the screen's layout.\n\n");
        sb.append("Decide what the screen needs:\n");
        sb.append("- \"multiple_choice\": a question with options. Pick the correct option. Set answer_id to the id of the list item that holds the correct option. If that option isn't in the list (for example it's inside a picture), set answer_id to -1 and give answer_box around it.\n");
        sb.append("- \"written\": a question that needs a typed answer. Write the answer in answer_text, ready to type, in the language of the question. Set input_id to the id of the input box it goes in, or -1 and give input_box if the box isn't in the list.\n");
        sb.append("- \"none\": no question on screen. Put a short description in note.\n\n");
        sb.append("Boxes are [ymin, xmin, ymax, xmax] on a 0 to 1000 scale of the screenshot. ");
        if (explain) {
            sb.append("In why, explain in one or two short sentences why this is the answer, in the language of the question. ");
        } else {
            sb.append("Leave why empty. ");
        }
        sb.append("For multiple_choice, also put the chosen option's text in answer_text.\n\n");
        sb.append("Reply with JSON only, in this shape:\n");
        sb.append("{\"kind\":\"multiple_choice|written|none\",\"answer_id\":-1,\"answer_box\":null,\"input_id\":-1,\"input_box\":null,\"answer_text\":\"\",\"why\":\"\",\"note\":\"\"}\n\n");
        sb.append("Screen elements (id, type, text):\n");
        if (elements.isEmpty()) sb.append("(none: use the screenshot only)\n");
        for (ScreenElement e : elements) {
            sb.append('[').append(e.id).append("] ")
                    .append(e.isInput ? "INPUT " : "")
                    .append(e.text).append('\n');
        }
        return sb.toString();
    }

    private static String toJpegBase64(Bitmap src) {
        Bitmap bmp = src.getConfig() == Bitmap.Config.HARDWARE
                ? src.copy(Bitmap.Config.ARGB_8888, false) : src;
        int w = bmp.getWidth(), h = bmp.getHeight();
        float scale = Math.min(1f, (float) MAX_IMAGE_SIDE / Math.max(w, h));
        if (scale < 1f) {
            bmp = Bitmap.createScaledBitmap(bmp, Math.round(w * scale), Math.round(h * scale), true);
        }
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        bmp.compress(Bitmap.CompressFormat.JPEG, 80, bos);
        return Base64.encodeToString(bos.toByteArray(), Base64.NO_WRAP);
    }

    private static String post(String url, String apiKey, String json) throws IOException, GeminiException {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(15000);
        c.setReadTimeout(60000);
        c.setRequestMethod("POST");
        c.setDoOutput(true);
        c.setRequestProperty("Content-Type", "application/json; charset=utf-8");
        c.setRequestProperty("x-goog-api-key", apiKey);
        try (OutputStream os = c.getOutputStream()) {
            os.write(json.getBytes(StandardCharsets.UTF_8));
        }
        int code = c.getResponseCode();
        InputStream is = code >= 200 && code < 300 ? c.getInputStream() : c.getErrorStream();
        String text = readAll(is);
        c.disconnect();
        if (code == 429) throw new GeminiException("Gemini's free limit is used up for now. Wait a minute and try again.");
        if (code == 400 || code == 401 || code == 403) {
            String msg = errorMessage(text);
            if (msg.toLowerCase().contains("api key")) {
                throw new GeminiException("Gemini didn't accept the API key. Check it in Screen Helper.");
            }
            throw new GeminiException("Gemini refused the request: " + msg);
        }
        if (code == 404) throw new GeminiException("Gemini doesn't know the model name. Check it in Screen Helper.");
        if (code < 200 || code >= 300) throw new GeminiException("Gemini had a problem (error " + code + "). Try again.");
        return text;
    }

    private static String errorMessage(String body) {
        try {
            return new JSONObject(body).getJSONObject("error").optString("message", "unknown error");
        } catch (Exception e) {
            return "unknown error";
        }
    }

    private static String readAll(InputStream is) throws IOException {
        if (is == null) return "";
        ByteArrayOutputStream bos = new ByteArrayOutputStream();
        byte[] buf = new byte[8192];
        int n;
        while ((n = is.read(buf)) > 0) bos.write(buf, 0, n);
        is.close();
        return bos.toString("UTF-8");
    }

    static Answer parse(String response) throws Exception {
        JSONObject root = new JSONObject(response);
        JSONArray candidates = root.optJSONArray("candidates");
        if (candidates == null || candidates.length() == 0) {
            throw new GeminiException("Gemini sent no answer. It may have blocked this screen.");
        }
        JSONArray parts = candidates.getJSONObject(0).getJSONObject("content").getJSONArray("parts");
        StringBuilder text = new StringBuilder();
        for (int i = 0; i < parts.length(); i++) {
            JSONObject p = parts.getJSONObject(i);
            if (p.optBoolean("thought", false)) continue;
            text.append(p.optString("text", ""));
        }
        String s = text.toString().trim();
        if (s.startsWith("```")) {
            int a = s.indexOf('{');
            int b = s.lastIndexOf('}');
            if (a >= 0 && b > a) s = s.substring(a, b + 1);
        }
        JSONObject j = new JSONObject(s);
        Answer ans = new Answer();
        ans.kind = j.optString("kind", "none");
        ans.answerId = j.optInt("answer_id", -1);
        ans.answerBox = box(j.opt("answer_box"));
        ans.inputId = j.optInt("input_id", -1);
        ans.inputBox = box(j.opt("input_box"));
        ans.answerText = j.optString("answer_text", "");
        ans.why = j.optString("why", "");
        ans.note = j.optString("note", "");
        return ans;
    }

    private static int[] box(Object o) {
        if (!(o instanceof JSONArray)) return null;
        JSONArray a = (JSONArray) o;
        if (a.length() != 4) return null;
        int[] r = new int[4];
        for (int i = 0; i < 4; i++) r[i] = a.optInt(i, -1);
        if (r[2] <= r[0] || r[3] <= r[1]) return null;
        return r;
    }
}
