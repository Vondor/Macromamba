// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.vondor.macromamba

import android.util.Log
import com.tekartik.sqflite.SqflitePlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val plugins = flutterEngine.plugins
        (plugins.get(SqflitePlugin::class.java) as? SqflitePlugin)?.let {
            plugins.add(DatabaseOfEngine(it))
        } ?: Log.e("Macromamba", "sqflite not found: an ended activity will leave its databases open")
        // The other side is lib/platform/no_backup_folder.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "io.github.vondor.macromamba/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "noBackupFolder" -> result.success(noBackupFilesDir.path)
                    else -> result.notImplemented()
                }
            }
    }
}
