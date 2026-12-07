package dev.glance.widget.android

import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import java.nio.ByteBuffer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/**
 * A process can host more than one Flutter engine: a background isolate, a
 * WorkManager runner, an add-to-app screen. [GlanceWidgetManager] is a
 * process-wide singleton, and it used to behave as if there were only ever
 * one engine:
 *
 *  - attaching a second engine reset the shared event sink to null, so the
 *    first engine stopped receiving taps;
 *  - detaching any engine cancelled the shared coroutine scope for good, so
 *    theme updates, refreshes and the action queue silently stopped for every
 *    engine still attached.
 *
 * Both are reproduced here with two real plugin instances.
 */
@RunWith(RobolectricTestRunner::class)
class MultiEngineTest {

    private lateinit var context: Context
    private val attached = mutableListOf<Pair<GlanceWidgetPlugin, FlutterPlugin.FlutterPluginBinding>>()

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
        prefs().edit().clear().commit()
    }

    @After
    fun tearDown() {
        attached.forEach { (plugin, binding) ->
            plugin.onCancel(null)
            plugin.onDetachedFromEngine(binding)
        }
        attached.clear()
    }

    @Test
    fun `detaching one engine leaves the other one working`() {
        val first = attach()
        val firstSink = RecordingSink()
        first.onListen(null, firstSink)

        // A second engine comes up, listens, and goes away again.
        val second = attach()
        val secondSink = RecordingSink()
        second.onListen(null, secondSink)
        second.onCancel(null)
        detach(second)

        // The shared scope is still alive...
        assertTrue("manager scope was cancelled by a detach", GlanceWidgetManager.isScopeActive)

        // ...and the first engine still hears taps.
        GlanceWidgetManager.recordActionEvent(context, "btc", "tap")
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("btc"), firstSink.events.map { it["widgetId"] })
        assertTrue(secondSink.events.isEmpty())
    }

    @Test
    fun `attaching a second engine does not deafen the first`() {
        val first = attach()
        val firstSink = RecordingSink()
        first.onListen(null, firstSink)

        attach()

        GlanceWidgetManager.recordActionEvent(context, "eth", "tap")
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("eth"), firstSink.events.map { it["widgetId"] })
    }

    @Test
    fun `events reach every listening engine, and each removes only its own sink`() {
        val first = attach()
        val firstSink = RecordingSink()
        first.onListen(null, firstSink)
        val second = attach()
        val secondSink = RecordingSink()
        second.onListen(null, secondSink)

        GlanceWidgetManager.recordActionEvent(context, "a", "tap")
        shadowOf(Looper.getMainLooper()).idle()
        second.onCancel(null)
        GlanceWidgetManager.recordActionEvent(context, "b", "tap")
        shadowOf(Looper.getMainLooper()).idle()

        assertEquals(listOf("a", "b"), firstSink.events.map { it["widgetId"] })
        assertEquals(listOf("a"), secondSink.events.map { it["widgetId"] })
    }

    @Test
    fun `the action queue still works after another engine detached`() {
        val engine = attach()
        engine.onListen(null, RecordingSink())
        engine.onCancel(null)
        detach(engine)

        // Nobody is listening now, so the tap has to be queued -- which runs
        // on the manager's scope and needs it to be alive.
        GlanceWidgetManager.recordActionEvent(context, "queued", "tap")

        val stored = awaitQueue()
        assertNotNull("tap was not queued after an engine detached", stored)
        assertEquals(
            listOf("queued"),
            ActionQueue.decode(ActionQueue.read(stored)).map { it.widgetId }
        )
    }

    // Helpers

    private fun prefs() =
        context.getSharedPreferences("glance_widget_prefs", Context.MODE_PRIVATE)

    private fun awaitQueue(): String? {
        val deadline = System.currentTimeMillis() + 5_000
        while (System.currentTimeMillis() < deadline) {
            prefs().getString(ActionQueue.STORAGE_KEY, null)?.let { return it }
            Thread.sleep(20)
        }
        return null
    }

    private fun attach(): GlanceWidgetPlugin {
        val plugin = GlanceWidgetPlugin()
        val binding = binding()
        plugin.onAttachedToEngine(binding)
        attached.add(plugin to binding)
        return plugin
    }

    private fun detach(plugin: GlanceWidgetPlugin) {
        val entry = attached.first { it.first === plugin }
        plugin.onDetachedFromEngine(entry.second)
        attached.remove(entry)
    }

    /**
     * The binding's constructor wants a whole engine. The plugin only reads
     * the application context and the messenger from it, so everything else
     * is left null -- through reflection, since the Java parameters are
     * annotated non-null.
     */
    private fun binding(): FlutterPlugin.FlutterPluginBinding {
        val messenger = FakeMessenger()
        val constructor = FlutterPlugin.FlutterPluginBinding::class.java.constructors
            .maxByOrNull { it.parameterCount }!!
        val args = constructor.parameterTypes.map { type ->
            when {
                Context::class.java.isAssignableFrom(type) -> context
                BinaryMessenger::class.java.isAssignableFrom(type) -> messenger
                else -> null
            }
        }
        return constructor.newInstance(*args.toTypedArray()) as FlutterPlugin.FlutterPluginBinding
    }

    private class RecordingSink : EventChannel.EventSink {
        val events = mutableListOf<Map<*, *>>()
        override fun success(event: Any?) {
            events.add(event as Map<*, *>)
        }
        override fun error(errorCode: String?, errorMessage: String?, errorDetails: Any?) = Unit
        override fun endOfStream() = Unit
    }

    private class FakeMessenger : BinaryMessenger {
        override fun send(channel: String, message: ByteBuffer?) = Unit
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) = Unit
        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) = Unit
    }
}
