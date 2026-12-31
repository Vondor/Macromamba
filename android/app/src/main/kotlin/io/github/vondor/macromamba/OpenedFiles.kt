// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.vondor.macromamba

import android.app.Activity
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Files that another app hands over, to be opened with this one or shared with
 * it. Nothing is read here: the page asks for the bytes as for a file that was
 * picked. The other side is `takeOpened` in lib/platform/user_files.dart.
 *
 * What is waiting or on a page is kept with the activity, so that it is there
 * again after Android has ended the process. The right to read it lasts as long
 * as the activity does.
 */
internal class OpenedFiles(private val activity: Activity) {
    /** Null as [place]: something came that can't be read. */
    private class Opened(val id: Int, val place: String?, var isTaken: Boolean = false)

    private val files = mutableListOf<Opened>()
    private var lastId = 0

    /** To Dart, as long as there is an engine. */
    var channel: MethodChannel? = null

    /** At the start of the activity, with what an earlier one [saved]. */
    fun begin(saved: Bundle?, intent: Intent?) {
        if (saved != null) {
            // The intent of the first start is still there, but was dealt with.
            saved.getStringArrayList(KEY)?.forEach { add(it.ifEmpty { null }) }
        } else if (intent != null && intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) {
            // Coming back from the list of last apps opens no file again: whoever
            // is back has seen it, and it can't be read any more.
            receive(intent)
        }
    }

    fun save(state: Bundle) {
        if (files.isNotEmpty()) state.putStringArrayList(KEY, ArrayList(files.map { it.place.orEmpty() }))
    }

    /** What came while the app was open. */
    fun onNewIntent(intent: Intent) {
        if (receive(intent)) channel?.invokeMethod("fileOpened", null)
    }

    /** Whether [call] was one for this class. */
    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "takeOpened" -> {
                val next = files.firstOrNull { !it.isTaken }
                next?.isTaken = true
                result.success(next?.let { mapOf("id" to it.id, "place" to it.place) })
            }
            "forgetOpened" -> {
                files.removeAll { it.id == call.argument<Int>("id") }
                result.success(null)
            }
            else -> return false
        }
        return true
    }

    /** Whether there was a file in it, if only one that can't be read. */
    private fun receive(intent: Intent): Boolean {
        val place: Uri? = try {
            when (intent.action) {
                Intent.ACTION_VIEW -> intent.data
                Intent.ACTION_SEND -> {
                    // The newer way fails on some versions of Android 13.
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
                }
                else -> return false
            }
        } catch (_: RuntimeException) {
            // Another app can put anything in there.
            null
        }
        add(place?.takeIf { isOfAnotherApp(activity, it) }?.toString()?.takeIf { it.length <= LONGEST_PLACE })
        return true
    }

    private fun add(place: String?) {
        // An app that sends without end shall not fill the memory.
        if (files.size == MOST) files.removeAt(0)
        files.add(Opened(++lastId, place))
    }

    private companion object {
        const val KEY = "io.github.vondor.macromamba.opened"
        const val MOST = 10

        /** Saved states are small, and nobody has such a long one. */
        const val LONGEST_PLACE = 4000
    }
}

/**
 * Whether [place] is an address that Android lets this app into, at another app.
 * Not a path, and not an address at this app itself: either could lead another
 * app to files that only this one can read.
 */
internal fun isOfAnotherApp(context: Context, place: Uri): Boolean {
    if (place.scheme != ContentResolver.SCHEME_CONTENT) return false
    // In front of it can stand the number of a profile, such as "10@".
    val provider = place.authority?.substringAfterLast('@')
    if (provider.isNullOrEmpty()) return false
    return provider != "${context.packageName}.files" &&
        context.packageManager.resolveContentProvider(provider, 0)?.packageName != context.packageName
}
