package dev.glance.widget.android

import android.content.Context
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer

/**
 * A plugin binding without an engine behind it.
 *
 * The binding's constructor wants a whole engine. The plugin only reads the
 * application context and the messenger from it, so everything else is left
 * null -- through reflection, since the Java parameters are annotated non-null.
 */
internal fun fakePluginBinding(context: Context): FlutterPlugin.FlutterPluginBinding {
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

internal class FakeMessenger : BinaryMessenger {
    override fun send(channel: String, message: ByteBuffer?) = Unit
    override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) = Unit
    override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) = Unit
}

/** Records how a method call was answered. */
internal class RecordingResult : MethodChannel.Result {
    var answered = false
        private set
    var value: Any? = null
        private set
    var errorCode: String? = null
        private set
    var notImplemented = false
        private set

    override fun success(result: Any?) {
        answered = true
        value = result
    }

    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
        answered = true
        this.errorCode = errorCode
    }

    override fun notImplemented() {
        answered = true
        notImplemented = true
    }
}
