// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.vondor.macromamba

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import com.tekartik.sqflite.SqflitePlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val userFiles by lazy { UserFiles(this) }
    private val sentFiles by lazy { SentFiles(this) }
    private val openedFiles by lazy { OpenedFiles(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Before the engine starts, which asks for them.
        openedFiles.begin(savedInstanceState, intent)
        ignoreOrders()
        super.onCreate(savedInstanceState)
        sentFiles.deleteOld()
    }

    /**
     * Flutter takes words in the extras of the first intent as orders: how to
     * draw, which engine to take, which part of the code to run. Any app can put
     * them there, and with a word that Flutter does not know the app ends at its
     * start (`getBackgroundMode` and `setUpFlutterEngine`). While the app is
     * being written, `flutter run` gives its orders in the same way.
     */
    private fun ignoreOrders() {
        val isBeingWritten = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        if (!isBeingWritten) intent?.replaceExtras(null as Bundle?)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openedFiles.onNewIntent(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        openedFiles.save(outState)
    }

    override fun onResume() {
        super.onResume()
        sentFiles.onResume()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val plugins = flutterEngine.plugins
        (plugins.get(SqflitePlugin::class.java) as? SqflitePlugin)?.let {
            plugins.add(DatabaseOfEngine(it))
        } ?: Log.e("Macromamba", "sqflite not found: an ended activity will leave its databases open")
        // The other side is lib/platform/.
        val files = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "io.github.vondor.macromamba/files")
        files.setMethodCallHandler { call, result ->
            when (call.method) {
                "noBackupFolder" -> result.success(noBackupFilesDir.path)
                else ->
                    if (!userFiles.handle(call, result) &&
                        !sentFiles.handle(call, result) &&
                        !openedFiles.handle(call, result)
                    ) {
                        result.notImplemented()
                    }
            }
        }
        openedFiles.channel = files
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "io.github.vondor.macromamba/browser")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openPrivacyText" ->
                        result.success(PrivacyText(this).open(call.argument<Boolean>("isGerman") == true))
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "io.github.vondor.macromamba/settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openAppSettings" -> result.success(openAppSettings())
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        openedFiles.channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** The page about this app, where the camera is allowed. */
    private fun openAppSettings(): Boolean = try {
        startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)),
        )
        true
    } catch (_: RuntimeException) {
        // A device without that page.
        false
    }

    @Deprecated("The older way, because FlutterActivity has no other.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (userFiles.onAnswer(requestCode, resultCode, data)) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }
}
