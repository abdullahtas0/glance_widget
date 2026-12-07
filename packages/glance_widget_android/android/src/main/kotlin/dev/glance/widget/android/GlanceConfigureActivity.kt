package dev.glance.widget.android

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle

/**
 * The configuration activity every template names in its widget info.
 *
 * It shows nothing itself. It accepts the widget at once -- configuration is
 * optional, so backing out of the app never loses the widget the user just
 * placed -- and opens the app with a `configure` action carrying the
 * `appWidgetId`. The app shows its own screen and calls
 * `GlanceWidget.completeWidgetConfiguration(appWidgetId, widgetId)` to choose
 * what the widget shows.
 *
 * From Android 12 the widgets are `configuration_optional`, so the launcher
 * only starts this when the user picks "reconfigure", and the app is always
 * opened. Before 12 the launcher starts it on every placement; the app is
 * then opened only when it sets `glance_configure_on_place` to true, so an app
 * that has no configuration screen is not opened every time a widget is added.
 */
class GlanceConfigureActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val appWidgetId = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId))

        if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID && opensApp(this, Build.VERSION.SDK_INT)) {
            val current = GlanceWidgetManager.widgetIdFor(this, appWidgetId) ?: ""
            WidgetTapIntent.configureIntent(this, appWidgetId, current)?.let(::startActivity)
        }
        finish()
    }

    companion object {
        /** Whether a start of this activity should open the app. */
        fun opensApp(context: Context, sdkInt: Int): Boolean =
            sdkInt >= Build.VERSION_CODES.S ||
                context.resources.getBoolean(R.bool.glance_configure_on_place)
    }
}
