package dev.glance.widget.android.templates

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.Preferences
import androidx.glance.*
import androidx.glance.action.clickable
import androidx.glance.LocalSize
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.layout.*
import androidx.glance.state.GlanceStateDefinition
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import dev.glance.widget.android.CornerRadius
import dev.glance.widget.android.GlancePreviewPublisher
import dev.glance.widget.android.GlanceTemplateReceiver
import dev.glance.widget.android.GlanceWidgetManager
import dev.glance.widget.android.WidgetRemoval
import dev.glance.widget.android.widgetColors
import dev.glance.widget.android.WidgetSizeClass
import dev.glance.widget.android.WidgetSlots
import dev.glance.widget.android.WidgetTypeScale
import dev.glance.widget.android.WidgetActionButtons
import dev.glance.widget.android.WidgetTapIntent

/**
 * Simple Widget - displays title, value, and optional subtitle.
 * Perfect for crypto prices, weather, or any single-value display.
 */
class SimpleGlanceWidget : GlanceAppWidget() {

    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition

    override val sizeMode = WidgetSlots.resizable

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val prefs = currentState<Preferences>()
            SimpleWidgetContent(prefs)
        }
    }

    /** The picker preview on Android 15+, published by `GlancePreviewPublisher`. */
    override suspend fun providePreview(context: Context, widgetCategory: Int) {
        provideContent { SimpleWidgetContent(GlancePreviewPublisher.simpleSample()) }
    }

    /**
     * Drops the data this widget was the last one using.
     *
     * Glance deletes the instance's own state after this returns; everything
     * keyed by the app's `widgetId` -- the cached image, the tracked id -- is
     * not its business, and used to survive the widget forever. See #13.
     */
    override suspend fun onDelete(context: Context, glanceId: GlanceId) {
        WidgetRemoval.onInstanceDeleted(context, glanceId)
    }
}

@Composable
internal fun SimpleWidgetContent(prefs: Preferences) {
    val widgetId = prefs[GlanceWidgetManager.widgetIdKey] ?: "simple"
    val title = prefs[GlanceWidgetManager.titleKey] ?: "Title"
    val value = prefs[GlanceWidgetManager.valueKey] ?: "--"
    val subtitle = prefs[GlanceWidgetManager.subtitleKey]
    val subtitleColor = prefs[GlanceWidgetManager.subtitleColorKey]
    val deepLinkUri = prefs[GlanceWidgetManager.deepLinkUriKey]
    val isDark = prefs[GlanceWidgetManager.isDarkKey] ?: true

    val colors = widgetColors(prefs)

    val sizeClass = WidgetSizeClass.of(LocalSize.current)

    Box(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(colors.background)
            .cornerRadius(CornerRadius.dpFor(prefs[GlanceWidgetManager.borderRadiusKey]).dp)
            // Opens the app (or the deep link) and carries the tap with it;
            // the plugin reports it to Dart once the activity is up.
            .clickable(WidgetTapIntent.action(LocalContext.current, widgetId, deepLinkUri))
            .padding(WidgetTypeScale.padding(sizeClass)),
        contentAlignment = Alignment.Center
    ) {
        Column(
            modifier = GlanceModifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalAlignment = Alignment.CenterVertically
        ) {
            // The compact slot can be 40dp tall. WidgetTypeScale sizes the
            // value alone to fit it, with nothing left over for a label above
            // -- and the label is not what the widget exists to show.
            if (sizeClass != WidgetSizeClass.COMPACT) {
                Text(
                    text = title,
                    style = TextStyle(
                        color = colors.secondaryText,
                        fontSize = WidgetTypeScale.title(sizeClass),
                        fontWeight = FontWeight.Medium
                    )
                )

                Spacer(modifier = GlanceModifier.height(WidgetTypeScale.gap(sizeClass)))
            }

            Text(
                text = value,
                style = TextStyle(
                    color = colors.text,
                    fontSize = WidgetTypeScale.value(sizeClass),
                    fontWeight = FontWeight.Bold
                ),
                maxLines = 1
            )

            if (sizeClass == WidgetSizeClass.EXPANDED) {
                subtitle?.let {
                    Spacer(modifier = GlanceModifier.height(WidgetTypeScale.gap(sizeClass)))
                    Text(
                        text = it,
                        style = TextStyle(
                            color = subtitleColor?.let { c ->
                                ColorProvider(Color(c.toInt()))
                            } ?: colors.secondaryText,
                            fontSize = WidgetTypeScale.caption(sizeClass),
                            fontWeight = FontWeight.Medium
                        )
                    )
                }
            }

            WidgetActionButtons(prefs, widgetId, sizeClass, colors)
        }
    }
}

/**
 * Receiver for Simple Widget.
 */
class SimpleWidgetReceiver : GlanceTemplateReceiver() {
    override val glanceAppWidget: GlanceAppWidget = SimpleGlanceWidget()
}
