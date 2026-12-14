package com.screenhelper.app;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Rect;
import android.graphics.Region;
import android.graphics.drawable.ColorDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.service.voice.VoiceInteractionSession;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import android.widget.FrameLayout;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * One long press of the side key. Android hands over the screen's layout and a screenshot.
 * The session shows nothing of its own: it waits for both, closes, and the overlay shows the result.
 */
public class HelperSession extends VoiceInteractionSession {
    private static final long WAIT_MS = 2500;
    private static final ExecutorService WORKER = Executors.newSingleThreadExecutor();

    private final Handler main = new Handler(Looper.getMainLooper());
    private final List<android.app.assist.AssistStructure> structures = new ArrayList<>();
    private Bitmap screenshot;
    private boolean gotAssist;
    private boolean gotScreenshot;
    private boolean started;

    HelperSession(Context context) {
        super(context);
    }

    @Override
    public void onCreate() {
        super.onCreate();
        Window w = getWindow().getWindow();
        if (w != null) {
            w.setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
            w.clearFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);
        }
    }

    @Override
    public View onCreateContentView() {
        // Nothing to show: an empty, see-through view.
        return new FrameLayout(getContext());
    }

    @Override
    public void onComputeInsets(Insets outInsets) {
        // Let every tap go through to the app underneath while the session is up.
        outInsets.contentInsets.top = 0;
        outInsets.touchableInsets = Insets.TOUCHABLE_INSETS_REGION;
        outInsets.touchableRegion.set(new Region());
    }

    @Override
    public void onShow(Bundle args, int showFlags) {
        super.onShow(args, showFlags);
        OverlayController overlay = OverlayController.get(getContext());
        overlay.clearAll();
        main.postDelayed(this::startIfReady, WAIT_MS);
    }

    @Override
    public void onHandleAssist(AssistState state) {
        if (state.getAssistStructure() != null) structures.add(state.getAssistStructure());
        if (state.getIndex() >= state.getCount() - 1) {
            gotAssist = true;
            maybeStart();
        }
    }

    @Override
    public void onHandleScreenshot(Bitmap bmp) {
        screenshot = bmp;
        gotScreenshot = true;
        maybeStart();
    }

    private void maybeStart() {
        main.post(() -> { if (gotAssist && gotScreenshot) startIfReady(); });
    }

    private void startIfReady() {
        if (started) return;
        started = true;
        main.removeCallbacksAndMessages(null);

        Context ctx = getContext().getApplicationContext();
        OverlayController overlay = OverlayController.get(ctx);
        Prefs prefs = new Prefs(ctx);
        final Bitmap shot = screenshot;
        final List<android.app.assist.AssistStructure> structs = new ArrayList<>(structures);
        hide();

        if (!overlay.canDraw()) {
            overlay.toast("Screen Helper needs \"Display over other apps\". Open Screen Helper to allow it.");
            return;
        }
        if (prefs.apiKey().isEmpty()) {
            overlay.toast("Add your free Gemini key in Screen Helper first.");
            return;
        }

        Rect screen = overlay.screenBounds();
        ScreenReader reader = new ScreenReader(screen.width(), screen.height());
        for (android.app.assist.AssistStructure s : structs) reader.add(s);
        List<ScreenElement> elements = reader.elements();

        if (shot == null && elements.isEmpty()) {
            overlay.toast("Screen Helper got no screen. Turn on \"Use screenshot\" and \"Use text on screen\" in its assistant settings. Some apps block this.");
            return;
        }

        overlay.showThinking();
        WORKER.execute(() -> {
            try {
                GeminiClient.Answer a = GeminiClient.ask(prefs.apiKey(), prefs.model(), prefs.explain(), shot, elements);
                show(overlay, a, elements, screen);
            } catch (GeminiClient.GeminiException e) {
                overlay.toast(e.getMessage());
            } finally {
                overlay.hideThinking();
            }
        });
    }

    private static void show(OverlayController overlay, GeminiClient.Answer a,
                             List<ScreenElement> elements, Rect screen) {
        String why = a.why == null ? "" : a.why.trim();
        switch (a.kind) {
            case "multiple_choice": {
                Rect box = rectFor(a.answerId, a.answerBox, elements, screen);
                if (box != null) {
                    overlay.showAnswerBox(box, why);
                } else {
                    String text = a.answerText.isEmpty() ? "Couldn't find where the answer is." : "Answer: " + a.answerText;
                    overlay.showNote(why.isEmpty() ? text : text + "\n" + why);
                }
                break;
            }
            case "written": {
                Rect field = rectFor(a.inputId, a.inputBox, elements, screen);
                overlay.showWritten(field, a.answerText, why);
                break;
            }
            default:
                overlay.showNote(a.note.isEmpty() ? "No question found on this screen." : a.note);
        }
    }

    /** Prefer the exact place from the screen layout; fall back to Gemini's box on the 0 to 1000 scale. */
    private static Rect rectFor(int id, int[] box, List<ScreenElement> elements, Rect screen) {
        if (id >= 0 && id < elements.size()) return new Rect(elements.get(id).bounds);
        if (box != null) {
            int w = screen.width(), h = screen.height();
            return new Rect(box[1] * w / 1000, box[0] * h / 1000, box[3] * w / 1000, box[2] * h / 1000);
        }
        return null;
    }
}
