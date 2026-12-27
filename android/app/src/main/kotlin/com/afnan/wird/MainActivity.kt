package com.afnan.wird

import android.content.Intent
import android.os.Build
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// AudioServiceFragmentActivity (not plain FlutterActivity) is required by
// audio_service for continuous Surah playback's notification/lock-screen
// controls - without it, AudioService.init() fails at runtime with "The
// Activity class declared in your AndroidManifest.xml is wrong or has not
// provided the correct FlutterEngine", confirmed by actually running the
// app after wiring in background playback.
class MainActivity : AudioServiceFragmentActivity() {
    // A wird:// link waiting for the app to be ready for it - see
    // lib/services/host_channel.dart.
    private var link: String? = null
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wird/host").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeLink" -> {
                        result.success(link)
                        link = null
                    }
                    "refreshWidgets" -> {
                        WirdWidget.refreshAll(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val data = intent.dataString ?: return
        link = data
        channel?.invokeMethod("linkWaiting", null)
    }

    // Android 12+'s SplashScreen API plays its own scale-and-fade exit
    // transition on the icon when handing off to the app, on top of - and
    // separate from - the sizing already matched in values-v31/styles.xml
    // and tool/generate_splash_icon.js. That default transition is what
    // reads as a big logo blurring away right before Flutter's own,
    // correctly-sized loading screen appears. There is no XML attribute for
    // it; removing the splash view immediately, with no exit animation of
    // its own, is the only way to skip it.
    override fun onCreate(savedInstanceState: Bundle?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        // Reopening from the recents list replays the old intent; only a fresh
        // tap on a link counts.
        val replayed = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !replayed) link = intent.dataString
        super.onCreate(savedInstanceState)
    }
}
