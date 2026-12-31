// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.vondor.macromamba

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Gives a file to the app that the user picks in Android's own window. Only that
 * app may read it, and nothing else of this one. The other side is `sendFile`
 * in lib/platform/user_files.dart.
 */
internal class SentFiles(private val activity: Activity) {
    /** The only folder that res/xml/sent_files.xml shows. */
    private val folder = File(activity.cacheDir, "sent")

    /** Who waits until the user is back. Gone if Android made the activity anew. */
    private var waiting: MethodChannel.Result? = null
    private var isOpen = false

    /** Whether [call] was one for this class. */
    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        if (call.method != "sendFile") return false
        if (waiting != null) {
            result.error("failed", null, null)
            return true
        }
        waiting = result
        val name = call.argument<String>("name")!!
        val bytes = call.argument<ByteArray>("bytes")!!
        worker.execute {
            val problem = try {
                val file = write(name, bytes)
                main.post { open(file) }
                null
            } catch (error: Exception) {
                if (isFull(error)) "full" else "failed"
            }
            if (problem != null) main.post { answer(problem) }
        }
        return true
    }

    /** Each in a folder of its own: another app may still read an earlier one. */
    private fun write(name: String, bytes: ByteArray): File {
        val own = File(folder, UUID.randomUUID().toString())
        val file = File(own, name)
        if (file.name != name) throw IOException()
        try {
            if (!own.mkdirs()) throw IOException()
            file.outputStream().use {
                it.write(bytes)
                // Otherwise a full disk could show only later.
                it.fd.sync()
            }
        } catch (error: Exception) {
            own.deleteRecursively()
            throw error
        }
        return file
    }

    private fun open(file: File) {
        try {
            val place: Uri = FileProvider.getUriForFile(activity, "${activity.packageName}.files", file)
            val sending = Intent(Intent.ACTION_SEND)
                .setType("application/json")
                .putExtra(Intent.EXTRA_STREAM, place)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            // The permission holds for what is in here, on every Android.
            sending.clipData = ClipData.newRawUri("", place)
            activity.startActivity(
                Intent.createChooser(sending, null)
                    // This app takes such files too, but not from itself.
                    .putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(activity.componentName)),
            )
            isOpen = true
        } catch (_: ActivityNotFoundException) {
            answer("noWindow")
        } catch (_: RuntimeException) {
            answer("failed")
        }
    }

    /**
     * The user is back from the window or from the app picked there. Which of
     * them it was, and whether anything was sent, Android does not say.
     */
    fun onResume() {
        if (isOpen) answer(null)
    }

    private fun answer(problem: String?) {
        val asked = waiting
        waiting = null
        isOpen = false
        if (problem == null) asked?.success(null) else asked?.error(problem, null, null)
    }

    /**
     * Deletes what was made more than a day ago. The other app may read a newer
     * one only when the message goes out, also after this one was opened again.
     * One from the future was made while the phone's clock was wrong.
     */
    fun deleteOld() {
        val now = System.currentTimeMillis()
        val day = TimeUnit.DAYS.toMillis(1)
        worker.execute {
            folder.listFiles()?.forEach {
                if (it.lastModified() !in now - day..now + day) it.deleteRecursively()
            }
        }
    }

    // These outlive an activity that Android makes anew.
    private companion object {
        val worker = Executors.newSingleThreadExecutor()
        val main = Handler(Looper.getMainLooper())
    }
}

/**
 * Lets another app read a file that [SentFiles] gave it. A class of its own, so
 * that it never meets the same one of a package in the manifest.
 */
class SentFileProvider : FileProvider()
