package pulseband.buddy

import android.Manifest
import android.content.Context
import android.os.SystemClock
import android.util.Log
import android.util.Size
import android.view.View
import androidx.annotation.OptIn
import androidx.camera.core.AspectRatio
import androidx.camera.core.CameraSelector
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.pose.Pose
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseDetector
import com.google.mlkit.vision.pose.PoseLandmark
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class PoseCameraFactory(
    private val messenger: BinaryMessenger,
    private val host: BuddyPlugin,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        PoseCamera(context, messenger, viewId, host)
}

/**
 * The camera picture, and where the joints of the person in it are.
 *
 * Every picture is looked at on the phone by ML Kit's bundled model and dropped.
 * Only the joints go to Dart: `[x, y, how sure]`, x and y in heights of the
 * upright picture, y down, never mirrored.
 */
class PoseCamera(
    context: Context,
    messenger: BinaryMessenger,
    id: Int,
    private val host: BuddyPlugin,
) : PlatformView, MethodChannel.MethodCallHandler {

    companion object {
        const val VIEW = "pulseband/pose_camera"
        private const val TAG = "PoseCamera"

        /** Twenty pictures a second are plenty to count by. */
        private const val GAP_MS = 45L

        /** ML Kit guesses joints that are out of sight; those are left out. */
        private const val SURE = 0.5f

        private val JOINTS = mapOf(
            "shoulderL" to PoseLandmark.LEFT_SHOULDER,
            "shoulderR" to PoseLandmark.RIGHT_SHOULDER,
            "elbowL" to PoseLandmark.LEFT_ELBOW,
            "elbowR" to PoseLandmark.RIGHT_ELBOW,
            "wristL" to PoseLandmark.LEFT_WRIST,
            "wristR" to PoseLandmark.RIGHT_WRIST,
            "hipL" to PoseLandmark.LEFT_HIP,
            "hipR" to PoseLandmark.RIGHT_HIP,
            "kneeL" to PoseLandmark.LEFT_KNEE,
            "kneeR" to PoseLandmark.RIGHT_KNEE,
            "ankleL" to PoseLandmark.LEFT_ANKLE,
            "ankleR" to PoseLandmark.RIGHT_ANKLE,
        )
    }

    private val main = ContextCompat.getMainExecutor(context)
    private val app = context.applicationContext
    private val channel = MethodChannel(messenger, "${VIEW}_$id")
    private val screen = PreviewView(context).apply {
        // A plain texture, so Flutter can draw the outline over it.
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        scaleType = PreviewView.ScaleType.FILL_CENTER
    }

    private var detector: PoseDetector? = null
    private var provider: ProcessCameraProvider? = null
    private var preview: Preview? = null
    private var analysis: ImageAnalysis? = null
    private var gone = false
    private var last = 0L

    /** Counts the starts, so a slow one cannot win over a newer one. */
    private var turn = 0

    init {
        channel.setMethodCallHandler(this)
    }

    override fun getView(): View = screen

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start", "flip" -> {
                start(call.argument<Boolean>("front") ?: true)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun dispose() {
        gone = true
        turn++
        channel.setMethodCallHandler(null)
        unbind()
        detector?.close()
        detector = null
    }

    private fun unbind() {
        analysis?.clearAnalyzer()
        // Only what this view bound: another screen may own the camera by now.
        val mine = listOfNotNull(preview, analysis).toTypedArray()
        if (mine.isNotEmpty()) provider?.unbind(*mine)
        preview = null
        analysis = null
    }

    private fun problem(code: String) {
        if (!gone) channel.invokeMethod("problem", code)
    }

    private fun start(front: Boolean) {
        val mine = ++turn
        host.ask(Manifest.permission.CAMERA) asked@{ yes ->
            if (gone || mine != turn) return@asked
            if (!yes) return@asked problem("denied")
            val soon = ProcessCameraProvider.getInstance(app)
            soon.addListener({
                if (gone || mine != turn) return@addListener
                try {
                    provider = soon.get()
                    bind(front)
                } catch (e: Exception) {
                    Log.w(TAG, "camera did not start", e)
                    unbind()
                    problem("failed")
                }
            }, main)
        }
    }

    private fun bind(front: Boolean) {
        val cameras = provider ?: return
        val owner = host.owner ?: throw IllegalStateException("no screen")
        unbind()
        val side = if (front) CameraSelector.DEFAULT_FRONT_CAMERA
            else CameraSelector.DEFAULT_BACK_CAMERA
        val other = if (front) CameraSelector.DEFAULT_BACK_CAMERA
            else CameraSelector.DEFAULT_FRONT_CAMERA
        val lens = if (cameras.hasCamera(side)) side else other

        // Both in the same shape, or the outline would not lie on the person.
        val wide = AspectRatioStrategy(
            AspectRatio.RATIO_16_9, AspectRatioStrategy.FALLBACK_RULE_AUTO)
        val shown = Preview.Builder()
            .setResolutionSelector(
                ResolutionSelector.Builder().setAspectRatioStrategy(wide).build())
            .build()
        val looked = ImageAnalysis.Builder()
            .setResolutionSelector(
                ResolutionSelector.Builder()
                    .setAspectRatioStrategy(wide)
                    .setResolutionStrategy(
                        ResolutionStrategy(
                            Size(640, 360),
                            ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER))
                    .build())
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()
        val eyes = detector ?: PoseDetection.getClient(
            PoseDetectorOptions.Builder()
                .setDetectorMode(PoseDetectorOptions.STREAM_MODE)
                .build()
        ).also { detector = it }
        looked.setAnalyzer(main) { look(it, eyes, looked) }
        shown.setSurfaceProvider(screen.surfaceProvider)
        preview = shown
        analysis = looked
        cameras.bindToLifecycle(owner, lens, shown, looked)
    }

    @OptIn(ExperimentalGetImage::class)
    private fun look(picture: ImageProxy, eyes: PoseDetector, from: ImageAnalysis) {
        val now = SystemClock.elapsedRealtime()
        val media = picture.image
        if (gone || from !== analysis || media == null || now - last < GAP_MS) {
            picture.close()
            return
        }
        last = now
        // The phone may have been turned since the camera started.
        screen.display?.rotation?.let {
            if (from.targetRotation != it) from.targetRotation = it
        }
        val turned = picture.imageInfo.rotationDegrees
        val onSide = turned % 180 != 0
        val width = (if (onSide) picture.height else picture.width).toFloat()
        val height = (if (onSide) picture.width else picture.height).toFloat()
        // Called on the main thread; ML Kit does its work on its own threads and
        // the next picture waits until this one is closed.
        eyes.process(InputImage.fromMediaImage(media, turned))
            .addOnCompleteListener(main) { done ->
                picture.close()
                if (gone || from !== analysis) return@addOnCompleteListener
                channel.invokeMethod(
                    "body",
                    if (done.isSuccessful) joints(done.result, width, height) else null)
            }
    }

    private fun joints(pose: Pose, width: Float, height: Float): Map<String, Any>? {
        val found = HashMap<String, Any>()
        for ((name, type) in JOINTS) {
            val at = pose.getPoseLandmark(type) ?: continue
            val p = at.position
            if (at.inFrameLikelihood < SURE) continue
            if (p.x < 0 || p.y < 0 || p.x > width || p.y > height) continue
            found[name] = listOf(
                (p.x / height).toDouble(),
                (p.y / height).toDouble(),
                at.inFrameLikelihood.toDouble().coerceIn(0.0, 1.0))
        }
        if (found.isEmpty()) return null
        found["shape"] = (width / height).toDouble()
        return found
    }
}
