package pulseband.buddy

import android.Manifest
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Talking with the buddy: the phone's own speech recognition and voice.
 *
 * Only the ON-DEVICE recognizer is used (Android 12 and later). Where the phone
 * has none for the language, Dart is told so instead of the sound being sent to
 * a server. Voices that need the network are not used either.
 */
class VoiceBridge(
    private val context: Context,
    messenger: BinaryMessenger,
    private val ask: (String, (Boolean) -> Unit) -> Unit,
) {
    private companion object {
        const val TAG = "VoiceBridge"

        /** This much silence ends the sentence. */
        const val PAUSE_MS = 1600L

        /** How long to wait for the first word. */
        const val PATIENCE_MS = 8000L

        /** A recognizer that never answers must not hold the microphone. */
        const val SETTLE_MS = 1500L

        // SpeechRecognizer.ERROR_LANGUAGE_*, which are newer than minSdk.
        const val LANGUAGE_NOT_SUPPORTED = 12
        const val LANGUAGE_UNAVAILABLE = 13
    }

    private val channel = MethodChannel(messenger, "pulseband/buddy_voice")
    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private var turn = -1
    private var ears: SpeechRecognizer? = null
    private var heard = ""

    private var voice: TextToSpeech? = null
    private var voiceReady = false
    private var talking = false
    private var lastPart = ""
    private var focus: AudioFocusRequest? = null

    private val silence = Runnable { finish() }

    init {
        channel.setMethodCallHandler { call, result ->
            val language = call.argument<String>("language") ?: "en"
            when (call.method) {
                "listen" -> {
                    quiet()
                    turn = call.argument<Int>("turn") ?: 0
                    val mine = turn
                    ask(Manifest.permission.RECORD_AUDIO) asked@{ yes ->
                        if (turn != mine) return@asked
                        if (yes) listen(language) else problem("denied")
                    }
                    result.success(null)
                }
                "speak" -> {
                    quiet()
                    turn = call.argument<Int>("turn") ?: 0
                    speak(call.argument<String>("text") ?: "", language)
                    result.success(null)
                }
                "stop" -> {
                    turn = -1
                    quiet()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun dispose() {
        turn = -1
        quiet()
        channel.setMethodCallHandler(null)
        voice?.shutdown()
        voice = null
    }

    /** The app went to the background, or something else took the sound. */
    fun leave() {
        if (ears == null && !talking) return
        quiet()
        send("heard", mapOf("text" to ""))
    }

    private fun send(event: String, more: Map<String, Any> = emptyMap()) =
        channel.invokeMethod(event, more + ("turn" to turn))

    private fun problem(code: String) {
        quiet()
        send("problem", mapOf("code" to code))
    }

    /** The phone's own variant of [language], such as en-IN for en. */
    private fun locale(language: String): Locale {
        val asked = Locale.forLanguageTag(language.replace('_', '-'))
        val own = context.resources.configuration.locales
        for (i in 0 until own.size()) {
            if (own[i].language == asked.language) return own[i]
        }
        return if (asked.language == "en") Locale.US else asked
    }

    // --- listening ---

    private fun listen(language: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            !SpeechRecognizer.isOnDeviceRecognitionAvailable(context)
        ) {
            return problem("language")
        }
        heard = ""
        try {
            takeSound(AudioAttributes.USAGE_ASSISTANT)
            val mine = SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
            ears = mine
            mine.setRecognitionListener(Listener(mine))
            mine.startListening(
                Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(
                        RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                        RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    .putExtra(
                        RecognizerIntent.EXTRA_LANGUAGE,
                        locale(language).toLanguageTag())
                    .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true))
        } catch (e: Exception) {
            Log.w(TAG, "listening did not start", e)
            return problem("failed")
        }
        silenceAfter(PATIENCE_MS)
    }

    private fun silenceAfter(ms: Long) {
        main.removeCallbacks(silence)
        main.postDelayed(silence, ms)
    }

    private fun finish() {
        if (ears == null) return
        val text = heard
        quiet()
        send("heard", mapOf("text" to text))
    }

    private inner class Listener(private val mine: SpeechRecognizer) : RecognitionListener {
        private fun take(results: Bundle?): Boolean {
            val text = results
                ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                ?.firstOrNull().orEmpty()
            if (text.isEmpty() || text == heard) return false
            heard = text
            return true
        }

        override fun onPartialResults(results: Bundle?) {
            if (mine !== ears || !take(results)) return
            send("partial", mapOf("text" to heard))
            silenceAfter(PAUSE_MS)
        }

        override fun onResults(results: Bundle?) {
            if (mine !== ears) return
            take(results)
            finish()
        }

        override fun onError(error: Int) {
            if (mine !== ears) return
            when {
                heard.isNotEmpty() -> finish()
                error == SpeechRecognizer.ERROR_NO_MATCH ||
                    error == SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> finish()
                error == SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS ->
                    problem("denied")
                error == LANGUAGE_NOT_SUPPORTED || error == LANGUAGE_UNAVAILABLE ->
                    problem("language")
                else -> {
                    Log.w(TAG, "recognizer error $error")
                    problem("failed")
                }
            }
        }

        override fun onEndOfSpeech() {
            // The last words are still being worked out.
            if (mine === ears) silenceAfter(SETTLE_MS)
        }

        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    // --- talking ---

    private fun speak(text: String, language: String) {
        talking = true
        val mine = turn
        val ready = voice
        if (ready != null && voiceReady) return say(ready, text, language)
        ready?.shutdown()
        voiceReady = false
        // The answer comes later on the main thread, after `voice` is set.
        voice = TextToSpeech(context) { status ->
            main.post {
                voiceReady = status == TextToSpeech.SUCCESS
                if (turn != mine || !talking) return@post
                val now = voice
                if (now != null && voiceReady) say(now, text, language)
                else problem("failed")
            }
        }
    }

    private fun say(with: TextToSpeech, text: String, language: String) {
        val mine = turn
        val own = locale(language)
        val near = try {
            with.voices.orEmpty().filter {
                it.locale.language == own.language && !it.isNetworkConnectionRequired &&
                    TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
            }
        } catch (e: Exception) {
            emptyList()
        }
        val best = near.filter { it.locale.country == own.country }.ifEmpty { near }
            .maxByOrNull { it.quality }
        if (best == null || with.setVoice(best) != TextToSpeech.SUCCESS) {
            return problem("failed")
        }
        with.setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANT)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build())
        with.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) {}

            override fun onDone(id: String?) {
                main.post { if (talking && turn == mine && id == lastPart) spoken() }
            }

            @Deprecated("Deprecated in Java")
            override fun onError(id: String?) {
                main.post { if (talking && turn == mine) problem("failed") }
            }
        })
        takeSound(AudioAttributes.USAGE_ASSISTANT)
        val parts = inParts(text, TextToSpeech.getMaxSpeechInputLength() - 1)
        lastPart = "$mine-${parts.size - 1}"
        parts.forEachIndexed { i, part ->
            val how = if (i == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
            if (with.speak(part, how, null, "$mine-$i") != TextToSpeech.SUCCESS) {
                return problem("failed")
            }
        }
    }

    private fun spoken() {
        quiet()
        send("spoken")
    }

    /** [text] cut at spaces into pieces the voice accepts. */
    private fun inParts(text: String, most: Int): List<String> {
        val out = mutableListOf<String>()
        var rest = text
        while (rest.length > most) {
            val cut = rest.lastIndexOf(' ', most).let { if (it <= 0) most else it }
            out += rest.substring(0, cut)
            rest = rest.substring(cut).trimStart()
        }
        out += rest
        return out
    }

    // --- both ---

    private fun takeSound(usage: Int) {
        val wanted = AudioFocusRequest
            .Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(AudioAttributes.Builder().setUsage(usage).build())
            .setOnAudioFocusChangeListener({ change ->
                if (change == AudioManager.AUDIOFOCUS_LOSS) leave()
            }, main)
            .build()
        focus = wanted
        audio.requestAudioFocus(wanted)
    }

    private fun quiet() {
        main.removeCallbacks(silence)
        // Cleared first, so nothing that is still on its way counts.
        val old = ears
        ears = null
        old?.cancel()
        old?.destroy()
        if (talking) voice?.stop()
        talking = false
        focus?.let { audio.abandonAudioFocusRequest(it) }
        focus = null
    }
}
