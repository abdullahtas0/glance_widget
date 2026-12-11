package dev.glance.widget.android

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.glance.action.Action
import androidx.glance.appwidget.action.actionStartActivity

/**
 * What a tap on a template widget does: open the app, and tell Dart why.
 *
 * Taps used to run a background `ActionCallback` and nothing else, so tapping
 * a widget on Android never opened the app -- the one thing every user expects
 * a widget tap to do, and what the iOS templates always did. A tap now starts
 * the app's launch activity with the widget id and action as extras; the
 * plugin reads them in `onAttachedToActivity` (cold start) or `onNewIntent`
 * (app already running) and reports the tap to Dart.
 *
 * A widget with a `deepLinkUri` starts that link instead. The intent is pinned
 * to this app's package so the link cannot be answered by another app that
 * registered the same scheme.
 */
object WidgetTapIntent {
    const val EXTRA_WIDGET_ID = "glance_widget_id"
    const val EXTRA_ACTION = "glance_action"
    const val EXTRA_INDEX = "glance_index"
    const val EXTRA_INDEX_NAME = "glance_index_name"
    const val EXTRA_APP_WIDGET_ID = "glance_app_widget_id"

    /**
     * The launch intent that asks the app to configure the placed widget
     * [appWidgetId], reported to Dart as a `configure` action carrying it.
     */
    fun configureIntent(context: Context, appWidgetId: Int, widgetId: String): Intent? =
        launchIntent(context, widgetId, "configure")?.apply {
            putExtra(EXTRA_APP_WIDGET_ID, appWidgetId)
        }

    /**
     * The click action for a tap of [actionType] on [widgetId].
     *
     * Falls back to reporting the tap in the background when the app has no
     * launch activity at all, which is unusual but legal.
     */
    fun action(
        context: Context,
        widgetId: String,
        deepLinkUri: String?,
        actionType: String = "tap",
        index: Int? = null,
        indexName: String = "index"
    ): Action {
        if (deepLinkUri != null) {
            val link = deepLinkIntent(context, deepLinkUri, widgetId, actionType, index, indexName)
            // A link no activity of this app answers would make the tap do
            // nothing at all. Open the app instead; the tap is still reported.
            if (context.packageManager.resolveActivity(link, 0) != null) {
                return actionStartActivity(link)
            }
        }
        val launch = launchIntent(context, widgetId, actionType, index, indexName)
        return when {
            launch != null -> actionStartActivity(launch)
            index != null -> ReportActionCallback.tapAt(widgetId, actionType, index, indexName)
            else -> ReportActionCallback.tap(widgetId, actionType)
        }
    }

    /**
     * The app's launch activity, carrying the tap.
     *
     * `SINGLE_TOP | CLEAR_TOP` so that an app already running receives the
     * intent in `onNewIntent`. Without them Android only brings the existing
     * task forward and the intent -- and with it the tap -- is dropped.
     */
    fun launchIntent(
        context: Context,
        widgetId: String,
        actionType: String,
        index: Int? = null,
        indexName: String = "index"
    ): Intent? {
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return null
        return launch.apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
            putTap(this, widgetId, actionType, index, indexName)
        }
    }

    /** [uri] as a view intent that only this app can answer. */
    fun deepLinkIntent(
        context: Context,
        uri: String,
        widgetId: String,
        actionType: String = "tap",
        index: Int? = null,
        indexName: String = "index"
    ): Intent = Intent(Intent.ACTION_VIEW, Uri.parse(uri)).apply {
        setPackage(context.packageName)
        putTap(this, widgetId, actionType, index, indexName)
    }

    private fun putTap(intent: Intent, widgetId: String, actionType: String, index: Int?, indexName: String) {
        intent.putExtra(EXTRA_WIDGET_ID, widgetId)
        intent.putExtra(EXTRA_ACTION, actionType)
        if (index != null) {
            intent.putExtra(EXTRA_INDEX, index)
            intent.putExtra(EXTRA_INDEX_NAME, indexName)
        }
    }

    /** A tap read back out of an intent. */
    data class Tap(val widgetId: String, val actionType: String, val payload: Map<String, Any?>?)

    /** The tap [intent] carries, or null when it was not started by a widget. */
    fun read(intent: Intent?): Tap? {
        val widgetId = intent?.getStringExtra(EXTRA_WIDGET_ID) ?: return null
        val actionType = intent.getStringExtra(EXTRA_ACTION) ?: return null
        val payload = buildMap<String, Any?> {
            if (intent.hasExtra(EXTRA_INDEX)) {
                put(intent.getStringExtra(EXTRA_INDEX_NAME) ?: "index", intent.getIntExtra(EXTRA_INDEX, 0))
            }
            if (intent.hasExtra(EXTRA_APP_WIDGET_ID)) {
                put("appWidgetId", intent.getIntExtra(EXTRA_APP_WIDGET_ID, 0))
            }
        }.ifEmpty { null }
        return Tap(widgetId, actionType, payload)
    }

    /**
     * Reports the tap in [intent] to Dart and strips it from the intent.
     *
     * Stripped so that the same intent is not reported twice: an activity
     * recreated on rotation is handed its original intent again, and so is a
     * plugin attached to it a second time.
     */
    fun consume(context: Context, intent: Intent?, launchedApp: Boolean = false): Tap? {
        val tap = read(intent) ?: return null
        intent?.apply {
            removeExtra(EXTRA_WIDGET_ID)
            removeExtra(EXTRA_ACTION)
            removeExtra(EXTRA_INDEX)
            removeExtra(EXTRA_INDEX_NAME)
            removeExtra(EXTRA_APP_WIDGET_ID)
        }
        if (launchedApp) GlanceWidgetManager.recordInitialLaunchAction(tap)
        GlanceWidgetManager.recordActionEvent(context, tap.widgetId, tap.actionType, tap.payload)
        return tap
    }
}
