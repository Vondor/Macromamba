// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.vondor.macromamba

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val userFiles by lazy { UserFiles(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The other side is lib/platform/.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "io.github.vondor.macromamba/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "noBackupFolder" -> result.success(noBackupFilesDir.path)
                    else -> if (!userFiles.handle(call, result)) result.notImplemented()
                }
            }
    }

    @Deprecated("The older way, because FlutterActivity has no other.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (userFiles.onAnswer(requestCode, resultCode, data)) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }
}
