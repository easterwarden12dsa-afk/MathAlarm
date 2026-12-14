package com.screenhelper.app;

import android.annotation.SuppressLint;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.drawable.GradientDrawable;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.util.TypedValue;
import android.view.GestureDetector;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.TextView;
import android.widget.Toast;

/**
 * Draws on top of every app: the thinking dot, the red box around the answer,
 * the red written answer over the input box, and a small close button.
 */
final class OverlayController {
    private static OverlayController instance;

    static synchronized OverlayController get(Context c) {
        if (instance == null) instance = new OverlayController(c.getApplicationContext());
        return instance;
    }

    private static final int RED = Color.rgb(229, 28, 35);

    private final Context ctx;
    private final WindowManager wm;
    private final Handler main = new Handler(Looper.getMainLooper());

    private View dot;
    private BoxLayer layer;
    private TextView written;
    private WindowManager.LayoutParams writtenParams;
    private TextView close;

    private OverlayController(Context ctx) {
        this.ctx = ctx;
        this.wm = ctx.getSystemService(WindowManager.class);
    }

    boolean canDraw() { return Settings.canDrawOverlays(ctx); }

    Rect screenBounds() { return wm.getMaximumWindowMetrics().getBounds(); }

    private int dp(float v) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v,
                ctx.getResources().getDisplayMetrics()));
    }

    private WindowManager.LayoutParams baseParams(int w, int h, boolean touchable) {
        int flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS;
        if (!touchable) flags |= WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE;
        WindowManager.LayoutParams p = new WindowManager.LayoutParams(w, h,
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, flags, PixelFormat.TRANSLUCENT);
        p.gravity = Gravity.TOP | Gravity.LEFT;
        p.setFitInsetsTypes(0);
        p.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
        return p;
    }

    void toast(String msg) {
        main.post(() -> Toast.makeText(ctx, msg, Toast.LENGTH_LONG).show());
    }

    // ---------- thinking dot ----------

    void showThinking() {
        main.post(() -> {
            if (!canDraw() || dot != null) return;
            dot = new View(ctx);
            GradientDrawable g = new GradientDrawable();
            g.setShape(GradientDrawable.OVAL);
            g.setColor(RED);
            dot.setBackground(g);
            dot.setAlpha(0.85f);
            int size = dp(16);
            WindowManager.LayoutParams p = baseParams(size, size, false);
            p.gravity = Gravity.TOP | Gravity.RIGHT;
            p.x = dp(24);
            p.y = dp(48);
            safeAdd(dot, p);
            dot.animate().alpha(0.25f).setDuration(600)
                    .withEndAction(new Runnable() {
                        @Override public void run() {
                            if (dot == null) return;
                            float next = dot.getAlpha() < 0.5f ? 0.85f : 0.25f;
                            dot.animate().alpha(next).setDuration(600).withEndAction(this);
                        }
                    });
        });
    }

    void hideThinking() {
        main.post(() -> {
            if (dot != null) { dot.animate().cancel(); safeRemove(dot); dot = null; }
        });
    }

    // ---------- clearing ----------

    void clearAll() {
        main.post(() -> {
            if (layer != null) { safeRemove(layer); layer = null; }
            if (written != null) { safeRemove(written); written = null; }
            if (close != null) { safeRemove(close); close = null; }
        });
    }

    // ---------- multiple choice ----------

    /** Red box around the answer, with the reason under it when there is one. Taps pass through. */
    void showAnswerBox(Rect box, String why) {
        main.post(() -> {
            if (!canDraw()) return;
            clearNow();
            layer = new BoxLayer(ctx, box, why);
            safeAdd(layer, baseParams(WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT, false));
            showClose();
        });
    }

    /** A message with no box, for "no question found" and similar. */
    void showNote(String note) {
        main.post(() -> {
            if (!canDraw()) return;
            clearNow();
            layer = new BoxLayer(ctx, null, note);
            safeAdd(layer, baseParams(WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT, false));
            showClose();
        });
    }

    // ---------- written answer ----------

    /**
     * The answer in red over the input box. One tap: it fades and lets taps through, so you can
     * write in the box while you follow it. Double tap: copies it. The close button removes it.
     */
    @SuppressLint("ClickableViewAccessibility")
    void showWritten(Rect field, String text, String why) {
        main.post(() -> {
            if (!canDraw()) return;
            clearNow();
            Rect screen = screenBounds();

            // A see-through layer under the text shows the reason, if any, and finds the window offset.
            layer = new BoxLayer(ctx, null, null);
            safeAdd(layer, baseParams(WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT, false));

            written = new TextView(ctx);
            written.setText(why == null || why.isEmpty() ? text : text + "\n\n" + why);
            written.setTextColor(RED);
            written.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
            written.setTextIsSelectable(false);
            written.setPadding(dp(10), dp(6), dp(10), dp(6));
            GradientDrawable bg = new GradientDrawable();
            bg.setColor(Color.argb(235, 255, 255, 255));
            bg.setStroke(dp(2), RED);
            bg.setCornerRadius(dp(6));
            written.setBackground(bg);

            int minW = dp(260);
            int width;
            int x, y;
            if (field != null) {
                width = Math.max(field.width(), minW);
                width = Math.min(width, screen.width() - dp(16));
                x = Math.max(dp(8), Math.min(field.left, screen.width() - width - dp(8)));
                y = field.top;
            } else {
                width = Math.min(screen.width() - dp(32), dp(560));
                x = (screen.width() - width) / 2;
                y = screen.height() / 2;
            }
            written.setMaxHeight(screen.height() / 2);
            written.setMinHeight(field != null ? field.height() : 0);

            GestureDetector gd = new GestureDetector(ctx, new GestureDetector.SimpleOnGestureListener() {
                @Override public boolean onDown(MotionEvent e) { return true; }

                @Override public boolean onSingleTapConfirmed(MotionEvent e) {
                    // Fade it and let taps go to the input box underneath.
                    if (written == null) return true;
                    written.setAlpha(0.55f);
                    writtenParams.flags |= WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE;
                    safeUpdate(written, writtenParams);
                    return true;
                }

                @Override public boolean onDoubleTap(MotionEvent e) {
                    ClipboardManager cm = ctx.getSystemService(ClipboardManager.class);
                    cm.setPrimaryClip(ClipData.newPlainText("Screen Helper answer", text));
                    Toast.makeText(ctx, "Answer copied", Toast.LENGTH_SHORT).show();
                    clearNow();
                    return true;
                }
            });
            written.setOnTouchListener((v, ev) -> gd.onTouchEvent(ev));

            writtenParams = baseParams(width, WindowManager.LayoutParams.WRAP_CONTENT, true);
            writtenParams.x = x;
            writtenParams.y = y;
            final int fx = x, fy = y;
            // Correct for any offset the system applies to overlay windows.
            layer.post(() -> {
                int[] loc = new int[2];
                if (layer != null) layer.getLocationOnScreen(loc);
                writtenParams.x = fx - loc[0];
                writtenParams.y = fy - loc[1];
                if (written != null) safeAdd(written, writtenParams);
            });
            showClose();
        });
    }

    // ---------- close button ----------

    private void showClose() {
        close = new TextView(ctx);
        close.setText("✕");
        close.setTextColor(Color.WHITE);
        close.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        close.setGravity(Gravity.CENTER);
        GradientDrawable g = new GradientDrawable();
        g.setShape(GradientDrawable.OVAL);
        g.setColor(RED);
        close.setBackground(g);
        close.setOnClickListener(v -> clearNow());
        int size = dp(40);
        WindowManager.LayoutParams p = baseParams(size, size, true);
        p.gravity = Gravity.TOP | Gravity.RIGHT;
        p.x = dp(16);
        p.y = dp(40);
        safeAdd(close, p);
    }

    // ---------- helpers (main thread) ----------

    private void clearNow() {
        if (layer != null) { safeRemove(layer); layer = null; }
        if (written != null) { safeRemove(written); written = null; }
        if (close != null) { safeRemove(close); close = null; }
    }

    private void safeAdd(View v, WindowManager.LayoutParams p) {
        try { wm.addView(v, p); } catch (RuntimeException e) { toast("Screen Helper can't draw on the screen: " + e.getMessage()); }
    }

    private void safeUpdate(View v, WindowManager.LayoutParams p) {
        try { wm.updateViewLayout(v, p); } catch (RuntimeException ignored) { }
    }

    private void safeRemove(View v) {
        try { wm.removeViewImmediate(v); } catch (RuntimeException ignored) { }
    }

    /** Full-screen layer that taps pass through. Draws the red box and a short note. */
    private final class BoxLayer extends View {
        private final Rect box;
        private final String note;
        private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint text = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final int[] loc = new int[2];

        BoxLayer(Context c, Rect box, String note) {
            super(c);
            this.box = box;
            this.note = note;
            stroke.setStyle(Paint.Style.STROKE);
            stroke.setStrokeWidth(dp(4));
            stroke.setColor(RED);
            fill.setColor(Color.argb(235, 255, 255, 255));
            text.setColor(RED);
            text.setTextSize(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 16,
                    c.getResources().getDisplayMetrics()));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            getLocationOnScreen(loc);
            canvas.translate(-loc[0], -loc[1]);
            float pad = dp(6);
            RectF r = null;
            if (box != null) {
                r = new RectF(box.left - pad, box.top - pad, box.right + pad, box.bottom + pad);
                canvas.drawRoundRect(r, dp(8), dp(8), stroke);
            }
            if (note != null && !note.isEmpty()) {
                int screenW = screenBounds().width();
                int w = Math.min(screenW - dp(32), dp(520));
                StaticLayout sl = StaticLayout.Builder.obtain(note, 0, note.length(), text, w)
                        .setAlignment(Layout.Alignment.ALIGN_NORMAL).build();
                float left, top;
                if (r != null) {
                    left = Math.max(dp(16), Math.min(r.left, screenW - w - dp(16)));
                    top = r.bottom + dp(8);
                    if (top + sl.getHeight() > screenBounds().height() - dp(16)) {
                        top = r.top - sl.getHeight() - dp(16);
                    }
                } else {
                    left = (screenW - w) / 2f;
                    top = dp(96);
                }
                RectF bg = new RectF(left - dp(8), top - dp(6), left + w + dp(8), top + sl.getHeight() + dp(6));
                canvas.drawRoundRect(bg, dp(6), dp(6), fill);
                Paint border = new Paint(stroke);
                border.setStrokeWidth(dp(2));
                canvas.drawRoundRect(bg, dp(6), dp(6), border);
                canvas.save();
                canvas.translate(left, top);
                sl.draw(canvas);
                canvas.restore();
            }
        }
    }
}
