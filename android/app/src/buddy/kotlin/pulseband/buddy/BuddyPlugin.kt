package pulseband.buddy

import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleOwner
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry

/**
 * The buddy's eyes and ears on Android: the position camera ([PoseCamera]) and
 * the voice ([VoiceBridge]). They answer the same channels as
 * ios/Runner/PoseCamera.swift and ios/Runner/VoiceBridge.swift.
 *
 * This folder is compiled into two apps: Pip (android/app) and the trainer
 * (trainer/android/app). Keep it free of anything that belongs to only one.
 */
class BuddyPlugin : FlutterPlugin, ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var context: Context
    private var voice: VoiceBridge? = null
    private var binding: ActivityPluginBinding? = null
    private val waiting = mutableMapOf<Int, Pair<String, (Boolean) -> Unit>>()
    private var nextCode = FIRST_CODE

    val activity: Activity? get() = binding?.activity
    val owner: LifecycleOwner? get() = activity as? LifecycleOwner

    /** Leaving the app silences the microphone and the voice. */
    private val away = LifecycleEventObserver { _, event ->
        if (event == Lifecycle.Event.ON_STOP) voice?.leave()
    }

    override fun onAttachedToEngine(b: FlutterPlugin.FlutterPluginBinding) {
        context = b.applicationContext
        voice = VoiceBridge(context, b.binaryMessenger, ::ask)
        b.platformViewRegistry.registerViewFactory(
            PoseCamera.VIEW, PoseCameraFactory(b.binaryMessenger, this))
    }

    override fun onDetachedFromEngine(b: FlutterPlugin.FlutterPluginBinding) {
        voice?.dispose()
        voice = null
    }

    override fun onAttachedToActivity(b: ActivityPluginBinding) {
        binding = b
        b.addRequestPermissionsResultListener(this)
        owner?.lifecycle?.addObserver(away)
    }

    override fun onDetachedFromActivity() {
        owner?.lifecycle?.removeObserver(away)
        binding?.removeRequestPermissionsResultListener(this)
        binding = null
        voice?.leave()
        // Nobody is left to answer: a question must not stay open for ever.
        val open = waiting.values.toList()
        waiting.clear()
        open.forEach { (_, answer) -> answer(false) }
    }

    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) =
        onAttachedToActivity(b)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    private fun allowed(permission: String) =
        ContextCompat.checkSelfPermission(context, permission) ==
            PackageManager.PERMISSION_GRANTED

    /** Answers on the main thread, straight away when it was decided before. */
    fun ask(permission: String, answer: (Boolean) -> Unit) {
        if (allowed(permission)) return answer(true)
        val host = activity ?: return answer(false)
        val code = nextCode
        nextCode = if (code == LAST_CODE) FIRST_CODE else code + 1
        waiting[code] = permission to answer
        ActivityCompat.requestPermissions(host, arrayOf(permission), code)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        val (permission, answer) = waiting.remove(requestCode) ?: return false
        answer(allowed(permission))
        return true
    }

    private companion object {
        const val FIRST_CODE = 47300
        const val LAST_CODE = 47399
    }
}
