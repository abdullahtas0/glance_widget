package dev.glance.widget.android

import android.os.Build
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.appwidget.testing.unit.runGlanceAppWidgetUnitTest
import androidx.glance.testing.unit.hasText
import androidx.test.core.app.ApplicationProvider
import dev.glance.widget.android.templates.ListWidgetContent
import dev.glance.widget.android.templates.ProgressWidgetContent
import dev.glance.widget.android.templates.SimpleWidgetContent
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * Generated previews: when they are published, and that the sample data
 * actually renders in the templates that publish one.
 */
@RunWith(RobolectricTestRunner::class)
class GlancePreviewPublisherTest {

    private val day = GlancePreviewPublisher.INTERVAL_MS
    private val v = Build.VERSION_CODES.VANILLA_ICE_CREAM

    @Test
    fun `nothing is published below Android 15`() {
        assertFalse(GlancePreviewPublisher.isDue(v - 1, 0L, 10 * day))
    }

    @Test
    fun `the first attach publishes`() {
        assertTrue(GlancePreviewPublisher.isDue(v, 0L, 10 * day))
    }

    @Test
    fun `a second attach the same day does not, the rate limit is daily`() {
        assertFalse(GlancePreviewPublisher.isDue(v, 10 * day, 10 * day + day / 2))
        assertTrue(GlancePreviewPublisher.isDue(v, 10 * day, 11 * day))
    }

    @Test
    fun `a clock set backwards does not stop publishing forever`() {
        assertTrue(GlancePreviewPublisher.isDue(v, 10 * day, 5 * day))
    }

    @Test
    fun `the simple sample renders`() = runGlanceAppWidgetUnitTest {
        setContext(ApplicationProvider.getApplicationContext())
        setAppWidgetSize(DpSize(180.dp, 110.dp))
        provideComposable { SimpleWidgetContent(GlancePreviewPublisher.simpleSample()) }
        onNode(hasText("Bitcoin")).assertExists()
    }

    @Test
    fun `the progress sample renders`() = runGlanceAppWidgetUnitTest {
        setContext(ApplicationProvider.getApplicationContext())
        setAppWidgetSize(DpSize(180.dp, 180.dp))
        provideComposable { ProgressWidgetContent(GlancePreviewPublisher.progressSample()) }
        onNode(hasText("Download")).assertExists()
    }

    @Test
    fun `the list sample renders its rows`() = runGlanceAppWidgetUnitTest {
        setContext(ApplicationProvider.getApplicationContext())
        setAppWidgetSize(DpSize(250.dp, 250.dp))
        provideComposable { ListWidgetContent(GlancePreviewPublisher.listSample()) }
        onNode(hasText("Call Alex")).assertExists()
    }
}
