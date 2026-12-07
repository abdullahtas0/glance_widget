package dev.glance.widget.android.templates

import android.content.Context
import android.util.Log
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.glance.*
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.itemsIndexed
import androidx.glance.appwidget.provideContent
import androidx.glance.layout.*
import androidx.glance.state.GlanceStateDefinition
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken
import dev.glance.widget.android.CornerRadius
import dev.glance.widget.android.GlanceWidgetManager
import dev.glance.widget.android.WidgetRemoval
import dev.glance.widget.android.widgetColors
import dev.glance.widget.android.WidgetSizeClass
import dev.glance.widget.android.WidgetSlots
import dev.glance.widget.android.WidgetTypeScale
import dev.glance.widget.android.WidgetTapIntent
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Calendar Widget - displays a date header and list of events.
 * Perfect for schedule display, appointment tracking, etc.
 */
class CalendarGlanceWidget : GlanceAppWidget() {

    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition

    // Tall rather than fully resizable: calendar_widget_info.xml declares a
    // 180dp minResizeWidth, so this template is never handed a compact slot
    // through its own manifest. Declaring a layout for a slot it cannot be
    // given would be a layout nothing ever renders.
    override val sizeMode = WidgetSlots.tall

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val prefs = currentState<Preferences>()
            CalendarWidgetContent(prefs)
        }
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

/**
 * Data class for calendar events.
 */
data class CalendarEvent(
    val title: String,
    val time: String,
    val color: Int?
)

@Composable
internal fun CalendarWidgetContent(prefs: Preferences) {
    val widgetId = prefs[GlanceWidgetManager.widgetIdKey] ?: "calendar"
    val title = prefs[GlanceWidgetManager.titleKey] ?: "Calendar"
    val dateString = prefs[GlanceWidgetManager.dateKey] ?: ""
    val eventsJson = prefs[GlanceWidgetManager.eventsKey] ?: "[]"
    val maxEvents = prefs[GlanceWidgetManager.maxEventsKey] ?: 5
    val deepLinkUri = prefs[GlanceWidgetManager.deepLinkUriKey]
    val isDark = prefs[GlanceWidgetManager.isDarkKey] ?: true

    // Parse date
    val dateInfo = parseDateInfo(dateString)
    val dayName = dateInfo.first
    val dateNumber = dateInfo.second
    val monthName = dateInfo.third

    // Parse events
    val allEvents = parseEvents(eventsJson)
    val events = if (allEvents.size > maxEvents) allEvents.take(maxEvents) else allEvents

    val colors = widgetColors(prefs)

    val sizeClass = WidgetSizeClass.of(LocalSize.current)

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(colors.background)
            .cornerRadius(CornerRadius.dpFor(prefs[GlanceWidgetManager.borderRadiusKey]).dp)
            // Opens the app (or the deep link) and carries the tap with it;
            // the plugin reports it to Dart once the activity is up.
            .clickable(WidgetTapIntent.action(LocalContext.current, widgetId, deepLinkUri))
            .padding(WidgetTypeScale.padding(sizeClass))
    ) {
        // The events are the widget. The header is 56dp of date block plus
        // 12dp of padding, and with the divider and its spacer that is 109dp
        // of a 110dp slot -- one device pixel left for the list underneath.
        //
        // So the header shrinks first and goes last: a calendar showing no
        // events is not a calendar, while one showing events without today's
        // date is still useful.
        if (sizeClass != WidgetSizeClass.COMPACT) {
            // Date header section
            Row(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .padding(bottom = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                // Date number block
                Box(
                    modifier = GlanceModifier
                        .size(if (sizeClass == WidgetSizeClass.EXPANDED) 56.dp else 44.dp)
                        .background(colors.accent),
                    contentAlignment = Alignment.Center
                ) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text(
                            text = dateNumber,
                            style = TextStyle(
                                color = ColorProvider(Color(0xFFFFFFFF.toInt())),
                                fontSize = if (sizeClass == WidgetSizeClass.EXPANDED) 24.sp else 18.sp,
                                fontWeight = FontWeight.Bold
                            ),
                            maxLines = 1
                        )
                        Text(
                            text = dayName.uppercase(),
                            style = TextStyle(
                                color = ColorProvider(Color(0xFFFFFFFF.toInt())),
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Medium
                            )
                        )
                    }
                }

                Spacer(modifier = GlanceModifier.width(12.dp))

                // Title and month
                Column {
                    Text(
                        text = title,
                        style = TextStyle(
                            color = colors.text,
                            fontSize = if (sizeClass == WidgetSizeClass.EXPANDED) 18.sp else 16.sp,
                            fontWeight = FontWeight.Bold
                        ),
                        maxLines = 1
                    )
                    // The month is already implied by the date block beside it.
                    if (sizeClass == WidgetSizeClass.EXPANDED) {
                        Text(
                            text = monthName,
                            style = TextStyle(
                                color = colors.secondaryText,
                                fontSize = WidgetTypeScale.caption(sizeClass)
                            ),
                            maxLines = 1
                        )
                    }
                }
            }

            // Divider
            Box(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(ColorProvider(
                        Color(if (isDark) 0xFF3A3A4E.toInt() else 0xFFE0E0E0.toInt())
                    ))
            ) {}

            Spacer(modifier = GlanceModifier.height(WidgetTypeScale.gap(sizeClass)))
        }

        // Events list
        if (events.isEmpty()) {
            Box(
                modifier = GlanceModifier.fillMaxSize(),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "No events",
                    style = TextStyle(
                        color = colors.secondaryText,
                        fontSize = 14.sp
                    )
                )
            }
        } else {
            LazyColumn {
                itemsIndexed(events) { index, event ->
                    CalendarEventRow(
                        event = event,
                        index = index,
                        widgetId = widgetId,
                        textColor = colors.text,
                        secondaryTextColor = colors.secondaryText,
                        isDark = isDark
                    )
                }
            }

            // Show remaining count if events were truncated
            if (allEvents.size > maxEvents) {
                Spacer(modifier = GlanceModifier.height(4.dp))
                Text(
                    text = "+${allEvents.size - maxEvents} more events",
                    style = TextStyle(
                        color = colors.secondaryText,
                        fontSize = 12.sp
                    )
                )
            }
        }
    }
}

@Composable
private fun CalendarEventRow(
    event: CalendarEvent,
    index: Int,
    widgetId: String,
    textColor: ColorProvider,
    secondaryTextColor: ColorProvider,
    isDark: Boolean
) {
    Row(
        modifier = GlanceModifier
            .fillMaxWidth()
            .padding(vertical = 6.dp)
            .clickable(
                WidgetTapIntent.action(
                    LocalContext.current, widgetId, null, "eventTap", index, indexName = "index"
                )
            ),
        verticalAlignment = Alignment.CenterVertically
    ) {
        // Colored dot indicator
        val dotColor = event.color?.let { ColorProvider(Color(it)) }
            ?: ColorProvider(Color(0xFF2196F3.toInt()))

        Box(
            modifier = GlanceModifier
                .size(10.dp)
                .background(dotColor)
        ) {}

        Spacer(modifier = GlanceModifier.width(10.dp))

        // Time
        Text(
            text = event.time,
            style = TextStyle(
                color = secondaryTextColor,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium
            )
        )

        Spacer(modifier = GlanceModifier.width(10.dp))

        // Title
        Text(
            text = event.title,
            style = TextStyle(
                color = textColor,
                fontSize = 14.sp,
                fontWeight = FontWeight.Normal
            ),
            maxLines = 1
        )
    }
}

/**
 * Parses an ISO date string into day name, date number, and month name.
 * Falls back to current date if parsing fails.
 */
private fun parseDateInfo(dateString: String): Triple<String, String, String> {
    return try {
        if (dateString.isEmpty()) {
            getCurrentDateInfo()
        } else {
            val isoFormat = SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
            val date = isoFormat.parse(dateString) ?: Date()
            val dayName = SimpleDateFormat("EEE", Locale.getDefault()).format(date)
            val dateNumber = SimpleDateFormat("d", Locale.getDefault()).format(date)
            val monthName = SimpleDateFormat("MMMM yyyy", Locale.getDefault()).format(date)
            Triple(dayName, dateNumber, monthName)
        }
    } catch (e: Exception) {
        Log.e("CalendarGlanceWidget", "Failed to parse date: $dateString", e)
        getCurrentDateInfo()
    }
}

private fun getCurrentDateInfo(): Triple<String, String, String> {
    val now = Date()
    val dayName = SimpleDateFormat("EEE", Locale.getDefault()).format(now)
    val dateNumber = SimpleDateFormat("d", Locale.getDefault()).format(now)
    val monthName = SimpleDateFormat("MMMM yyyy", Locale.getDefault()).format(now)
    return Triple(dayName, dateNumber, monthName)
}

/**
 * Parses the serialized events JSON string back to CalendarEvent objects.
 */
private fun parseEvents(eventsJson: String): List<CalendarEvent> {
    if (eventsJson.isEmpty() || eventsJson == "[]") return emptyList()

    return try {
        val gson = Gson()
        val type = object : TypeToken<List<Map<String, Any?>>>() {}.type
        val items: List<Map<String, Any?>> = gson.fromJson(eventsJson, type)

        items.map { eventMap ->
            CalendarEvent(
                title = eventMap["title"] as? String ?: "",
                time = eventMap["time"] as? String ?: "",
                color = (eventMap["color"] as? Number)?.toInt()
            )
        }
    } catch (e: Exception) {
        Log.e("CalendarGlanceWidget", "Failed to parse events JSON", e)
        emptyList()
    }
}

/**
 * Receiver for Calendar Widget.
 */
class CalendarWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = CalendarGlanceWidget()
}
