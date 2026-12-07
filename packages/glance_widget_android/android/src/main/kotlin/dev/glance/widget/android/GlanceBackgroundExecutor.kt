package dev.glance.widget.android

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.FlutterCallbackInformation
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Runs the app's interactivity callback in a headless Flutter engine.
 *
 * `GlanceWidget.registerInteractivityCallback` hands over two handles: the
 * package's dispatcher (the isolate entry point) and the app's callback. They
 * are kept in SharedPreferences, because the process that receives a widget
 * press may be one the system started for that press alone, long after the app
 * registered them.
 *
 * One engine is kept per process and reused while presses keep coming. It is
 * destroyed after [IDLE_TIMEOUT_MS] without one, since a headless engine holds
 * tens of megabytes for nothing once the work is done.
 */
object GlanceBackgroundExecutor {
    private const val TAG = "GlanceBackground"
    private const val PREFS_NAME = "glance_widget_background"
    private const val KEY_DISPATCHER = "dispatcherHandle"
    private const val KEY_CALLBACK = "callbackHandle"
    private const val CHANNEL = "glance_widget/background"

    /** How long an idle engine is kept before it is destroyed. */
    const val IDLE_TIMEOUT_MS = 30_000L

    /**
     * How long a press waits for Dart. A broadcast receiver has about ten
     * seconds before the system considers it stuck.
     */
    const val CALLBACK_TIMEOUT_MS = 8_000L

    /** The two raw handles, or null when no callback is registered. */
    data class Handles(val dispatcher: Long, val callback: Long)

    fun saveHandles(context: Context, dispatcher: Long, callback: Long) {
        prefs(context).edit()
            .putLong(KEY_DISPATCHER, dispatcher)
            .putLong(KEY_CALLBACK, callback)
            .apply()
    }

    fun handles(context: Context): Handles? {
        val prefs = prefs(context)
        if (!prefs.contains(KEY_DISPATCHER) || !prefs.contains(KEY_CALLBACK)) return null
        return Handles(prefs.getLong(KEY_DISPATCHER, 0), prefs.getLong(KEY_CALLBACK, 0))
    }

    fun clearHandles(context: Context) {
        prefs(context).edit().remove(KEY_DISPATCHER).remove(KEY_CALLBACK).apply()
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    /**
     * What actually runs Dart. Replaced in tests, where there is no engine.
     * Returns whether the callback ran.
     */
    internal var runner: suspend (Context, Handles, Map<String, Any?>) -> Boolean = ::runInEngine

    /**
     * Hands [event] to the registered callback and waits for it to finish.
     *
     * Does nothing when no callback is registered. Waiting matters: the
     * callback typically updates the widget, and the receiver that called this
     * may let the process die as soon as it returns.
     */
    suspend fun dispatch(context: Context, event: Map<String, Any?>): Boolean {
        val handles = handles(context) ?: return false
        return try {
            runner(context.applicationContext, handles, event)
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.e(TAG, "Interactivity callback failed", e)
            false
        }
    }

    /** The event map Dart's `GlanceWidgetAction.fromMap` reads. */
    fun eventFor(widgetId: String, type: String, payload: Map<String, Any?>?): Map<String, Any?> =
        buildMap {
            put("widgetId", widgetId)
            put("type", type)
            put("timestamp", System.currentTimeMillis())
            if (payload != null) put("payload", payload)
        }

    // The engine. Everything below runs on the main thread.

    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false
    private val waitingForReady = mutableListOf<() -> Unit>()
    private val mainHandler by lazy { Handler(Looper.getMainLooper()) }
    private val idleShutdown = Runnable { shutDown() }

    private suspend fun runInEngine(
        context: Context,
        handles: Handles,
        event: Map<String, Any?>
    ): Boolean {
        val done = CompletableDeferred<Boolean>()
        withContext(Dispatchers.Main) {
            mainHandler.removeCallbacks(idleShutdown)
            val started = whenReady(context, handles) {
                channel?.invokeMethod(
                    "onInteraction",
                    mapOf("callbackHandle" to handles.callback, "action" to event),
                    object : MethodChannel.Result {
                        override fun success(result: Any?) {
                            done.complete(result == true)
                        }

                        override fun error(code: String, message: String?, details: Any?) {
                            Log.e(TAG, "Interactivity callback threw: $code $message")
                            done.complete(false)
                        }

                        override fun notImplemented() {
                            done.complete(false)
                        }
                    }
                ) ?: done.complete(false)
            }
            if (!started) done.complete(false)
        }
        val ran = withTimeoutOrNull(CALLBACK_TIMEOUT_MS) { done.await() } ?: run {
            Log.w(TAG, "Interactivity callback did not finish in ${CALLBACK_TIMEOUT_MS}ms")
            false
        }
        withContext(Dispatchers.Main) {
            mainHandler.removeCallbacks(idleShutdown)
            mainHandler.postDelayed(idleShutdown, IDLE_TIMEOUT_MS)
        }
        return ran
    }

    /** Runs [block] once Dart is listening; false when Dart cannot start. */
    private fun whenReady(context: Context, handles: Handles, block: () -> Unit): Boolean {
        if (engine != null && ready) {
            block()
            return true
        }
        waitingForReady.add(block)
        if (engine != null) return true

        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(context)
        loader.ensureInitializationComplete(context, null)

        val info = FlutterCallbackInformation.lookupCallbackInformation(handles.dispatcher)
        if (info == null) {
            Log.e(TAG, "The registered dispatcher handle is unknown; was the app updated? Register the callback again.")
            waitingForReady.clear()
            return false
        }

        val created = FlutterEngine(context)
        engine = created
        ready = false
        channel = MethodChannel(created.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                if (call.method == "backgroundReady") {
                    ready = true
                    result.success(null)
                    val pending = waitingForReady.toList()
                    waitingForReady.clear()
                    pending.forEach { it() }
                } else {
                    result.notImplemented()
                }
            }
        }
        created.dartExecutor.executeDartCallback(
            DartExecutor.DartCallback(context.assets, loader.findAppBundlePath(), info)
        )
        return true
    }

    private fun shutDown() {
        channel?.setMethodCallHandler(null)
        channel = null
        engine?.destroy()
        engine = null
        ready = false
        waitingForReady.clear()
        Log.d(TAG, "Background engine shut down after being idle")
    }
}
