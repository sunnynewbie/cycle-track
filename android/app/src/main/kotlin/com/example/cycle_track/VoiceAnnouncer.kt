package com.example.cycle_track

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import java.util.Locale

/**
 * Speaks short ride updates with the phone's own text-to-speech engine,
 * lowering any music while it talks. The engine is started on first use and
 * everything here runs on the main thread.
 */
class VoiceAnnouncer(private val context: Context) {

    companion object {
        private const val TAG = "VoiceAnnouncer"
    }

    private enum class EngineState { OFF, STARTING, READY }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val audioManager =
        context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val audioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    private var tts: TextToSpeech? = null
    private var state = EngineState.OFF
    private val waiting = mutableListOf<Pair<String, (Boolean) -> Unit>>()
    private val speaking = mutableSetOf<String>()
    private var nextId = 0
    private var focusRequest: AudioFocusRequest? = null

    /** Queues [text]; [onResult] gets false if the phone cannot speak it. */
    fun speak(text: String, onResult: (Boolean) -> Unit) {
        if (state == EngineState.READY) {
            onResult(speakNow(text))
            return
        }
        waiting += text to onResult
        if (state == EngineState.OFF) startEngine()
    }

    fun shutdown() {
        tts?.stop()
        tts?.shutdown()
        tts = null
        state = EngineState.OFF
        waiting.clear()
        speaking.clear()
        abandonFocus()
    }

    private fun startEngine() {
        state = EngineState.STARTING
        // Posted, because the callback can run before `tts` is assigned.
        tts = TextToSpeech(context) { status -> mainHandler.post { onEngineStarted(status) } }
    }

    private fun onEngineStarted(status: Int) {
        val engine = tts
        if (engine == null || status != TextToSpeech.SUCCESS) {
            Log.w(TAG, "Text-to-speech is unavailable (status $status)")
            engine?.shutdown()
            tts = null
            state = EngineState.OFF
            val failed = waiting.toList()
            waiting.clear()
            failed.forEach { (_, onResult) -> onResult(false) }
            return
        }
        // The messages are in English, so keep the rider's own accent when
        // their phone is in English and use US English otherwise.
        val locale = Locale.getDefault().takeIf { it.language == "en" } ?: Locale.US
        if (engine.setLanguage(locale) < TextToSpeech.LANG_AVAILABLE) {
            engine.setLanguage(Locale.US)
        }
        engine.setAudioAttributes(audioAttributes)
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) = Unit
            override fun onDone(id: String?) = finished(id)

            @Deprecated("Deprecated in Java")
            override fun onError(id: String?) = finished(id)
            override fun onError(id: String?, errorCode: Int) = finished(id)
            override fun onStop(id: String?, interrupted: Boolean) = finished(id)
        })
        state = EngineState.READY
        val ready = waiting.toList()
        waiting.clear()
        ready.forEach { (text, onResult) -> onResult(speakNow(text)) }
    }

    private fun speakNow(text: String): Boolean {
        val engine = tts ?: return false
        val id = "ride-${nextId++}"
        if (speaking.isEmpty()) requestFocus()
        speaking += id
        val ok = engine.speak(text, TextToSpeech.QUEUE_ADD, null, id) == TextToSpeech.SUCCESS
        if (!ok) {
            // The engine died or was updated; start a new one next time.
            Log.w(TAG, "Text-to-speech rejected an announcement")
            shutdown()
        }
        return ok
    }

    private fun finished(id: String?) {
        mainHandler.post {
            speaking.remove(id)
            if (speaking.isEmpty()) abandonFocus()
        }
    }

    private fun requestFocus() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            abandonFocus()
            val request = AudioFocusRequest
                .Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(audioAttributes)
                .build()
            focusRequest = request
            audioManager.requestAudioFocus(request)
        } else {
            @Suppress("DEPRECATION")
            audioManager.requestAudioFocus(
                null,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK,
            )
        }
    }

    private fun abandonFocus() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
            focusRequest = null
        } else {
            @Suppress("DEPRECATION")
            audioManager.abandonAudioFocus(null)
        }
    }
}
