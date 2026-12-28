package io.github.gregbell.nomnom

import android.content.Intent
import android.os.Bundle
import android.os.Process
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode

/**
 * The save sheet, over the app that shares a page. Starts `share` in lib/main.dart.
 *
 * It has a process of its own (see the manifest). File locks belong to a process, so
 * that is what keeps this and the main app from writing at the same time.
 */
class ShareActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName() = "share"

    override fun getDartEntrypointArgs() = listOf(
        intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: "",
        intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString() ?: "",
    )

    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun onCreate(savedInstanceState: Bundle?) {
        // Two sheets would share this process. The newer one wins.
        open?.finish()
        open = this
        super.onCreate(savedInstanceState)
    }

    override fun onDestroy() {
        super.onDestroy()
        if (open !== this) return
        open = null
        // Start fresh next time: the sign-in may have been renewed by then.
        if (isFinishing) Process.killProcess(Process.myPid())
    }

    private companion object {
        var open: ShareActivity? = null
    }
}
