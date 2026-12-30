// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.vondor.macromamba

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
 * tools/restart-test.sh tries it on an emulator.
 */
class DatabaseOfEngine(private val sqflite: SqflitePlugin) :
    FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel

    // Both are guarded by this object: calls come from a thread of the channel,
    // answers from sqflite's own.
    private val open = mutableSetOf<Int>()
    private var isGone = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // The same as in SqflitePlugin.onAttachedToEngine, whose handler this
        // replaces.
        val messenger = binding.binaryMessenger
        channel = MethodChannel(
            messenger,
            "com.tekartik.sqflite",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        )
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        letGo()
    }

    /** sqflite only queues the work here, so nobody waits long for the lock. */
    @Synchronized
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        // Sent before the end, but it would begin after the clean-up.
        if (isGone) return
        when (call.method) {
            "openDatabase" -> sqflite.onMethodCall(call, Opening(result))
            else -> {
                if (call.method == "closeDatabase") open.remove(call.argument<Int>("id"))
                sqflite.onMethodCall(call, result)
            }
        }
    }

    /** What Dart had already sent, such as a COMMIT, is done before this. */
    @Synchronized
    fun letGo() {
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
        sqflite.onMethodCall(MethodCall("execute", rollback), Ignored)
        sqflite.onMethodCall(MethodCall("closeDatabase", mapOf("id" to id)), Ignored)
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

    private object Ignored : MethodChannel.Result {
        override fun success(result: Any?) = Unit
        override fun error(code: String, message: String?, details: Any?) = Unit
        override fun notImplemented() = Unit
    }
}
