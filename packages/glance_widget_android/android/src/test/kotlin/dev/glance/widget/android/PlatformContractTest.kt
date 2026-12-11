package dev.glance.widget.android

import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import io.flutter.plugin.common.MethodCall
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/**
 * Methods the Dart API offers on both platforms but that only mean something
 * on iOS. Android used to answer them with `notImplemented`, which Dart sees
 * as a MissingPluginException -- a crash for cross-platform code that did
 * nothing wrong.
 */
@RunWith(RobolectricTestRunner::class)
class PlatformContractTest {

    private lateinit var context: Context
    private val plugin = GlanceWidgetPlugin()
    private lateinit var binding: io.flutter.embedding.engine.plugins.FlutterPlugin.FlutterPluginBinding

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
        binding = fakePluginBinding(context)
        plugin.onAttachedToEngine(binding)
    }

    @After
    fun tearDown() = plugin.onDetachedFromEngine(binding)

    private fun call(method: String, arguments: Any? = null): RecordingResult {
        val result = RecordingResult()
        plugin.onMethodCall(MethodCall(method, arguments), result)
        return result
    }

    /** Lets a reply launched on the main dispatcher arrive. */
    private fun await(result: RecordingResult): RecordingResult {
        val deadline = System.currentTimeMillis() + 5_000
        while (!result.answered && System.currentTimeMillis() < deadline) {
            shadowOf(Looper.getMainLooper()).idle()
            Thread.sleep(10)
        }
        return result
    }

    @Test
    fun `getWidgetPushToken answers null`() {
        val result = call("getWidgetPushToken")
        assertTrue(result.answered)
        assertFalse(result.notImplemented)
        assertNull(result.value)
    }

    @Test
    fun `timeline refresh calls are accepted as no-ops`() {
        val args = mapOf("widgetId" to "w", "intervalMinutes" to 30)
        listOf("configureTimelineRefresh", "cancelTimelineRefresh").forEach { method ->
            val result = call(method, args)
            assertFalse("$method was not implemented", result.notImplemented)
            assertEquals(true, result.value)
        }
    }

    @Test
    fun `setGlobalTheme and forceRefreshAll answer once the work is done`() {
        val theme = call("setGlobalTheme", mapOf("backgroundColor" to 0xFF000000.toInt()))
        assertEquals(true, await(theme).value)
        val refresh = call("forceRefreshAll")
        assertEquals(true, await(refresh).value)
    }

    @Test
    fun `an unknown method is still notImplemented`() {
        assertTrue(call("noSuchMethod").notImplemented)
    }
}
