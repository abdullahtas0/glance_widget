package dev.glance.widget.android

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.state.getAppWidgetState
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.test.core.app.ApplicationProvider
import androidx.work.Configuration
import androidx.work.testing.SynchronousExecutor
import androidx.work.testing.WorkManagerTestInitHelper
import dev.glance.widget.android.templates.ListWidgetReceiver
import dev.glance.widget.android.templates.SimpleWidgetReceiver
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/**
 * The configuration activity, and `completeWidgetConfiguration` binding a
 * placed widget to the `widgetId` the user chose.
 */
@RunWith(RobolectricTestRunner::class)
class ConfigureTest {

    private lateinit var context: Context
    private val launcher by lazy { ComponentName(context.packageName, "test.MainActivity") }

    @Before
    fun setUp() {
        context = ApplicationProvider.getApplicationContext()
        // Glance redraws through WorkManager.
        WorkManagerTestInitHelper.initializeTestWorkManager(
            context,
            Configuration.Builder().setExecutor(SynchronousExecutor()).build()
        )
        context.getSharedPreferences("glance_widget_records", Context.MODE_PRIVATE).edit().clear().commit()
        val pm = shadowOf(context.packageManager)
        pm.addActivityIfNotPresent(launcher)
        pm.addIntentFilterForActivity(
            launcher,
            IntentFilter(Intent.ACTION_MAIN).apply { addCategory(Intent.CATEGORY_LAUNCHER) }
        )
    }

    private fun place(receiver: Class<*>, appWidgetId: Int) {
        val provider = ComponentName(context, receiver)
        val manager = shadowOf(AppWidgetManager.getInstance(context))
        manager.addInstalledProvider(AppWidgetProviderInfo().apply { this.provider = provider })
        manager.bindAppWidgetId(appWidgetId, provider)
    }

    private fun boundId(appWidgetId: Int): String? = runBlocking {
        val glanceId = GlanceAppWidgetManager(context).getGlanceIdBy(appWidgetId)
        getAppWidgetState(context, PreferencesGlanceStateDefinition, glanceId)[GlanceWidgetManager.widgetIdKey]
    }

    @Test
    fun `from Android 12 a start is a reconfigure, and opens the app`() {
        assertTrue(GlanceConfigureActivity.opensApp(context, Build.VERSION_CODES.S))
    }

    @Test
    fun `before Android 12 placing a widget does not open the app by default`() {
        assertFalse(GlanceConfigureActivity.opensApp(context, Build.VERSION_CODES.R))
    }

    @Test
    fun `the activity keeps the widget and opens the app with a configure action`() {
        place(SimpleWidgetReceiver::class.java, 41)
        val start = Intent(AppWidgetManager.ACTION_APPWIDGET_CONFIGURE)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, 41)

        val controller = Robolectric.buildActivity(GlanceConfigureActivity::class.java, start).create()
        val activity = controller.get()

        val shadow = shadowOf(activity)
        assertEquals(Activity.RESULT_OK, shadow.resultCode)
        assertEquals(41, shadow.resultIntent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1))
        assertTrue(activity.isFinishing)

        val opened = shadow.nextStartedActivity
        assertNotNull(opened)
        assertEquals(launcher, opened.component)
        val tap = WidgetTapIntent.read(opened)!!
        assertEquals("configure", tap.actionType)
        assertEquals(41, tap.payload?.get("appWidgetId"))
    }

    @Test
    fun `completing binds the placed widget to the chosen id`() = runBlocking {
        place(SimpleWidgetReceiver::class.java, 42)
        WidgetRecordStore.save(context, "btc", "simple", mapOf("title" to "BTC", "value" to "1"), null)

        val outcome = GlanceWidgetManager.completeConfiguration(context, 42, "btc")

        assertTrue(outcome.toString(), outcome.isSuccess)
        assertEquals("btc", boundId(42))
    }

    @Test
    fun `data written for another template is refused, nothing is bound`() = runBlocking {
        place(ListWidgetReceiver::class.java, 43)
        WidgetRecordStore.save(context, "btc", "simple", mapOf("title" to "BTC", "value" to "1"), null)

        val outcome = GlanceWidgetManager.completeConfiguration(context, 43, "btc")

        assertEquals("TEMPLATE_MISMATCH", (outcome as UpdateResult.Error).code)
        assertEquals(null, boundId(43))
    }

    @Test
    fun `an appWidgetId that is not placed is NO_WIDGET_INSTANCE`() = runBlocking {
        val outcome = GlanceWidgetManager.completeConfiguration(context, 999, "btc")

        assertEquals(UpdateResult.ERROR_NO_WIDGET_INSTANCE, (outcome as UpdateResult.Error).code)
    }
}
