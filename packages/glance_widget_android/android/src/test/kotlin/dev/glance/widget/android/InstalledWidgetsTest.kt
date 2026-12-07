package dev.glance.widget.android

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import androidx.test.core.app.ApplicationProvider
import dev.glance.widget.android.templates.GaugeWidgetReceiver
import dev.glance.widget.android.templates.SimpleWidgetReceiver
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

@RunWith(RobolectricTestRunner::class)
class InstalledWidgetsTest {

    private lateinit var context: Context

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
    }

    private fun place(receiver: Class<*>, appWidgetId: Int) {
        val provider = ComponentName(context, receiver)
        val manager = shadowOf(AppWidgetManager.getInstance(context))
        manager.addInstalledProvider(AppWidgetProviderInfo().apply { this.provider = provider })
        manager.bindAppWidgetId(appWidgetId, provider)
    }

    @Test
    fun `lists every placed widget with its template`() {
        place(SimpleWidgetReceiver::class.java, 11)
        place(GaugeWidgetReceiver::class.java, 12)

        val widgets = InstalledWidgets.list(context)

        assertEquals(
            setOf("simple" to 11, "gauge" to 12),
            widgets.map { it["template"] to it["appWidgetId"] }.toSet()
        )
        // Nothing was bound to them yet.
        assertTrue(widgets.all { it["widgetId"] == null })
    }

    @Test
    fun `nothing placed is an empty list`() {
        assertEquals(emptyList<Any>(), InstalledWidgets.list(context))
    }

    @Test
    fun `an unknown template cannot be pinned`() {
        assertFalse(InstalledWidgets.requestPin(context, "hologram"))
    }

    @Test
    fun `a launcher without pinning answers false`() {
        shadowOf(AppWidgetManager.getInstance(context)).setRequestPinAppWidgetSupported(false)

        assertFalse(InstalledWidgets.requestPin(context, "simple"))
    }

    @Test
    fun `a launcher with pinning shows the dialog`() {
        shadowOf(AppWidgetManager.getInstance(context)).setRequestPinAppWidgetSupported(true)

        assertTrue(InstalledWidgets.requestPin(context, "simple"))
    }

    @Test
    fun `every template has a receiver`() {
        assertEquals(
            listOf("simple", "progress", "list", "calendar", "image", "chart", "gauge"),
            InstalledWidgets.receivers.keys.toList()
        )
    }
}
