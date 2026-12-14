package com.screenhelper.app;

import android.graphics.Rect;

/** One piece of text or one input box on the screen, with its exact place in screen pixels. */
final class ScreenElement {
    final int id;
    final String text;
    final boolean isInput;
    final Rect bounds;

    ScreenElement(int id, String text, boolean isInput, Rect bounds) {
        this.id = id;
        this.text = text;
        this.isInput = isInput;
        this.bounds = bounds;
    }
}
