package dev.glance.widget.android

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.util.Locale

/**
 * Turns a background-update API response into the data one template takes.
 *
 * Split out of [GlanceWidgetWorker] so that what decides between "try again"
 * and "give up" can be tested without a network or a WorkManager: a response
 * that will never parse is a configuration error, and retrying it only burns
 * battery until WorkManager's backoff runs out.
 */
object BackgroundResponse {

    /** The templates a background update can render. */
    val supportedTemplates = listOf("simple", "progress", "list")

    /** The response, or the configuration, can never produce a widget. */
    class Invalid(message: String, cause: Throwable? = null) : Exception(message, cause)

    /**
     * The data for [config]'s template, read out of [json].
     *
     * @throws Invalid when [json] is not JSON, a path matches nothing, or the
     * template is not one a background update supports.
     */
    fun parse(json: String, config: BackgroundUpdateConfig): Map<String, Any?> {
        val root = try {
            JSONObject(json)
        } catch (e: JSONException) {
            throw Invalid("the response is not a JSON object", e)
        }
        return when (config.template) {
            "simple", "progress" -> valueData(root, config)
            "list" -> listData(root, config)
            else -> throw Invalid(
                "template '${config.template}' cannot be updated in the background; " +
                    "supported: ${supportedTemplates.joinToString()}"
            )
        }
    }

    private fun valueData(root: JSONObject, config: BackgroundUpdateConfig): Map<String, Any?> {
        val value = extract(root, config.valuePath)
            ?: throw Invalid("valuePath '${config.valuePath}' matches nothing in the response")
        val data = mutableMapOf<String, Any?>(
            "title" to config.title,
            "value" to formatValue(value, config.valuePrefix, config.valueSuffix),
            "subtitle" to config.subtitlePath?.let { formatSubtitle(extract(root, it)) }
        )
        if (config.template == "progress") {
            // A progress widget needs a fraction. The value is read as a
            // percentage, 0-100, which is what APIs that report one send.
            (value as? Number ?: value.toString().toDoubleOrNull())?.let {
                data["progress"] = (it.toDouble() / 100.0).coerceIn(0.0, 1.0)
            }
        }
        return data
    }

    /**
     * A list's items from the array at `valuePath`.
     *
     * Each element is either a plain value, shown as the item's text, or an
     * object read by the names the list template uses -- `text`, then `title`
     * or `name`; `secondaryText` or `subtitle`; and `checked`.
     */
    private fun listData(root: JSONObject, config: BackgroundUpdateConfig): Map<String, Any?> {
        val array = extract(root, config.valuePath) as? JSONArray
            ?: throw Invalid("valuePath '${config.valuePath}' does not point at an array")
        val items = (0 until array.length()).map { index ->
            when (val element = array.get(index)) {
                is JSONObject -> mapOf(
                    "text" to (element.optStringOrNull("text")
                        ?: element.optStringOrNull("title")
                        ?: element.optStringOrNull("name")
                        ?: ""),
                    "secondaryText" to (element.optStringOrNull("secondaryText")
                        ?: element.optStringOrNull("subtitle")),
                    "checked" to element.optBoolean("checked", false)
                )
                else -> mapOf("text" to element.toString(), "checked" to false)
            }
        }
        return mapOf("title" to config.title, "items" to items)
    }

    private fun JSONObject.optStringOrNull(name: String): String? =
        if (has(name) && !isNull(name)) get(name).toString() else null

    /**
     * Reads [path] out of [json]: `$.data.price`, `data.price`, `items[0].value`.
     * Null when any step is missing.
     */
    fun extract(json: JSONObject, path: String): Any? {
        val cleanPath = path.removePrefix("$.").removePrefix("$")
        if (cleanPath.isEmpty()) return json

        var current: Any = json
        for (part in cleanPath.split(".", "[", "]").filter { it.isNotEmpty() }) {
            current = when (current) {
                is JSONObject -> if (current.has(part) && !current.isNull(part)) current.get(part) else return null
                is JSONArray -> {
                    val index = part.toIntOrNull() ?: return null
                    if (index in 0 until current.length()) current.get(index) else return null
                }
                else -> return null
            }
        }
        return current
    }

    internal fun formatValue(value: Any?, prefix: String?, suffix: String?): String {
        if (value == null) return ""
        val text = when (value) {
            is Number -> {
                val d = value.toDouble()
                if (d == d.toLong().toDouble()) d.toLong().toString() else String.format(Locale.US, "%.2f", d)
            }
            else -> value.toString()
        }
        return "${prefix.orEmpty()}$text${suffix.orEmpty()}"
    }

    internal fun formatSubtitle(value: Any?): String? = when (value) {
        null -> null
        is Number -> {
            val d = value.toDouble()
            "${if (d >= 0) "+" else ""}${String.format(Locale.US, "%.2f", d)}%"
        }
        else -> value.toString()
    }
}
