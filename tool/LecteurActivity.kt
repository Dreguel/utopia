import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.PlayerView

/**
 * Lecteur natif d'Android, pour les fichiers que le lecteur d'UTOPIA n'affiche pas sur cet appareil :
 * l'image va directement de la puce vidéo à l'écran, sans repasser par l'appli.
 * Rend la position, la durée, si le film est fini, si une image est apparue, et l'erreur éventuelle.
 */
@OptIn(UnstableApi::class)
class LecteurActivity : Activity() {
    private var player: ExoPlayer? = null
    private lateinit var view: PlayerView
    private val main = Handler(Looper.getMainLooper())
    private var seen = false
    private var done = false
    private var audioChosen = false
    private var usualPlayer = false
    private var button: View? = null

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_FULLSCREEN or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
        val root = FrameLayout(this)
        root.setBackgroundColor(Color.BLACK)
        view = PlayerView(this)
        view.setShowSubtitleButton(true)
        view.setShowNextButton(false)
        view.setShowPreviousButton(false)
        view.setShowBuffering(PlayerView.SHOW_BUFFERING_WHEN_PLAYING)
        view.controllerShowTimeoutMs = 4000
        root.addView(view, FrameLayout.LayoutParams(-1, -1))
        val d = resources.displayMetrics.density
        val title = TextView(this)
        title.text = intent.getStringExtra("title")
        title.setTextColor(Color.WHITE)
        title.textSize = 20f
        title.setShadowLayer(8f, 0f, 0f, Color.BLACK)
        root.addView(title, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.START).apply {
            setMargins((32 * d).toInt(), (24 * d).toInt(), (32 * d).toInt(), 0)
        })
        // Retour au lecteur habituel, pour ce titre
        val usual = TextView(this)
        usual.text = "Revenir au lecteur UTOPIA"
        usual.setTextColor(Color.WHITE)
        usual.textSize = 15f
        usual.isFocusable = true
        usual.isClickable = true
        usual.setPadding((16 * d).toInt(), (9 * d).toInt(), (16 * d).toInt(), (9 * d).toInt())
        fun paint(on: Boolean) {
            usual.background = android.graphics.drawable.GradientDrawable().apply {
                cornerRadius = 22 * d
                setColor(if (on) Color.WHITE else 0x66000000)
            }
            usual.setTextColor(if (on) Color.BLACK else Color.WHITE)
        }
        paint(false)
        usual.setOnFocusChangeListener { _, on -> paint(on) }
        usual.setOnClickListener { usualPlayer = true; end(false, null) }
        root.addView(usual, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.END).apply {
            setMargins(0, (20 * d).toInt(), (32 * d).toInt(), 0)
        })
        button = usual
        view.setControllerVisibilityListener(PlayerView.ControllerVisibilityListener {
            title.visibility = it
            usual.visibility = it
            if (it != View.VISIBLE) view.requestFocus()
        })
        setContentView(root)

        val http = DefaultHttpDataSource.Factory().setUserAgent(intent.getStringExtra("ua"))
            .setAllowCrossProtocolRedirects(true).setConnectTimeoutMs(20000).setReadTimeoutMs(20000)
        val p = ExoPlayer.Builder(this, DefaultRenderersFactory(this).setEnableDecoderFallback(true))
            .setMediaSourceFactory(DefaultMediaSourceFactory(http))
            .setSeekBackIncrementMs(10000).setSeekForwardIncrementMs(10000).build()
        player = p
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
            .setPreferredAudioLanguages("fr", "fra", "fre")
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, intent.getBooleanExtra("noSubs", true)).build()
        p.addListener(object : Player.Listener {
            override fun onRenderedFirstFrame() { seen = true }
            override fun onPlayerError(e: PlaybackException) = end(false, e.errorCodeName)
            override fun onPlaybackStateChanged(s: Int) {
                if (s == Player.STATE_ENDED) end(true, null)
                if (s == Player.STATE_READY) main.postDelayed({ if (!seen && !done && p.isPlaying) end(false, "aucune image") }, 12000)
            }
            override fun onTracksChanged(t: Tracks) = frenchOfFrance(t)
        })
        view.player = p
        p.setMediaItem(MediaItem.fromUri(intent.getStringExtra("url")!!), intent.getLongExtra("start", 0L))
        p.prepare()
        p.play()
        view.requestFocus()
    }

    /** Plusieurs pistes françaises : la version de France avant la québécoise, et une piste que l'appareil sait lire. */
    private fun frenchOfFrance(t: Tracks) {
        if (audioChosen) return
        val p = player ?: return
        val french = t.groups.filter { it.type == C.TRACK_TYPE_AUDIO && it.isSupported && it.getTrackFormat(0).language?.startsWith("fr") == true }
        if (t.groups.none { it.type == C.TRACK_TYPE_AUDIO }) return
        audioChosen = true
        if (french.size < 2) return
        val quebec = Regex("vfq|qu[eé]b|canad|fr-ca", RegexOption.IGNORE_CASE)
        val best = french.firstOrNull { val f = it.getTrackFormat(0); !quebec.containsMatchIn("${f.label} ${f.language}") } ?: return
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
            .setOverrideForType(TrackSelectionOverride(best.mediaTrackGroup, 0)).build()
    }

    private fun end(ended: Boolean, error: String?) {
        if (done) return
        done = true
        val p = player
        setResult(RESULT_OK, Intent().putExtra("pos", p?.currentPosition ?: 0L)
            .putExtra("dur", (p?.duration ?: 0L).coerceAtLeast(0L)).putExtra("ended", ended).putExtra("usual", usualPlayer).putExtra("seen", seen).putExtra("error", error))
        finish()
    }

    override fun dispatchKeyEvent(e: KeyEvent): Boolean {
        // Retour : quitte toujours, dès le premier appui, même si l'image est bloquée
        if (e.keyCode == KeyEvent.KEYCODE_BACK) {
            if (e.action == KeyEvent.ACTION_UP) end(false, null)
            return true
        }
        if (button?.hasFocus() == true) {
            view.showController() // le bouton reste affiché tant qu'on est dessus
            return super.dispatchKeyEvent(e)
        }
        return view.dispatchKeyEvent(e) || super.dispatchKeyEvent(e)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() = end(false, null)

    override fun onPause() {
        super.onPause()
        player?.pause()
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        view.player = null
        player?.release()
        player = null
        super.onDestroy()
    }
}
