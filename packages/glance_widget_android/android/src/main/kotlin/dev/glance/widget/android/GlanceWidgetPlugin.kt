package dev.glance.widget.android

import android.content.Context
import android.content.Intent
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * GlanceWidgetPlugin - Flutter plugin for Jetpack Glance widgets.
 */
class GlanceWidgetPlugin :
    FlutterPlugin,
    MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware,
    PluginRegistry.NewIntentListener {
    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private lateinit var context: Context
    private var eventSink: EventChannel.EventSink? = null

    /**
     * Method channel replies must be delivered on the main thread, so this scope
     * is deliberately main-dispatched even though the work it awaits is not.
     * A [SupervisorJob] keeps one failed reply from cancelling the rest.
     */
    private val replyScope = CoroutineScope(Dispatchers.Main.immediate + SupervisorJob())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext

        methodChannel = MethodChannel(
            binding.binaryMessenger,
            "dev.glance.widget/methods"
        )
        methodChannel.setMethodCallHandler(this)

        eventChannel = EventChannel(
            binding.binaryMessenger,
            "dev.glance.widget/events"
        )
        eventChannel.setStreamHandler(this)

        // Only loads persisted state. It must not touch the event sinks: other
        // engines in this process may already be listening.
        GlanceWidgetManager.initialize(context)
        // Android 15+ widget picker previews; at most once a day.
        GlancePreviewPublisher.publishIfDue(context)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        replyScope.cancel()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        // Only this engine's sink. The manager is process-wide and another
        // engine may still be attached and listening.
        eventSink?.let { GlanceWidgetManager.removeEventSink(it) }
        eventSink = null
    }

    /**
     * Runs [update] and answers the Dart caller with what it actually returned.
     *
     * The fire-and-forget `GlanceWidgetManager.updateXWidget` helpers compute an
     * [UpdateResult] and drop it on the floor, so every update used to report
     * success even when no widget instance existed to update. Everything routed
     * through here reports the real outcome instead.
     */
    private fun replyWith(result: Result, update: suspend () -> UpdateResult) {
        replyScope.launch {
            val outcome = try {
                update()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                UpdateResult.Error(
                    UpdateResult.ERROR_UPDATE_FAILED,
                    e.message ?: e.toString()
                )
            }
            when (outcome) {
                is UpdateResult.Success -> result.success(true)
                is UpdateResult.Error -> result.error(outcome.code, outcome.message, null)
            }
        }
    }

    /**
     * Applies one entry of a batch, choosing the template handler by name.
     *
     * A template this build does not know is reported as that one widget's
     * failure rather than the batch's: a newer Dart side talking to an older
     * plugin should still get its other nineteen widgets updated.
     */
    private suspend fun applyBatchEntry(entry: BatchEntry): UpdateResult =
        GlanceWidgetManager.applyUpdate(context, entry.template, entry.widgetId, entry.data, entry.theme)

    /**
     * Applies every entry and answers with the ones that failed.
     *
     * A batch does not stop at the first failure. One widget missing from the
     * home screen is not a reason to leave the rest showing stale data, so the
     * reply carries a `failures` list and Dart turns a non-empty one into a
     * `GlanceWidgetBatchException`.
     */
    private fun replyWithBatch(result: Result, entries: List<BatchEntry>) {
        replyScope.launch {
            // The loop runs off the main thread even though the work inside it
            // suspends on its own. `replyScope` is `Dispatchers.Main.immediate`
            // so that a reply lands on the platform thread, which a single
            // update wants; a batch of twenty would otherwise resume on the
            // main thread twenty times and build each payload there.
            val failures = withContext(Dispatchers.Default) {
                val collected = ArrayList<Map<String, Any?>>()
                for (entry in entries) {
                    val outcome = try {
                        applyBatchEntry(entry)
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Throwable) {
                        UpdateResult.Error(
                            UpdateResult.ERROR_UPDATE_FAILED,
                            e.message ?: e.toString()
                        )
                    }
                    if (outcome is UpdateResult.Error) {
                        collected.add(
                            mapOf(
                                "widgetId" to entry.widgetId,
                                "message" to outcome.message,
                                "code" to outcome.code
                            )
                        )
                    }
                }
                collected
            }
            // Back on the main thread: a MethodChannel reply has to be.
            result.success(mapOf("failures" to failures))
        }
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "updateBatch" -> {
                when (val parsed = BatchRequest.parse(call.arguments)) {
                    is BatchParse.Invalid ->
                        result.error("INVALID_ARGS", parsed.reason, null)
                    is BatchParse.Ok -> replyWithBatch(result, parsed.entries)
                }
            }

            "updateSimpleWidget" -> {
                val widgetId = call.argument<String>("widgetId")
                val data = call.argument<Map<String, Any?>>("data")
                val theme = call.argument<Map<String, Any?>>("theme")

                if (widgetId != null && data != null) {
                    replyWith(result) {
                        GlanceWidgetManager.updateSimpleWidgetWithResult(
                            context, widgetId, data, theme
                        )
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId or data", null)
                }
            }

            "updateProgressWidget" -> {
                val widgetId = call.argument<String>("widgetId")
                val data = call.argument<Map<String, Any?>>("data")
                val theme = call.argument<Map<String, Any?>>("theme")

                if (widgetId != null && data != null) {
                    replyWith(result) {
                        GlanceWidgetManager.updateProgressWidgetWithResult(
                            context, widgetId, data, theme
                        )
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId or data", null)
                }
            }

            "updateListWidget" -> {
                val widgetId = call.argument<String>("widgetId")
                val data = call.argument<Map<String, Any?>>("data")
                val theme = call.argument<Map<String, Any?>>("theme")

                if (widgetId != null && data != null) {
                    replyWith(result) {
                        GlanceWidgetManager.updateListWidgetWithResult(
                            context, widgetId, data, theme
                        )
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId or data", null)
                }
            }

            "updateCalendarWidget" -> {
                val widgetId = call.argument<String>("widgetId")
                val data = call.argument<Map<String, Any?>>("data")
                val theme = call.argument<Map<String, Any?>>("theme")

                if (widgetId != null && data != null) {
                    replyWith(result) {
                        GlanceWidgetManager.updateCalendarWidgetWithResult(
                            context, widgetId, data, theme
                        )
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId or data", null)
                }
            }

            "updateImageWidget" -> {
                val widgetId = call.argument<String>("widgetId")
                val data = call.argument<Map<String, Any?>>("data")
                val theme = call.argument<Map<String, Any?>>("theme")

                if (widgetId != null && data != null) {
                    replyWith(result) {
                        GlanceWidgetManager.updateImageWidgetWithResult(
                            context, widgetId, data, theme
                        )
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId or data", null)
                }
            }

            "updateChartWidget" -> {
                val widgetId = call.argument<String>("widgetId")
                val data = call.argument<Map<String, Any?>>("data")
                val theme = call.argument<Map<String, Any?>>("theme")

                if (widgetId != null && data != null) {
                    replyWith(result) {
                        GlanceWidgetManager.updateChartWidgetWithResult(
                            context, widgetId, data, theme
                        )
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId or data", null)
                }
            }

            "updateGaugeWidget" -> {
                val widgetId = call.argument<String>("widgetId")
                val data = call.argument<Map<String, Any?>>("data")
                val theme = call.argument<Map<String, Any?>>("theme")

                if (widgetId != null && data != null) {
                    replyWith(result) {
                        GlanceWidgetManager.updateGaugeWidgetWithResult(
                            context, widgetId, data, theme
                        )
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId or data", null)
                }
            }

            "setGlobalTheme" -> {
                @Suppress("UNCHECKED_CAST")
                val theme = call.arguments as? Map<String, Any?>
                if (theme != null) {
                    // Answered once every placed widget has the theme, so a
                    // caller awaiting this sees the result rather than racing it.
                    replyWith(result) { GlanceWidgetManager.applyGlobalTheme(context, theme) }
                } else {
                    result.error("INVALID_ARGS", "Missing theme data", null)
                }
            }

            "forceRefreshAll" -> {
                replyWith(result) { GlanceWidgetManager.refreshAll(context) }
            }

            "registerBackgroundCallback" -> {
                val dispatcher = (call.argument<Any>("dispatcherHandle") as? Number)?.toLong()
                val callback = (call.argument<Any>("callbackHandle") as? Number)?.toLong()
                if (dispatcher != null && callback != null) {
                    GlanceBackgroundExecutor.saveHandles(context, dispatcher, callback)
                    result.success(true)
                } else {
                    result.error("INVALID_ARGS", "Missing dispatcherHandle or callbackHandle", null)
                }
            }

            "getWidgetPushToken" -> {
                // Widget push updates are an iOS 26 feature; Android has no
                // token to give. Documented as null rather than an error.
                result.success(null)
            }

            "configureTimelineRefresh", "cancelTimelineRefresh" -> {
                // WidgetKit timelines have no Android counterpart; Glance
                // widgets redraw when their state changes. Accepted as a
                // no-op so cross-platform code does not need a branch.
                result.success(true)
            }

            "requestPinWidget" -> {
                val template = call.argument<String>("template")
                if (template == null) {
                    result.error("INVALID_ARGS", "Missing template", null)
                } else {
                    result.success(InstalledWidgets.requestPin(context, template))
                }
            }

            "getInstalledWidgets" -> {
                replyScope.launch {
                    val widgets = withContext(Dispatchers.IO) { InstalledWidgets.list(context) }
                    result.success(widgets)
                }
            }

            "getInitialLaunchAction" -> {
                result.success(GlanceWidgetManager.initialLaunchAction)
            }

            "getActiveWidgetIds" -> {
                val ids = GlanceWidgetManager.getActiveWidgetIds(context)
                result.success(ids)
            }

            "getWidgetData" -> {
                val widgetId = call.argument<String>("widgetId")
                if (widgetId.isNullOrEmpty()) {
                    result.error(
                        "INVALID_ARGUMENTS",
                        "getWidgetData requires a non-empty widgetId",
                        null
                    )
                } else {
                    // A JSON string, not a map. Gson hands every number back as
                    // a Double once the static type is Object, and the standard
                    // codec would nest the maps as Map<Object?, Object?>;
                    // sending the text Dart can decode itself sidesteps both.
                    result.success(GlanceWidgetManager.getWidgetRecord(context, widgetId))
                }
            }

            "forgetWidget" -> {
                val widgetId = call.argument<String>("widgetId")
                if (widgetId.isNullOrEmpty()) {
                    result.error(
                        "INVALID_ARGUMENTS",
                        "forgetWidget requires a non-empty widgetId",
                        null
                    )
                } else {
                    GlanceWidgetManager.forgetWidget(context, widgetId)
                    result.success(true)
                }
            }

            "isWidgetPushSupported" -> {
                // Widget Push Updates is an iOS 26+ only feature
                result.success(false)
            }

            "configureBackgroundUpdate" -> {
                @Suppress("UNCHECKED_CAST")
                val configMap = call.arguments as? Map<String, Any?>
                if (configMap != null) {
                    try {
                        val config = BackgroundUpdateConfig.fromMap(configMap)
                        // Save configuration
                        BackgroundUpdateConfig.save(context, config)
                        // Schedule work
                        BackgroundUpdateManager.scheduleWork(context, config)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("CONFIG_ERROR", "Failed to configure background update: ${e.message}", null)
                    }
                } else {
                    result.error("INVALID_ARGS", "Missing configuration data", null)
                }
            }

            "cancelBackgroundUpdate" -> {
                val widgetId = call.argument<String>("widgetId")
                if (widgetId != null) {
                    BackgroundUpdateManager.cancelWork(context, widgetId)
                    result.success(true)
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId", null)
                }
            }

            "getBackgroundUpdateStatus" -> {
                val widgetId = call.argument<String>("widgetId")
                if (widgetId != null) {
                    val status = BackgroundUpdateManager.getStatus(context, widgetId)
                    result.success(status)
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId", null)
                }
            }

            "completeWidgetConfiguration" -> {
                val widgetId = call.argument<String>("widgetId")
                val appWidgetId = call.argument<Int>("appWidgetId")
                when {
                    widgetId == null -> result.error("INVALID_ARGS", "Missing widgetId", null)
                    appWidgetId == null -> {
                        // 2.0 behaviour: nothing to bind, only remembered.
                        val prefs = context.getSharedPreferences("glance_widget_config", Context.MODE_PRIVATE)
                        prefs.edit().putBoolean("configured_$widgetId", true).apply()
                        result.success(true)
                    }
                    else -> replyWith(result) {
                        GlanceWidgetManager.completeConfiguration(context, appWidgetId, widgetId)
                    }
                }
            }

            "testBackgroundUpdate" -> {
                val widgetId = call.argument<String>("widgetId")
                if (widgetId != null) {
                    BackgroundUpdateManager.runOnce(context, widgetId)
                    result.success(true)
                } else {
                    result.error("INVALID_ARGS", "Missing widgetId", null)
                }
            }

            else -> result.notImplemented()
        }
    }

    // ActivityAware: a widget tap starts the launch activity with the tap in
    // its extras (see WidgetTapIntent). A cold start hands it over here...

    private var activityBinding: ActivityPluginBinding? = null

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addOnNewIntentListener(this)
        WidgetTapIntent.consume(context, binding.activity.intent, launchedApp = true)
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
    }

    // ...and an app that is already running gets it as a new intent.
    override fun onNewIntent(intent: Intent): Boolean {
        // Not claimed: the same intent may carry a deep link that a router
        // plugin still needs to see.
        WidgetTapIntent.consume(context, intent)
        return false
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink?.let { GlanceWidgetManager.removeEventSink(it) }
        eventSink = events
        events?.let { GlanceWidgetManager.addEventSink(it, context) }
    }

    override fun onCancel(arguments: Any?) {
        eventSink?.let { GlanceWidgetManager.removeEventSink(it) }
        eventSink = null
    }
}
