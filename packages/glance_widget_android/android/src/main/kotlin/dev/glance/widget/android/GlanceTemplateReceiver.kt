package dev.glance.widget.android

import android.appwidget.AppWidgetManager
import android.content.Context
import androidx.glance.appwidget.GlanceAppWidgetReceiver

/**
 * The receiver every template's widget is declared with.
 *
 * Adds one thing to Glance's own: when the host reports new instances, a
 * blank one is filled with data the app already sent for it (see
 * [GlanceWidgetManager.fillNewlyPlaced]).
 */
abstract class GlanceTemplateReceiver : GlanceAppWidgetReceiver() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        GlanceWidgetManager.fillNewlyPlaced(context.applicationContext, glanceAppWidget::class.java)
    }
}
