package dev.glance.widget.android

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.mutablePreferencesOf
import androidx.glance.appwidget.testing.unit.hasStartActivityClickAction
import androidx.glance.appwidget.testing.unit.runGlanceAppWidgetUnitTest
import androidx.test.core.app.ApplicationProvider
import dev.glance.widget.android.templates.SimpleWidgetContent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/**
 * A tap on an Android widget used to run a background callback and nothing
 * else: the app never opened. It now starts the app's launch activity, with
 * the tap in its extras for the plugin to report.
 */
@RunWith(RobolectricTestRunner::class)
class WidgetTapTest {

    private lateinit var context: Context
    private val launcher by lazy { ComponentName(context.packageName, "test.MainActivity") }

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
        context.getSharedPreferences("glance_widget_prefs", Context.MODE_PRIVATE).edit().clear().commit()
        val pm = shadowOf(context.packageManager)
        pm.addActivityIfNotPresent(launcher)
        pm.addIntentFilterForActivity(
            launcher,
            IntentFilter(Intent.ACTION_MAIN).apply { addCategory(Intent.CATEGORY_LAUNCHER) }
        )
    }

    @Test
    fun `a tap starts the launch activity carrying the widget id`() {
        val intent = WidgetTapIntent.launchIntent(context, "btc", "tap")

        assertNotNull(intent)
        assertEquals(launcher, intent!!.component)
        assertEquals("btc", intent.getStringExtra(WidgetTapIntent.EXTRA_WIDGET_ID))
        assertEquals("tap", intent.getStringExtra(WidgetTapIntent.EXTRA_ACTION))
        // Without SINGLE_TOP and CLEAR_TOP a running app is only brought
        // forward and never sees the intent.
        assertEquals(
            Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP,
            intent.flags and (Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        )
    }

    @Test
    fun `the template's root click starts the launch activity`() = runGlanceAppWidgetUnitTest {
        setContext(context)
        setAppWidgetSize(DpSize(180.dp, 110.dp))
        provideComposable {
            SimpleWidgetContent(
                mutablePreferencesOf(
                    GlanceWidgetManager.widgetIdKey to "btc",
                    GlanceWidgetManager.titleKey to "BTC",
                    GlanceWidgetManager.valueKey to "64120"
                )
            )
        }
        onNode(hasStartActivityClickAction(WidgetTapIntent.launchIntent(context, "btc", "tap")!!))
            .assertExists()
    }

    @Test
    fun `a deep link is pinned to this app`() {
        val intent = WidgetTapIntent.deepLinkIntent(context, "myapp://detail/7", "btc")

        assertEquals(Intent.ACTION_VIEW, intent.action)
        assertEquals(context.packageName, intent.`package`)
        assertEquals("btc", intent.getStringExtra(WidgetTapIntent.EXTRA_WIDGET_ID))
    }

    @Test
    fun `a deep link nothing in the app answers opens the app instead`() = runGlanceAppWidgetUnitTest {
        setContext(context)
        setAppWidgetSize(DpSize(180.dp, 110.dp))
        provideComposable {
            SimpleWidgetContent(
                mutablePreferencesOf(
                    GlanceWidgetManager.widgetIdKey to "btc",
                    GlanceWidgetManager.titleKey to "BTC",
                    GlanceWidgetManager.valueKey to "64120",
                    GlanceWidgetManager.deepLinkUriKey to "unhandled://detail/7"
                )
            )
        }
        onNode(hasStartActivityClickAction(WidgetTapIntent.launchIntent(context, "btc", "tap")!!))
            .assertExists()
    }

    @Test
    fun `a deep link the app answers is started as the link`() = runGlanceAppWidgetUnitTest {
        val detail = ComponentName(context.packageName, "test.DetailActivity")
        val pm = shadowOf(context.packageManager)
        pm.addActivityIfNotPresent(detail)
        pm.addIntentFilterForActivity(
            detail,
            IntentFilter(Intent.ACTION_VIEW).apply {
                addCategory(Intent.CATEGORY_DEFAULT)
                addDataScheme("myapp")
            }
        )
        setContext(context)
        setAppWidgetSize(DpSize(180.dp, 110.dp))
        provideComposable {
            SimpleWidgetContent(
                mutablePreferencesOf(
                    GlanceWidgetManager.widgetIdKey to "btc",
                    GlanceWidgetManager.titleKey to "BTC",
                    GlanceWidgetManager.valueKey to "64120",
                    GlanceWidgetManager.deepLinkUriKey to "myapp://detail/7"
                )
            )
        }
        onNode(
            hasStartActivityClickAction(WidgetTapIntent.deepLinkIntent(context, "myapp://detail/7", "btc"))
        ).assertExists()
    }

    @Test
    fun `the plugin's read of the intent queues a tap when nobody listens`() {
        val intent = WidgetTapIntent.launchIntent(context, "btc", "itemTap", index = 2)

        val tap = WidgetTapIntent.consume(context, intent)

        assertEquals(WidgetTapIntent.Tap("btc", "itemTap", mapOf("index" to 2)), tap)
        val stored = awaitQueue()
        assertNotNull("tap was not queued", stored)
        val queued = ActionQueue.decode(ActionQueue.read(stored)).single()
        assertEquals("btc", queued.widgetId)
        assertEquals("itemTap", queued.type)
    }

    @Test
    fun `an intent is reported once, not again on recreation`() {
        val intent = WidgetTapIntent.launchIntent(context, "btc", "tap")

        assertNotNull(WidgetTapIntent.consume(context, intent))
        assertNull(WidgetTapIntent.consume(context, intent))
    }

    @Test
    fun `an intent that did not come from a widget is ignored`() {
        assertNull(WidgetTapIntent.consume(context, Intent(Intent.ACTION_MAIN)))
        assertNull(WidgetTapIntent.consume(context, null))
    }

    private fun awaitQueue(): String? {
        val prefs = context.getSharedPreferences("glance_widget_prefs", Context.MODE_PRIVATE)
        val deadline = System.currentTimeMillis() + 5_000
        while (System.currentTimeMillis() < deadline) {
            prefs.getString(ActionQueue.STORAGE_KEY, null)?.let { return it }
            Thread.sleep(20)
        }
        return null
    }
}
