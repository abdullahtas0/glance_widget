package dev.glance.widget.android

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.os.Build
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import dev.glance.widget.android.templates.CalendarWidgetReceiver
import dev.glance.widget.android.templates.ChartWidgetReceiver
import dev.glance.widget.android.templates.GaugeWidgetReceiver
import dev.glance.widget.android.templates.ImageWidgetReceiver
import dev.glance.widget.android.templates.ListWidgetReceiver
import dev.glance.widget.android.templates.ProgressWidgetReceiver
import dev.glance.widget.android.templates.SimpleWidgetReceiver

/**
 * What is on the home screen, and asking the launcher to put more there.
 */
internal object InstalledWidgets {

    /** Each template's receiver, by the name Dart uses. */
    val receivers: Map<String, Class<out GlanceAppWidgetReceiver>> = linkedMapOf(
        "simple" to SimpleWidgetReceiver::class.java,
        "progress" to ProgressWidgetReceiver::class.java,
        "list" to ListWidgetReceiver::class.java,
        "calendar" to CalendarWidgetReceiver::class.java,
        "image" to ImageWidgetReceiver::class.java,
        "chart" to ChartWidgetReceiver::class.java,
        "gauge" to GaugeWidgetReceiver::class.java
    )

    /**
     * Every placed widget: its template, the `widgetId` it shows (null while
     * it shows nothing yet), its `appWidgetId`, and its size in dp.
     */
    fun list(context: Context): List<Map<String, Any?>> {
        val manager = AppWidgetManager.getInstance(context) ?: return emptyList()
        return receivers.flatMap { (template, receiver) ->
            manager.getAppWidgetIds(ComponentName(context, receiver)).map { appWidgetId ->
                val options = manager.getAppWidgetOptions(appWidgetId)
                mapOf(
                    "template" to template,
                    "widgetId" to GlanceWidgetManager.widgetIdFor(context, appWidgetId),
                    "appWidgetId" to appWidgetId,
                    "width" to options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)?.takeIf { it > 0 },
                    "height" to options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)?.takeIf { it > 0 }
                )
            }
        }
    }

    /**
     * Asks the launcher to let the user place a [template] widget.
     *
     * False when the template is unknown or the launcher does not support
     * pinning; true means the system dialog was shown, not that the user
     * accepted it. A placed widget claims the newest data the app has sent
     * for its template (see `GlanceWidgetManager.fillNewlyPlaced`).
     */
    fun requestPin(context: Context, template: String): Boolean {
        val receiver = receivers[template] ?: return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val manager = AppWidgetManager.getInstance(context) ?: return false
        if (!manager.isRequestPinAppWidgetSupported) return false
        return manager.requestPinAppWidget(ComponentName(context, receiver), null, null)
    }
}
