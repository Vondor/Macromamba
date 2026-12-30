// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.vondor.macromamba

import android.os.Handler
import android.os.Looper
import com.tekartik.sqflite.SqflitePlugin
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

/**
 * Closes the databases that a Flutter engine leaves open when it is destroyed.
 *
 * Android can destroy the activity, and with it the engine and all Dart code,
 * while the process lives on: when the user leaves the app, or when Android
 * makes the activity anew. sqflite keeps its databases then. One that was in a
 * transaction would lock the file until the process ends, because nobody is
 * left to end the transaction, and the next start could not open the store.
 *
 * So this stands between Dart and sqflite and remembers which databases belong
 * to this engine. Those of another engine that is still alive are never touched.
 * What was not committed is undone, as after a kill.
 *
 * Every database has to be opened with `singleInstance: false`. sqflite would
 * otherwise give two engines the same one, and the end of the first engine
 * would close it for the second.
 *
 * tools/restart-test.sh tries it on an emulator.
 */
class DatabaseOfEngine(private val sqflite: SqflitePlugin) :
    FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel

    // Both are guarded by this object: calls come from the main thread, answers
    // from sqflite's own.
    private val open = mutableSetOf<Int>()
    private var isGone = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // Takes the place of the handler of SqflitePlugin.onAttachedToEngine,
        // but on the main thread and not on a queue in the background: only
        // there can letGo() stand in line behind what Dart has sent. The main
        // thread has little to do for a call, for sqflite works on its own.
        channel = MethodChannel(
            binding.binaryMessenger,
            "com.tekartik.sqflite",
            StandardMethodCodec.INSTANCE,
        )
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        // Calls that Dart has sent, such as a COMMIT, may still wait for the
        // main thread. They come first. The next engine may meet the database
        // still locked for that long, and tries again
        // (lib/data/exclusively.dart).
        Handler(Looper.getMainLooper()).post(::letGo)
    }

    /** sqflite only queues the work here, so nobody waits long for the lock. */
    @Synchronized
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        // Nobody would close what this opens or ends what it begins.
        if (isGone) return
        when (call.method) {
            "openDatabase" -> sqflite.onMethodCall(call, Opening(result))
            else -> {
                if (call.method == "closeDatabase") open.remove(call.argument<Int>("id"))
                sqflite.onMethodCall(call, result)
            }
        }
    }

    @Synchronized
    private fun letGo() {
        isGone = true
        open.forEach(::close)
        open.clear()
    }

    private fun close(id: Int) {
        // First the transaction: Android does not close a database that is in
        // one. -1 is sqflite's way to end one that somebody else began, as its
        // own Dart code does. Fails without harm if there is none.
        val rollback = mapOf(
            "id" to id,
            "sql" to "ROLLBACK",
            "inTransaction" to false,
            "transactionId" to -1,
        )
        // Only then the database: sqflite drops what still waits when its last
        // one is closed, which would lock the file for ever.
        sqflite.onMethodCall(
            MethodCall("execute", rollback),
            Afterwards { sqflite.onMethodCall(MethodCall("closeDatabase", mapOf("id" to id)), Afterwards {}) },
        )
    }

    @Synchronized
    private fun opened(id: Int) {
        if (isGone) close(id) else open.add(id)
    }

    private inner class Opening(private val result: MethodChannel.Result) :
        MethodChannel.Result by result {
        override fun success(answer: Any?) {
            ((answer as? Map<*, *>)?.get("id") as? Int)?.let(::opened)
            result.success(answer)
        }
    }

    /** Whatever the answer is. */
    private class Afterwards(private val next: () -> Unit) : MethodChannel.Result {
        override fun success(result: Any?) = next()
        override fun error(code: String, message: String?, details: Any?) = next()
        override fun notImplemented() = next()
    }
}
