// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.vondor.macromamba

import android.app.Activity
import android.content.Intent
import android.net.Uri

/**
 * Opens docs/privacy.md on GitHub in the phone's browser. The app itself
 * uses the internet for barcodes only. The two addresses are all it can open: Dart only says which.
 * They stand in lib/platform/privacy_text.dart too, and a test compares them.
 */
internal class PrivacyText(private val activity: Activity) {
    /**
     * Whether something opened. It just tries: asking first who could open it
     * would need a `queries` entry in the manifest since Android 11.
     */
    fun open(isGerman: Boolean): Boolean = try {
        activity.startActivity(
            Intent(Intent.ACTION_VIEW, Uri.parse(if (isGerman) GERMAN else ENGLISH))
                .addCategory(Intent.CATEGORY_BROWSABLE),
        )
        true
    } catch (_: RuntimeException) {
        // No browser (ActivityNotFoundException), or one that may not be used.
        false
    }

    private companion object {
        const val ENGLISH = "https://github.com/Vondor/Macromamba/blob/main/docs/privacy.md"
        const val GERMAN = "$ENGLISH#datenschutz-macromamba"
    }
}
