package dev.glance.widget.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * What a background update reads out of an API response, and when it gives up.
 *
 * Robolectric only because `org.json` is a stub in the plain JVM android.jar.
 */
@RunWith(RobolectricTestRunner::class)
class BackgroundResponseTest {

    private fun config(template: String, valuePath: String, subtitlePath: String? = null) =
        BackgroundUpdateConfig(
            widgetId = "w",
            template = template,
            apiUrl = "https://example.com",
            title = "Title",
            valuePath = valuePath,
            subtitlePath = subtitlePath,
            valuePrefix = "$"
        )

    @Test
    fun `a simple widget gets its value and subtitle`() {
        val data = BackgroundResponse.parse(
            """{"bitcoin":{"usd":64120.5,"change":-1.234}}""",
            config("simple", "$.bitcoin.usd", "$.bitcoin.change")
        )

        assertEquals("Title", data["title"])
        assertEquals("$64120.50", data["value"])
        assertEquals("-1.23%", data["subtitle"])
    }

    @Test
    fun `a progress widget reads its value as a percentage`() {
        val data = BackgroundResponse.parse("""{"done":45}""", config("progress", "done"))

        assertEquals(0.45, data["progress"] as Double, 1e-9)
    }

    @Test
    fun `a list widget gets its items from an array`() {
        val data = BackgroundResponse.parse(
            """{"todo":[{"title":"Milk","subtitle":"2 l","checked":true},"Eggs"]}""",
            config("list", "$.todo")
        )

        @Suppress("UNCHECKED_CAST")
        val items = data["items"] as List<Map<String, Any?>>
        assertEquals(listOf("Milk", "Eggs"), items.map { it["text"] })
        assertEquals("2 l", items[0]["secondaryText"])
        assertEquals(listOf(true, false), items.map { it["checked"] })
        // And the list template reads back what it would store.
        val stored = ListItems.parse(GlanceWidgetManager.serializeItems(items))
        assertEquals(listOf("Milk", "Eggs"), stored.map { it.text })
        assertEquals(listOf(true, false), stored.map { it.checked })
    }

    @Test
    fun `a response that is not JSON is invalid, not retried`() {
        assertThrows(BackgroundResponse.Invalid::class.java) {
            BackgroundResponse.parse("<html>", config("simple", "price"))
        }
    }

    @Test
    fun `a path that matches nothing is invalid`() {
        assertThrows(BackgroundResponse.Invalid::class.java) {
            BackgroundResponse.parse("""{"price":1}""", config("simple", "$.cost"))
        }
        assertThrows(BackgroundResponse.Invalid::class.java) {
            BackgroundResponse.parse("""{"todo":"x"}""", config("list", "todo"))
        }
    }

    @Test
    fun `a template background updates cannot render is invalid`() {
        val error = assertThrows(BackgroundResponse.Invalid::class.java) {
            BackgroundResponse.parse("""{"price":1}""", config("chart", "price"))
        }
        assertTrue(error.message!!.contains("simple, progress, list"))
    }

    @Test
    fun `server errors are retried, client errors are not`() {
        assertTrue(GlanceWidgetWorker.HttpError(503).isTransient)
        assertTrue(GlanceWidgetWorker.HttpError(429).isTransient)
        assertFalse(GlanceWidgetWorker.HttpError(404).isTransient)
        assertFalse(GlanceWidgetWorker.HttpError(401).isTransient)
    }
}
