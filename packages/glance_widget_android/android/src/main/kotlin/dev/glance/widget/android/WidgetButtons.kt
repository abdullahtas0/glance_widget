package dev.glance.widget.android

import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.glance.Button
import androidx.glance.ButtonDefaults
import androidx.glance.GlanceModifier
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.width
import androidx.glance.unit.ColorProvider
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken

/**
 * The action buttons a Simple or Progress widget can carry.
 *
 * A press runs [ReportActionCallback] in the background: it does not open the
 * app. The app's interactivity callback, if registered, runs at once in a
 * headless engine and can update the widget from there.
 */
object WidgetButtons {
    /** One button: what the callback receives as `actionId`, and its text. */
    data class Button(val id: String, val label: String)

    /** The most a widget shows; Dart enforces the same limit. */
    const val MAX = 3

    private val gson = Gson()

    /** Reads the `actions` list as Dart sends it; anything malformed is skipped. */
    fun fromWire(raw: Any?): List<Button> =
        (raw as? List<*>).orEmpty().mapNotNull { entry ->
            val map = entry as? Map<*, *> ?: return@mapNotNull null
            val id = map["id"] as? String ?: return@mapNotNull null
            if (id.isEmpty()) return@mapNotNull null
            Button(id, map["label"] as? String ?: id)
        }.take(MAX)

    fun encode(buttons: List<Button>): String = gson.toJson(buttons)

    fun decode(stored: String?): List<Button> = try {
        if (stored.isNullOrEmpty()) emptyList()
        else gson.fromJson<List<Button>>(stored, object : TypeToken<List<Button>>() {}.type).orEmpty()
    } catch (e: Exception) {
        emptyList()
    }
}

/** A row of [buttons] for [widgetId], evenly spaced. */
@Composable
internal fun WidgetButtonRow(
    widgetId: String,
    buttons: List<WidgetButtons.Button>,
    background: ColorProvider,
    content: ColorProvider
) {
    Row(modifier = GlanceModifier.fillMaxWidth()) {
        buttons.forEachIndexed { index, button ->
            if (index > 0) Spacer(modifier = GlanceModifier.width(6.dp))
            Button(
                text = button.label,
                onClick = ReportActionCallback.button(widgetId, button.id),
                modifier = GlanceModifier.defaultWeight(),
                colors = ButtonDefaults.buttonColors(
                    backgroundColor = background,
                    contentColor = content
                )
            )
        }
    }
}

/**
 * The buttons stored in [prefs], under the content, when the slot has room.
 *
 * A compact slot drops them: the content is what the widget exists to show,
 * and a button that pushes it out of view is worse than no button.
 */
@Composable
internal fun WidgetActionButtons(
    prefs: androidx.datastore.preferences.core.Preferences,
    widgetId: String,
    sizeClass: WidgetSizeClass,
    colors: WidgetColors
) {
    val buttons = WidgetButtons.decode(prefs[GlanceWidgetManager.actionsKey])
    if (buttons.isEmpty() || sizeClass == WidgetSizeClass.COMPACT) return
    Spacer(modifier = GlanceModifier.height(WidgetTypeScale.gap(sizeClass)))
    WidgetButtonRow(widgetId, buttons, background = colors.accent, content = colors.background)
}
