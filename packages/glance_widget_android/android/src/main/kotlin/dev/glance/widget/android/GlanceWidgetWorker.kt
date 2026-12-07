package dev.glance.widget.android

import android.content.Context
import android.util.Log
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL

/**
 * CoroutineWorker that fetches data from API and updates widgets.
 *
 * This worker runs in the background even when the app is closed,
 * ensuring widgets stay up-to-date with the latest data.
 */
class GlanceWidgetWorker(
    context: Context,
    params: WorkerParameters
) : CoroutineWorker(context, params) {

    companion object {
        private const val TAG = "GlanceWidgetWorker"
        private const val CONNECT_TIMEOUT = 15000 // 15 seconds
        private const val READ_TIMEOUT = 15000 // 15 seconds
    }

    override suspend fun doWork(): Result {
        val widgetId = inputData.getString("widgetId")
        if (widgetId == null) {
            Log.e(TAG, "Widget ID not provided")
            return Result.failure()
        }

        Log.d(TAG, "Starting background update for widget: $widgetId")

        val config = BackgroundUpdateConfig.load(applicationContext, widgetId)
        if (config == null) {
            Log.e(TAG, "No configuration found for widget: $widgetId")
            return Result.failure()
        }

        if (!config.enabled) {
            Log.d(TAG, "Background updates disabled for widget: $widgetId")
            return Result.success()
        }

        // A network failure is worth retrying; a response that does not parse,
        // or a path that matches nothing, will fail the same way every time,
        // so retrying it only burns battery until the backoff runs out.
        val response = try {
            fetchData(config.apiUrl, config.headers)
        } catch (e: HttpError) {
            Log.w(TAG, "Background update for $widgetId: HTTP ${e.code}")
            return if (e.isTransient) Result.retry() else Result.failure()
        } catch (e: java.io.IOException) {
            Log.w(TAG, "Background update for $widgetId: network error", e)
            return Result.retry()
        }

        val data = try {
            BackgroundResponse.parse(response, config)
        } catch (e: BackgroundResponse.Invalid) {
            Log.e(TAG, "Background update for $widgetId cannot succeed: ${e.message}")
            return Result.failure()
        }

        return when (val result = GlanceWidgetManager.applyUpdate(applicationContext, config.template, widgetId, data, null)) {
            is UpdateResult.Success -> {
                Log.d(TAG, "Background update completed for widget: $widgetId")
                Result.success()
            }
            is UpdateResult.Error -> {
                Log.e(TAG, "Widget update error: ${result.code} - ${result.message}")
                Result.retry()
            }
        }
    }

    /** A non-200 answer. 5xx and 429 may pass; anything else will not. */
    class HttpError(val code: Int) : java.io.IOException("HTTP error code: $code") {
        val isTransient: Boolean get() = code >= 500 || code == 429 || code == 408
    }

    /**
     * Fetches data from the given URL with optional headers.
     */
    private suspend fun fetchData(url: String, headers: Map<String, String>): String {
        return withContext(Dispatchers.IO) {
            val connection = URL(url).openConnection() as HttpURLConnection
            try {
                connection.connectTimeout = CONNECT_TIMEOUT
                connection.readTimeout = READ_TIMEOUT
                connection.requestMethod = "GET"

                // Add custom headers
                headers.forEach { (key, value) ->
                    connection.setRequestProperty(key, value)
                }

                // Add default headers
                connection.setRequestProperty("Accept", "application/json")

                val responseCode = connection.responseCode
                if (responseCode != HttpURLConnection.HTTP_OK) {
                    throw HttpError(responseCode)
                }

                connection.inputStream.bufferedReader().use { it.readText() }
            } finally {
                connection.disconnect()
            }
        }
    }
}
