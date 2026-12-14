package com.screenhelper.app;

import android.content.Context;
import android.content.SharedPreferences;

/** Settings the person types into the app. Everything stays on the tablet. */
final class Prefs {
    static final String DEFAULT_MODEL = "gemini-flash-latest";

    private final SharedPreferences sp;

    Prefs(Context c) {
        sp = c.getApplicationContext().getSharedPreferences("settings", Context.MODE_PRIVATE);
    }

    String apiKey() { return sp.getString("api_key", "").trim(); }
    String model() {
        String m = sp.getString("model", "").trim();
        return m.isEmpty() ? DEFAULT_MODEL : m;
    }
    boolean explain() { return sp.getBoolean("explain", true); }

    void save(String key, String model, boolean explain) {
        sp.edit()
                .putString("api_key", key.trim())
                .putString("model", model.trim())
                .putBoolean("explain", explain)
                .apply();
    }
}
