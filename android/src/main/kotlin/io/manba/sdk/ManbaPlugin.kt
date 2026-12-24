package io.manba.sdk

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerClient.InstallReferrerResponse
import com.android.installreferrer.api.InstallReferrerStateListener
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * The small native part of Manba: asks Google Play what brought this install,
 * and gives the SDK a folder that is never backed up.
 */
class ManbaPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private var context: Context? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "io.manba/sdk")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        context = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val app = context
        if (app == null) {
            result.error("detached", "The plugin is detached", null)
            return
        }
        when (call.method) {
            "storageDirectory" -> {
                val dir = File(app.noBackupFilesDir, "manba")
                result.success(if (dir.isDirectory || dir.mkdirs()) dir.absolutePath else null)
            }
            "installEvidence" -> installEvidence(app, result)
            else -> result.notImplemented()
        }
    }

    private fun installEvidence(app: Context, result: MethodChannel.Result) {
        val base = mapOf<String, Any?>("alreadyInstalled" to wasUpdated(app))
        // The library may answer more than once (when Play restarts, say), and
        // a Flutter result must be used exactly once.
        var answered = false
        fun answer(more: Map<String, Any?>) = main.post {
            if (!answered) {
                answered = true
                result.success(base + more)
            }
        }

        val client = InstallReferrerClient.newBuilder(app).build()
        val listener = object : InstallReferrerStateListener {
            override fun onInstallReferrerSetupFinished(code: Int) {
                val reply: Map<String, Any?> = try {
                    when (code) {
                        InstallReferrerResponse.OK -> {
                            val details = client.installReferrer
                            mapOf(
                                "referrer" to details.installReferrer,
                                // Google's clock, not the phone's.
                                "downloadBeganAt" to details.installBeginTimestampServerSeconds,
                            )
                        }
                        // No Google Play here, now or ever.
                        InstallReferrerResponse.FEATURE_NOT_SUPPORTED -> emptyMap()
                        else -> UNAVAILABLE
                    }
                } catch (_: Throwable) {
                    UNAVAILABLE
                } finally {
                    runCatching { client.endConnection() }
                }
                answer(reply)
            }

            override fun onInstallReferrerServiceDisconnected() {
                answer(UNAVAILABLE)
            }
        }
        try {
            client.startConnection(listener)
        } catch (_: Throwable) {
            answer(UNAVAILABLE)
        }
    }

    /** An app that was updated since it was installed is not a new install. */
    private fun wasUpdated(app: Context): Boolean = runCatching {
        val info = app.packageManager.getPackageInfo(app.packageName, 0)
        info.lastUpdateTime > info.firstInstallTime
    }.getOrDefault(false)

    private companion object {
        val UNAVAILABLE = mapOf<String, Any?>("unavailable" to true)
    }
}
