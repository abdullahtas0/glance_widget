package dev.glance.widget.android

import android.content.Context
import android.os.Build
import android.util.Log
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.mutablePreferencesOf
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import dev.glance.widget.android.templates.ListWidgetReceiver
import dev.glance.widget.android.templates.ProgressWidgetReceiver
import dev.glance.widget.android.templates.SimpleWidgetReceiver
import kotlin.reflect.KClass
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Publishes generated widget previews on Android 15 (API 35) and later.
 *
 * The widget picker then shows the real template rendered with sample data
 * instead of the static `previewLayout`, which stays as the fallback for older
 * releases. The system rate-limits `setWidgetPreview`, so this runs at most
 * once a day, when the plugin attaches.
 *
 * Only the templates whose content reads well from a handful of sample values
 * are published; the others keep their static preview.
 */
internal object GlancePreviewPublisher {
    private const val TAG = "GlancePreviewPublisher"
    private const val PREFS = "glance_widget_previews"
    private const val LAST_PUBLISHED = "last_published"

    /** How long a published set is left alone. */
    const val INTERVAL_MS: Long = 24 * 60 * 60 * 1000L

    /** The receivers whose widget overrides `providePreview`. */
    val receivers: List<KClass<out GlanceAppWidgetReceiver>> = listOf(
        SimpleWidgetReceiver::class,
        ProgressWidgetReceiver::class,
        ListWidgetReceiver::class
    )

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    /** Whether a publish is due, given the last one at [lastPublished]. */
    fun isDue(sdkInt: Int, lastPublished: Long, now: Long): Boolean =
        sdkInt >= Build.VERSION_CODES.VANILLA_ICE_CREAM &&
            (lastPublished <= 0L || now - lastPublished >= INTERVAL_MS || now < lastPublished)

    /** Publishes previews when one is due. Never throws. */
    fun publishIfDue(context: Context, now: Long = System.currentTimeMillis()) {
        val app = context.applicationContext
        val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!isDue(Build.VERSION.SDK_INT, prefs.getLong(LAST_PUBLISHED, 0L), now)) return
        prefs.edit().putLong(LAST_PUBLISHED, now).apply()
        scope.launch {
            val manager = GlanceAppWidgetManager(app)
            receivers.forEach { receiver ->
                runCatching { manager.setWidgetPreviews(receiver) }
                    .onSuccess { result ->
                        if (result == GlanceAppWidgetManager.SET_WIDGET_PREVIEWS_RESULT_RATE_LIMITED) {
                            Log.i(TAG, "Preview for ${receiver.simpleName} was rate limited")
                        }
                    }
                    .onFailure { Log.w(TAG, "Could not publish preview for ${receiver.simpleName}", it) }
            }
        }
    }

    // Sample data the previews render.

    fun simpleSample(): Preferences = mutablePreferencesOf(
        GlanceWidgetManager.widgetIdKey to "preview",
        GlanceWidgetManager.titleKey to "Bitcoin",
        GlanceWidgetManager.valueKey to "\$94,532",
        GlanceWidgetManager.subtitleKey to "+2.34%",
        GlanceWidgetManager.subtitleColorKey to 0xFF4CAF50.toInt()
    )

    fun progressSample(): Preferences = mutablePreferencesOf(
        GlanceWidgetManager.widgetIdKey to "preview",
        GlanceWidgetManager.titleKey to "Download",
        GlanceWidgetManager.progressKey to 0.72f,
        GlanceWidgetManager.subtitleKey to "72 of 100 MB",
        GlanceWidgetManager.progressTypeKey to "circular"
    )

    fun listSample(): Preferences = mutablePreferencesOf(
        GlanceWidgetManager.widgetIdKey to "preview",
        GlanceWidgetManager.titleKey to "Today",
        GlanceWidgetManager.itemsKey to GlanceWidgetManager.serializeItems(
            listOf(
                mapOf("text" to "Buy milk", "checked" to true),
                mapOf("text" to "Call Alex", "checked" to false),
                mapOf("text" to "Ship 2.1.0", "checked" to false)
            )
        ),
        GlanceWidgetManager.showCheckboxesKey to true
    )
}
