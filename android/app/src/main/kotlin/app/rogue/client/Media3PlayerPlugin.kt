package app.rogue.client

import android.content.Context
import android.graphics.Color
import android.os.Build
import android.view.ViewGroup
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Android video playback through ExoPlayer/Media3.
 *
 * ExoPlayer hands the decoder's output directly to a SurfaceView, which is the
 * path the TV's native 4K apps use. media_kit remains the desktop engine; its
 * libmpv `vo=gpu` path renders 4K through a Flutter texture and drops frames on
 * low-power TV SoCs.
 */
class Media3PlayerPlugin(private val context: Context) : MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private var player: ExoPlayer? = null
    private var completed = false
    private var volume = 1f

    fun register(engine: FlutterEngine) {
        val methodChannel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel.setMethodCallHandler(this)
        channel = methodChannel
        engine.platformViewsController.registry.registerViewFactory(
            VIEW_TYPE,
            Media3ViewFactory(context, this),
        )
    }

    private fun ensurePlayer(): ExoPlayer {
        player?.let { return it }
        val created = ExoPlayer.Builder(context).build().also {
            it.repeatMode = Player.REPEAT_MODE_OFF
            it.setHandleAudioBecomingNoisy(true)
            it.addListener(object : Player.Listener {
                override fun onPlaybackStateChanged(playbackState: Int) {
                    if (playbackState == Player.STATE_ENDED) completed = true
                }
            })
        }
        player = created
        return created
    }

    fun createView(): PlayerView {
        return PlayerView(context).apply {
            useController = false
            resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
            setShutterBackgroundColor(Color.BLACK)
            isFocusable = false
            descendantFocusability = ViewGroup.FOCUS_BLOCK_DESCENDANTS
            player = ensurePlayer()
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "open" -> {
                    val url = call.argument<String>("url") ?: error("Missing url")
                    val start = call.argument<Number>("start")?.toLong() ?: 0L
                    val play = call.argument<Boolean>("play") ?: true
                    val requestedVolume =
                        call.argument<Number>("volume")?.toFloat() ?: 1f
                    open(url, start, play, requestedVolume)
                    result.success(null)
                }
                "play" -> {
                    ensurePlayer().play()
                    result.success(null)
                }
                "pause" -> {
                    ensurePlayer().pause()
                    result.success(null)
                }
                "playOrPause" -> {
                    val p = ensurePlayer()
                    if (p.isPlaying) p.pause() else p.play()
                    result.success(null)
                }
                "seek" -> {
                    val position = call.argument<Number>("position")?.toLong() ?: 0L
                    ensurePlayer().seekTo(position.coerceAtLeast(0L))
                    result.success(null)
                }
                "setVolume" -> {
                    val requested = call.argument<Number>("volume")?.toFloat() ?: 1f
                    volume = requested.coerceIn(0f, 1f)
                    ensurePlayer().volume = volume
                    result.success(null)
                }
                "setSubtitleTrack" -> {
                    setSubtitleTrack(call.argument<String?>("id"))
                    result.success(null)
                }
                "stop" -> {
                    player?.stop()
                    player?.clearMediaItems()
                    completed = false
                    result.success(null)
                }
                "getState" -> result.success(state())
                "isFireTv" -> result.success(isFireTv())
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("media3", error.message, null)
        }
    }

    private fun open(
        url: String,
        startMs: Long,
        play: Boolean,
        requestedVolume: Float,
    ) {
        val p = ensurePlayer()
        completed = false
        volume = requestedVolume.coerceIn(0f, 1f)

        val dataSource = DefaultHttpDataSource.Factory()
            // The panel rejects some Android/ExoPlayer agents; libmpv's agent is
            // accepted. This is only the media stream request.
            .setUserAgent("Lavf/60.16.100")
            .setAllowCrossProtocolRedirects(true)
            .setConnectTimeoutMs(15000)
            .setReadTimeoutMs(15000)

        val item = MediaItem.fromUri(url)
        val source: MediaSource =
            if (url.contains(".m3u8", ignoreCase = true)) {
                HlsMediaSource.Factory(dataSource).createMediaSource(item)
            } else {
                ProgressiveMediaSource.Factory(dataSource).createMediaSource(item)
            }

        p.setMediaSource(source, startMs.coerceAtLeast(0L))
        p.volume = volume
        p.prepare()
        p.playWhenReady = play
    }

    private fun state(): Map<String, Any?> {
        val p = player
        if (p == null) {
            return mapOf(
                "position" to 0,
                "duration" to 0,
                "playing" to false,
                "buffering" to false,
                "completed" to false,
                "error" to null,
                "volume" to (volume * 100).toInt(),
                "tracks" to emptyList<Map<String, Any?>>(),
                "activeSubtitle" to null,
            )
        }

        val tracks = mutableListOf<Map<String, Any?>>()
        var active: String? = null
        val groups = p.currentTracks.groups
        for (groupIndex in groups.indices) {
            val group = groups[groupIndex]
            if (group.type != C.TRACK_TYPE_TEXT) continue
            for (trackIndex in 0 until group.length) {
                if (!group.isTrackSupported(trackIndex)) continue
                val format = group.getTrackFormat(trackIndex)
                val id = "$groupIndex:$trackIndex"
                val selected = group.isTrackSelected(trackIndex)
                if (selected) active = id
                tracks.add(
                    mapOf(
                        "id" to id,
                        "title" to format.label,
                        "language" to format.language,
                        "selected" to selected,
                    ),
                )
            }
        }

        return mapOf(
            "position" to p.currentPosition.coerceAtLeast(0L),
            "duration" to if (p.duration == C.TIME_UNSET) 0L else p.duration,
            "playing" to p.isPlaying,
            "buffering" to (p.playbackState == Player.STATE_BUFFERING),
            "completed" to completed,
            "error" to p.playerError?.message,
            "volume" to (p.volume * 100).toInt(),
            "tracks" to tracks,
            "activeSubtitle" to active,
        )
    }

    private fun setSubtitleTrack(id: String?) {
        val p = ensurePlayer()
        val builder = p.trackSelectionParameters.buildUpon()
        if (id == null) {
            builder.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
            builder.clearOverridesOfType(C.TRACK_TYPE_TEXT)
        } else {
            val parts = id.split(":")
            val groupIndex = parts.getOrNull(0)?.toIntOrNull() ?: return
            val trackIndex = parts.getOrNull(1)?.toIntOrNull() ?: return
            val group = p.currentTracks.groups.getOrNull(groupIndex) ?: return
            if (group.type != C.TRACK_TYPE_TEXT) return
            if (!group.isTrackSupported(trackIndex)) return
            builder.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
            builder.clearOverridesOfType(C.TRACK_TYPE_TEXT)
            builder.setOverrideForType(
                TrackSelectionOverride(group.mediaTrackGroup, trackIndex),
            )
        }
        p.trackSelectionParameters = builder.build()
    }

    companion object {
        const val CHANNEL = "app.rogue.client/media3"
        const val VIEW_TYPE = "app.rogue.client/media3_view"

        fun isFireTv(): Boolean =
            Build.MANUFACTURER.equals("Amazon", ignoreCase = true) ||
                Build.MODEL?.startsWith("AFT") == true
    }
}

private class Media3ViewFactory(
    private val context: Context,
    private val plugin: Media3PlayerPlugin,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        return Media3PlatformView(context, plugin)
    }
}

private class Media3PlatformView(
    context: Context,
    plugin: Media3PlayerPlugin,
) : PlatformView {
    private val view = plugin.createView()

    override fun getView() = view

    override fun dispose() {
        view.player = null
    }
}
