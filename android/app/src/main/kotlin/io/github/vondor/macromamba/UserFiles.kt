// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.vondor.macromamba

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.FileDescriptor
import java.io.FileOutputStream
import java.io.IOException
import java.text.Normalizer
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Files that the user picks in Android's own windows. The app needs no
 * permission for that: Android lets it into the picked file only. The other
 * side is lib/platform/user_files.dart.
 */
internal class UserFiles(private val activity: Activity) {
    private val resolver: ContentResolver = activity.applicationContext.contentResolver

    /** Who waits for the open window. Gone if Android made the activity anew. */
    private var waiting: MethodChannel.Result? = null

    /** Whether [call] was one for this class. */
    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "pickNewFile" -> pick(
                if (call.argument<Boolean>("isLocked") == true) NEW_LOCKED_FILE else NEW_FILE,
                Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .setType("application/json")
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")),
                result,
            )
            // Any type: many apps that keep files don't know what JSON is, and
            // the file could then not be picked.
            "pickFile" -> pick(OLD_FILE, Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*"), result)
            // Dart has nothing for it. What Unicode has once composed stays the same
            // in all its later versions.
            "composed" -> result.success(
                Normalizer.normalize(call.argument<String>("text")!!, Normalizer.Form.NFC),
            )
            "takePicked" -> {
                result.success(leftOver)
                leftOver = null
            }
            "writeFile" -> {
                val place = Uri.parse(call.argument<String>("place")!!)
                val bytes = call.argument<ByteArray>("bytes")!!
                aside(result) { write(place, bytes) }
            }
            "readFile" -> {
                val place = Uri.parse(call.argument<String>("place")!!)
                val most = call.argument<Int>("most")!!
                aside(result, on = readers) { read(place, most) }
            }
            else -> return false
        }
        return true
    }

    private fun pick(request: Int, intent: Intent, result: MethodChannel.Result) {
        if (waiting != null) {
            result.error("failed", null, null)
            return
        }
        waiting = result
        try {
            // The older way, because FlutterActivity has no other.
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent.addCategory(Intent.CATEGORY_OPENABLE), request)
        } catch (_: ActivityNotFoundException) {
            waiting = null
            result.error("noWindow", null, null)
        } catch (_: RuntimeException) {
            // Such as a SecurityException. No answer comes, so nobody may wait.
            waiting = null
            result.error("failed", null, null)
        }
    }

    /** Whether the answer was one for this class. */
    fun onAnswer(request: Int, answer: Int, data: Intent?): Boolean {
        if (request != NEW_FILE && request != NEW_LOCKED_FILE && request != OLD_FILE) return false
        val picked = if (answer == Activity.RESULT_OK) data?.data else null
        val asked = waiting
        waiting = null
        when {
            // Android closed the app behind the window. The page that asked is
            // gone, so the app fetches the answer at its start.
            asked == null ->
                if (picked != null && isOfAnotherApp(activity, picked)) {
                    leftOver = mapOf(
                        "place" to picked.toString(),
                        "isNew" to (request != OLD_FILE),
                        "isLocked" to (request == NEW_LOCKED_FILE),
                    )
                }
            picked == null -> asked.success(null)
            isOfAnotherApp(activity, picked) -> asked.success(picked.toString())
            else -> asked.error("failed", null, null)
        }
        return true
    }

    /** Runs [work] away from the main thread: what writes one after the other. */
    private fun aside(result: MethodChannel.Result, on: ExecutorService = worker, work: () -> Any?) {
        on.execute {
            val answer: () -> Unit = try {
                val value = work()
                ({ result.success(value) })
            } catch (error: FileFailure) {
                ({ result.error(error.code, null, mapOf("isLeft" to error.isLeft, "isOldLost" to error.isOldLost)) })
            } catch (_: Exception) {
                ({ result.error("failed", null, null) })
            } catch (_: OutOfMemoryError) {
                ({ result.error("failed", null, null) })
            }
            main.post(answer)
        }
    }

    /** Ends without an error only if all [bytes] are there, as far as Android can tell. */
    private fun write(place: Uri, bytes: ByteArray) {
        val old = sizeOf(place)
        var isBegun = false
        try {
            val file = openEmpty(place, isNew = old == 0L)
            isBegun = true
            try {
                FileOutputStream(file.fileDescriptor).write(bytes)
                finish(file.fileDescriptor, bytes.size)
                if (file.canDetectErrors()) file.checkError()
            } catch (error: Exception) {
                tell(file)
                throw error
            }
            file.close()
        } catch (error: Exception) {
            // An old file that was not touched yet stays.
            val isTouched = isBegun || sizeOf(place) == 0L
            val isGone = isTouched && delete(place)
            throw FileFailure(
                if (isFull(error)) "full" else "failed",
                isLeft = !isGone,
                isOldLost = isTouched && old != null && old > 0,
            )
        }
    }

    /**
     * Opens [place] for writing, with nothing in it. Not every app that keeps
     * files knows the usual "wt". With "w" the end of a longer old file could
     * stay, so that is the last way and only for a file that is empty or can be
     * emptied here.
     */
    private fun openEmpty(place: Uri, isNew: Boolean): ParcelFileDescriptor {
        var refusal: Exception? = null
        for (mode in arrayOf("wt", "rwt", "w")) {
            val file = try {
                resolver.openFileDescriptor(place, mode)
            } catch (error: Exception) {
                refusal = refusal ?: error
                null
            } ?: continue
            if (mode != "w" || isNew) return file
            try {
                Os.ftruncate(file.fileDescriptor, 0)
                return file
            } catch (error: ErrnoException) {
                tell(file)
                throw error
            }
        }
        throw refusal ?: IOException()
    }

    private fun finish(file: FileDescriptor, size: Int) {
        try {
            Os.fsync(file)
        } catch (error: ErrnoException) {
            // What leads to another app instead of a disk can't be synced.
            if (error.errno != OsConstants.EINVAL &&
                error.errno != OsConstants.ENOSYS &&
                error.errno != OsConstants.ENOTSUP
            ) {
                throw error
            }
        }
        val state = Os.fstat(file)
        if (OsConstants.S_ISREG(state.st_mode) && state.st_size != size.toLong()) throw IOException()
    }

    /** Closes [file] so that the app that keeps it knows it is not whole. */
    private fun tell(file: ParcelFileDescriptor) {
        try {
            file.closeWithError("not finished")
        } catch (_: IOException) {
            // It could not be written anyway.
        }
    }

    /** Null if nobody says. */
    private fun sizeOf(place: Uri): Long? = try {
        resolver.query(place, arrayOf(OpenableColumns.SIZE), null, null, null)?.use {
            if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else null
        }
    } catch (_: Exception) {
        null
    }

    private fun delete(place: Uri): Boolean = try {
        DocumentsContract.deleteDocument(resolver, place)
    } catch (_: Exception) {
        false
    }

    private fun read(place: Uri, most: Int): ByteArray {
        // The address may come from anywhere.
        if (!isOfAnotherApp(activity, place)) throw IOException()
        // Before a byte of it is read. Not every app says it, or says it right.
        if ((sizeOf(place) ?: 0) > most) throw FileFailure("tooLarge")
        val stream = resolver.openInputStream(place) ?: throw IOException()
        return stream.use {
            val bytes = ByteArrayOutputStream()
            val part = ByteArray(64 * 1024)
            while (true) {
                val count = it.read(part)
                if (count < 0) break
                if (bytes.size() + count > most) throw FileFailure("tooLarge")
                bytes.write(part, 0, count)
            }
            bytes.toByteArray()
        }
    }

    private class FileFailure(
        val code: String,
        val isLeft: Boolean = false,
        val isOldLost: Boolean = false,
    ) : Exception()

    // These outlive an activity that Android makes anew.
    private companion object {
        const val NEW_FILE = 0x4d01
        const val OLD_FILE = 0x4d02

        /** A new file with a password. Android keeps the number with the window, and nobody the password. */
        const val NEW_LOCKED_FILE = 0x4d03
        val worker: ExecutorService = Executors.newSingleThreadExecutor()

        /** Another app can take for ever to hand over a file. Nothing else waits for it. */
        val readers: ExecutorService = Executors.newCachedThreadPool()
        val main = Handler(Looper.getMainLooper())

        /** A file that was picked, but nobody was there to take the answer. */
        var leftOver: Map<String, Any>? = null
    }
}

/** Whether the disk is full, or this app's part of it. */
internal fun isFull(error: Throwable): Boolean = generateSequence(error) { it.cause }.take(10).any {
    it is ErrnoException && (it.errno == OsConstants.ENOSPC || it.errno == OsConstants.EDQUOT)
}
