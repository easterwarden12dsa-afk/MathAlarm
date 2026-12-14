package com.screenhelper.app;

import android.app.assist.AssistStructure;
import android.graphics.Rect;
import android.text.InputType;
import android.view.View;
import android.view.ViewStructure;

import java.util.ArrayList;
import java.util.List;

/** Turns the screen layout Android hands the assistant into a numbered list of text lines and input boxes. */
final class ScreenReader {
    private static final int MAX_ELEMENTS = 300;
    private static final int MAX_TEXT = 300;

    private final List<ScreenElement> out = new ArrayList<>();
    private final int screenW;
    private final int screenH;

    ScreenReader(int screenW, int screenH) {
        this.screenW = screenW;
        this.screenH = screenH;
    }

    List<ScreenElement> elements() { return out; }

    void add(AssistStructure structure) {
        if (structure == null) return;
        for (int i = 0; i < structure.getWindowNodeCount(); i++) {
            AssistStructure.WindowNode wn = structure.getWindowNodeAt(i);
            AssistStructure.ViewNode root = wn.getRootViewNode();
            if (root != null) walk(root, wn.getLeft(), wn.getTop());
        }
    }

    private void walk(AssistStructure.ViewNode node, int offX, int offY) {
        if (out.size() >= MAX_ELEMENTS) return;
        if (node.getVisibility() != View.VISIBLE) return;

        int left = offX + node.getLeft();
        int top = offY + node.getTop();
        Rect r = new Rect(left, top, left + node.getWidth(), top + node.getHeight());

        boolean input = isInput(node);
        String text = textOf(node, input);
        if ((text != null || input) && r.width() > 0 && r.height() > 0) {
            Rect clipped = new Rect(r);
            if (clipped.intersect(0, 0, screenW, screenH)) {
                out.add(new ScreenElement(out.size(), text == null ? "" : text, input, clipped));
            }
        }

        int childX = left - node.getScrollX();
        int childY = top - node.getScrollY();
        for (int i = 0; i < node.getChildCount(); i++) {
            walk(node.getChildAt(i), childX, childY);
        }
    }

    private static boolean isInput(AssistStructure.ViewNode node) {
        String cls = node.getClassName();
        if (cls != null && cls.contains("EditText")) return true;
        if (node.getInputType() != InputType.TYPE_NULL && node.isFocusable()) return true;
        ViewStructure.HtmlInfo html = node.getHtmlInfo();
        if (html != null) {
            String tag = html.getTag();
            return "input".equalsIgnoreCase(tag) || "textarea".equalsIgnoreCase(tag);
        }
        return false;
    }

    private static String textOf(AssistStructure.ViewNode node, boolean input) {
        CharSequence t = node.getText();
        if ((t == null || t.length() == 0) && input) t = node.getHint();
        if (t == null || t.length() == 0) t = node.getContentDescription();
        if (t == null) return null;
        String s = t.toString().replaceAll("\\s+", " ").trim();
        if (s.isEmpty()) return null;
        return s.length() > MAX_TEXT ? s.substring(0, MAX_TEXT) + "…" : s;
    }
}
