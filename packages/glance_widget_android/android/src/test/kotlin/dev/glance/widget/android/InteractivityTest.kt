package dev.glance.widget.android

import android.content.Context
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.mutablePreferencesOf
import androidx.glance.GlanceId
import androidx.glance.appwidget.testing.unit.runGlanceAppWidgetUnitTest
import androidx.glance.testing.unit.hasText
import androidx.test.core.app.ApplicationProvider
import dev.glance.widget.android.templates.SimpleWidgetContent
import io.flutter.plugin.common.MethodCall
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * A widget button runs the app's Dart callback in the background. The engine
 * itself cannot run under Robolectric, so the executor's runner is replaced
 * and these check that it is reached, with what, and only when registered.
 */
@RunWith(RobolectricTestRunner::class)
class InteractivityTest {

    private lateinit var context: Context
    private val dispatched = mutableListOf<Map<String, Any?>>()
    private val originalRunner = GlanceBackgroundExecutor.runner
    private val glanceId = object : GlanceId {}

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
        GlanceBackgroundExecutor.clearHandles(context)
        GlanceBackgroundExecutor.runner = { _, _, event ->
            dispatched.add(event)
            true
        }
    }

    @After
    fun tearDown() {
        GlanceBackgroundExecutor.runner = originalRunner
        GlanceBackgroundExecutor.clearHandles(context)
    }

    private fun press(widgetId: String, actionId: String) = runBlocking {
        val params = androidx.glance.action.actionParametersOf(
            ReportActionCallback.widgetIdKey to widgetId,
            ReportActionCallback.actionTypeKey to "tap",
            ReportActionCallback.actionIdKey to actionId
        )
        ReportActionCallback().onAction(context, glanceId, params)
    }

    @Test
    fun `a button press runs the registered callback with its actionId`() {
        GlanceBackgroundExecutor.saveHandles(context, dispatcher = 1L, callback = 2L)

        press("counter", "increment")

        val event = dispatched.single()
        assertEquals("counter", event["widgetId"])
        assertEquals("tap", event["type"])
        assertEquals(mapOf("actionId" to "increment"), event["payload"])
    }

    @Test
    fun `nothing runs when no callback is registered`() {
        press("counter", "increment")

        assertTrue(dispatched.isEmpty())
    }

    @Test
    fun `the plugin stores the handles Dart registers`() {
        val plugin = GlanceWidgetPlugin()
        val binding = fakePluginBinding(context)
        plugin.onAttachedToEngine(binding)
        val result = RecordingResult()

        plugin.onMethodCall(
            MethodCall(
                "registerBackgroundCallback",
                mapOf("dispatcherHandle" to 11L, "callbackHandle" to 22L)
            ),
            result
        )
        plugin.onDetachedFromEngine(binding)

        assertEquals(true, result.value)
        assertEquals(
            GlanceBackgroundExecutor.Handles(dispatcher = 11L, callback = 22L),
            GlanceBackgroundExecutor.handles(context)
        )
    }

    @Test
    fun `buttons are read from the wire, malformed ones skipped, at most three`() {
        val buttons = WidgetButtons.fromWire(
            listOf(
                mapOf("id" to "a", "label" to "A"),
                mapOf("label" to "no id"),
                "not a map",
                mapOf("id" to "b"),
                mapOf("id" to "c", "label" to "C"),
                mapOf("id" to "d", "label" to "D")
            )
        )

        assertEquals(listOf("a", "b", "c"), buttons.map { it.id })
        assertEquals("b", buttons[1].label)
        assertEquals(buttons, WidgetButtons.decode(WidgetButtons.encode(buttons)))
        assertTrue(WidgetButtons.decode(null).isEmpty())
    }

    @Test
    fun `the simple template shows its buttons`() = runGlanceAppWidgetUnitTest {
        setContext(context)
        setAppWidgetSize(DpSize(250.dp, 180.dp))
        provideComposable {
            SimpleWidgetContent(
                mutablePreferencesOf(
                    GlanceWidgetManager.widgetIdKey to "counter",
                    GlanceWidgetManager.titleKey to "Count",
                    GlanceWidgetManager.valueKey to "3",
                    GlanceWidgetManager.actionsKey to WidgetButtons.encode(
                        listOf(WidgetButtons.Button("increment", "+1"))
                    )
                )
            )
        }
        onNode(hasText("+1")).assertExists()
    }

    @Test
    fun `the smallest slot drops the buttons for the value`() = runGlanceAppWidgetUnitTest {
        setContext(context)
        setAppWidgetSize(DpSize(110.dp, 40.dp))
        provideComposable {
            SimpleWidgetContent(
                mutablePreferencesOf(
                    GlanceWidgetManager.widgetIdKey to "counter",
                    GlanceWidgetManager.titleKey to "Count",
                    GlanceWidgetManager.valueKey to "3",
                    GlanceWidgetManager.actionsKey to WidgetButtons.encode(
                        listOf(WidgetButtons.Button("increment", "+1"))
                    )
                )
            )
        }
        onNode(hasText("+1")).assertDoesNotExist()
        onNode(hasText("3")).assertExists()
    }

    @Test
    fun `an update without actions clears the stored buttons`() {
        val prefs = mutablePreferencesOf(GlanceWidgetManager.actionsKey to "[]")
        GlanceWidgetManager.writeActions(prefs, null)
        assertNull(prefs[GlanceWidgetManager.actionsKey])
    }
}
