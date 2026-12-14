package com.screenhelper.app;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.graphics.Rect;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.text.InputType;
import android.util.TypedValue;
import android.view.View;
import android.view.WindowInsets;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;

/** The settings screen: setup steps, the Gemini key, and a test. */
public class MainActivity extends Activity {
    private TextView status;
    private EditText key;
    private EditText model;
    private Switch explain;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Prefs prefs = new Prefs(this);

        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        int pad = dp(20);
        col.setPadding(pad, pad, pad, pad);

        TextView title = new TextView(this);
        title.setText("Screen Helper");
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 26);
        col.addView(title);

        status = new TextView(this);
        status.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
        status.setPadding(0, dp(12), 0, dp(12));
        col.addView(status);

        col.addView(heading("1. Allow drawing over other apps"));
        col.addView(button("Open the setting", v -> open(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:" + getPackageName())))));

        col.addView(heading("2. Make Screen Helper your digital assistant"));
        col.addView(text("Pick Screen Helper as the digital assistant app, and turn on \"Use screenshot\" and \"Use text on screen\" if you see them. Then check Settings > Advanced features > Side button: press and hold should be set to the digital assistant."));
        col.addView(button("Open assistant settings", v -> openAssistantSettings()));

        col.addView(heading("3. Your free Gemini key"));
        col.addView(text("Make a free key in Google AI Studio, then paste it here. It stays on this tablet."));
        col.addView(button("Get a free key", v -> open(new Intent(Intent.ACTION_VIEW,
                Uri.parse("https://aistudio.google.com/apikey")))));
        key = new EditText(this);
        key.setHint("Gemini API key");
        key.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        key.setText(prefs.apiKey());
        col.addView(key);

        col.addView(heading("Options"));
        model = new EditText(this);
        model.setHint("Model (default " + Prefs.DEFAULT_MODEL + ")");
        model.setInputType(InputType.TYPE_CLASS_TEXT);
        String m = prefs.model();
        model.setText(m.equals(Prefs.DEFAULT_MODEL) ? "" : m);
        col.addView(model);
        explain = new Switch(this);
        explain.setText("Explain why under the answer");
        explain.setChecked(prefs.explain());
        explain.setPadding(0, dp(8), 0, dp(8));
        col.addView(explain);

        col.addView(button("Save", v -> {
            new Prefs(this).save(key.getText().toString(), model.getText().toString(), explain.isChecked());
            Toast.makeText(this, "Saved", Toast.LENGTH_SHORT).show();
            refresh();
        }));

        col.addView(heading("Test"));
        col.addView(text("Draws a sample red box and a sample written answer for a few seconds, so you can see the overlay works."));
        col.addView(button("Show a test overlay", v -> test()));

        col.addView(heading("How to use it"));
        col.addView(text("Press and hold the side key on a question. A red dot shows while it thinks. Multiple choice: a red box goes around the answer, and your taps go through it. Written answer: the answer shows in red over the input box. Tap it once to fade it and write in the box; double tap it to copy. The red ✕ clears everything."));

        ScrollView scroll = new ScrollView(this);
        scroll.addView(col);
        scroll.setOnApplyWindowInsetsListener((v, insets) -> {
            android.graphics.Insets bars = insets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.ime());
            v.setPadding(bars.left, bars.top, bars.right, bars.bottom);
            return WindowInsets.CONSUMED;
        });
        setContentView(scroll);
    }

    @Override
    protected void onResume() {
        super.onResume();
        refresh();
    }

    private void refresh() {
        boolean overlay = Settings.canDrawOverlays(this);
        boolean assistant = isAssistant();
        boolean hasKey = !new Prefs(this).apiKey().isEmpty();
        status.setText((overlay ? "✓" : "✗") + " Drawing over other apps\n"
                + (assistant ? "✓" : "?") + " Digital assistant app" + (assistant ? "" : " (not confirmed)") + "\n"
                + (hasKey ? "✓" : "✗") + " Gemini key");
    }

    private boolean isAssistant() {
        try {
            String a = Settings.Secure.getString(getContentResolver(), "voice_interaction_service");
            if (a != null && a.startsWith(getPackageName() + "/")) return true;
            String b = Settings.Secure.getString(getContentResolver(), "assistant");
            return b != null && b.startsWith(getPackageName() + "/");
        } catch (RuntimeException e) {
            return false;
        }
    }

    private void openAssistantSettings() {
        Intent[] tries = {
                new Intent(Settings.ACTION_VOICE_INPUT_SETTINGS),
                new Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS),
                new Intent(Settings.ACTION_SETTINGS)
        };
        for (Intent i : tries) {
            try {
                startActivity(i);
                return;
            } catch (ActivityNotFoundException ignored) {
            }
        }
    }

    private void open(Intent i) {
        try {
            startActivity(i);
        } catch (ActivityNotFoundException e) {
            Toast.makeText(this, "Couldn't open that screen", Toast.LENGTH_SHORT).show();
        }
    }

    private void test() {
        OverlayController o = OverlayController.get(this);
        if (!o.canDraw()) {
            Toast.makeText(this, "Allow drawing over other apps first", Toast.LENGTH_LONG).show();
            return;
        }
        Rect s = o.screenBounds();
        int w = s.width(), h = s.height();
        o.showAnswerBox(new Rect(w / 4, h / 3, w * 3 / 4, h / 3 + dp(56)), "This is where the reason would go.");
        status.postDelayed(() -> o.showWritten(new Rect(w / 4, h * 2 / 3, w * 3 / 4, h * 2 / 3 + dp(48)),
                "Sample written answer", ""), 3000);
        status.postDelayed(o::clearAll, 8000);
    }

    private TextView heading(String s) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        t.setPadding(0, dp(18), 0, dp(4));
        return t;
    }

    private TextView text(String s) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
        t.setPadding(0, 0, 0, dp(6));
        return t;
    }

    private Button button(String s, View.OnClickListener l) {
        Button b = new Button(this);
        b.setText(s);
        b.setAllCaps(false);
        b.setOnClickListener(l);
        return b;
    }

    private int dp(float v) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, getResources().getDisplayMetrics()));
    }
}
