import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import android.view.GestureDetector
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import java.util.Locale

/**
 * Lecteur natif d'Android, habillé comme celui d'UTOPIA (mêmes police, icônes, couleurs et touches).
 * L'image va directement de la puce vidéo à l'écran, sans repasser par l'appli : la 4K et le HDR
 * sortent tels quels, là où l'interface est souvent dessinée en Full HD.
 * Rend la position, la durée, si le film est fini, si une image est apparue, et l'erreur éventuelle.
 */
@OptIn(UnstableApi::class)
class LecteurActivity : Activity() {
    private var player: ExoPlayer? = null
    private lateinit var view: PlayerView
    private lateinit var controls: FrameLayout
    private lateinit var bar: SeekLine
    private lateinit var left: TextView
    private lateinit var right: TextView
    private lateinit var play: TextView
    private lateinit var quality: TextView
    private lateinit var spinner: ProgressBar
    private lateinit var toast: TextView
    private lateinit var speedChip: LinearLayout
    private lateinit var fitChip: LinearLayout
    private lateinit var root: FrameLayout
    private var panel: FrameLayout? = null
    private var panelRows = listOf<View>()
    private var panelFrom: View? = null
    private val main = Handler(Looper.getMainLooper())
    private var seen = false
    private var done = false
    private var audioChosen = false
    private var next = false
    private var rows = listOf<List<View>>()
    private var seekTarget: Long? = null
    private var held = 0
    private var fit = 0

    private val d get() = resources.displayMetrics.density
    private fun dp(v: Number) = (v.toFloat() * d).toInt()
    private val accent get() = intent.getIntExtra("accent", 0xFF8B5CF6.toInt())
    private val step get() = intent.getIntExtra("step", 10) * 1000L
    private fun font(name: String): Typeface = try { Typeface.createFromAsset(assets, "flutter_assets/$name") } catch (e: Exception) { Typeface.DEFAULT_BOLD }
    private val icons by lazy { font("fonts/MaterialIcons-Regular.otf") }
    private val regular by lazy { font("assets/fonts/Inter-Medium.ttf") }
    private val bold by lazy { font("assets/fonts/Inter-Bold.ttf") }
    private val heavy by lazy { font("assets/fonts/Inter-ExtraBold.ttf") }
    private fun icon(name: String): String = intent.getIntExtra("i_$name", 0).let { if (it == 0) "" else String(Character.toChars(it)) }

    private fun text(t: String, size: Float, face: Typeface, color: Int = Color.WHITE) = TextView(this).apply {
        text = t; textSize = size; typeface = face; setTextColor(color); includeFontPadding = false
    }

    private fun round(color: Int, radius: Float) = GradientDrawable().apply { setColor(color); cornerRadius = radius }

    // ---------- Construction de l'écran

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_FULLSCREEN or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
            View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        root = FrameLayout(this)
        root.setBackgroundColor(Color.BLACK)
        view = PlayerView(this)
        view.useController = false
        root.addView(view, FrameLayout.LayoutParams(-1, -1))
        root.addView(touchLayer(), FrameLayout.LayoutParams(-1, -1))
        spinner = ProgressBar(this)
        spinner.indeterminateTintList = android.content.res.ColorStateList.valueOf(Color.WHITE)
        root.addView(spinner, FrameLayout.LayoutParams(dp(56), dp(56), Gravity.CENTER))
        buildControls()
        toast = text("", 15f, bold).apply {
            setPadding(dp(18), dp(10), dp(18), dp(10)); background = round(0xDD000000.toInt(), 24 * d); alpha = 0f
        }
        root.addView(toast, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER_HORIZONTAL or Gravity.TOP).apply { topMargin = dp(96) })
        setContentView(root)
        // Pas le cadre vert d'Android autour de la sélection : elle se voit déjà
        if (Build.VERSION.SDK_INT >= 26) (listOf<View>(bar) + rows.flatten()).forEach { it.defaultFocusHighlightEnabled = false }
        current = this
        startPlayer()
        showControls(play)
    }

    /** Téléphone : un appui montre les commandes, deux appuis avancent ou reculent. */
    private fun touchLayer() = View(this).apply {
        val g = GestureDetector(this@LecteurActivity, object : GestureDetector.SimpleOnGestureListener() {
            override fun onDown(e: MotionEvent) = true
            override fun onSingleTapConfirmed(e: MotionEvent): Boolean {
                if (controls.visibility == View.VISIBLE) hideControls() else showControls(null)
                return true
            }
            override fun onDoubleTap(e: MotionEvent): Boolean {
                when {
                    e.x < width * .38f -> seekBy(-step)
                    e.x > width * .62f -> seekBy(step)
                    else -> toggle()
                }
                return true
            }
        })
        @Suppress("ClickableViewAccessibility")
        setOnTouchListener { _, e -> g.onTouchEvent(e) }
    }

    private fun buildControls() {
        controls = FrameLayout(this)
        controls.background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
            intArrayOf(0xCC000000.toInt(), 0x33000000, 0x00000000, 0x55000000, 0xE6000000.toInt()))
        // Haut : titre à gauche, qualité à droite
        val top = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        val names = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        names.addView(text(intent.getStringExtra("title") ?: "", 24f, heavy).apply { maxLines = 1; ellipsize = TextUtils.TruncateAt.END })
        val sub = intent.getStringExtra("subtitle") ?: ""
        if (sub.isNotEmpty()) names.addView(text(sub, 14f, regular, 0xB3FFFFFF.toInt()).apply { maxLines = 1; ellipsize = TextUtils.TruncateAt.END; setPadding(0, dp(6), 0, 0) })
        top.addView(names, LinearLayout.LayoutParams(0, -2, 1f))
        quality = text("", 12f, heavy).apply {
            setPadding(dp(10), dp(6), dp(10), dp(6)); visibility = View.GONE; letterSpacing = .04f
            background = GradientDrawable().apply { setColor(0x1FFFFFFF); cornerRadius = 6 * d; setStroke(dp(1), 0x66FFFFFF) }
        }
        top.addView(quality)
        controls.addView(top, FrameLayout.LayoutParams(-1, -2, Gravity.TOP).apply { setMargins(dp(40), dp(26), dp(40), 0) })
        // Centre : reculer, lecture / pause, avancer
        val mid = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        val back = round(icon("back"), 40f, false) { seekBy(-step) }
        play = round(icon("pause"), 64f, true) { toggle() }
        val fwd = round(icon("forward"), 40f, false) { seekBy(step) }
        mid.addView(back)
        mid.addView(play, LinearLayout.LayoutParams(-2, -2).apply { setMargins(dp(40), 0, dp(40), 0) })
        mid.addView(fwd)
        controls.addView(mid, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
        // Bas : barre de progression, puis options
        val bottom = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val line = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
        left = text("00:00", 14f, regular).apply { fontFeatureSettings = "tnum" }
        right = text("--:--", 14f, regular, 0xB3FFFFFF.toInt()).apply { gravity = Gravity.END; fontFeatureSettings = "tnum" }
        bar = SeekLine(this)
        line.addView(left, LinearLayout.LayoutParams(dp(64), -2))
        line.addView(bar, LinearLayout.LayoutParams(0, dp(36), 1f))
        line.addView(right, LinearLayout.LayoutParams(dp(72), -2))
        bottom.addView(line, LinearLayout.LayoutParams(-1, -2))
        val chips = LinearLayout(this).apply { gravity = Gravity.CENTER }
        val list = mutableListOf<View>()
        fun add(v: LinearLayout) { chips.addView(v, LinearLayout.LayoutParams(-2, -2).apply { setMargins(dp(3), 0, dp(3), 0) }); list.add(v) }
        add(chip("subs", "Audio & sous-titres") { openTracks() })
        fitChip = chip("fit", FITS[0].first) { openFit() }; add(fitChip)
        speedChip = chip("speed", "Vitesse") { openSpeed() }; add(speedChip)
        if (intent.getBooleanExtra("hasNext", false)) add(chip("next", "Épisode suivant") { next = true; end(false, null) })
        bottom.addView(chips, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) })
        controls.addView(bottom, FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM).apply { setMargins(dp(40), 0, dp(40), dp(24)) })
        buildBox()
        root.addView(controls, FrameLayout.LayoutParams(-1, -1))
        rows = listOf(listOf(back, play, fwd), listOf(bar), list)
    }

    private fun round(glyph: String, size: Float, big: Boolean, onTap: () -> Unit) = text(glyph, size, icons).apply {
        val p = dp(if (big) 14 else 10)
        setPadding(p, p, p, p); gravity = Gravity.CENTER; isFocusable = true
        fun paint(on: Boolean) {
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(if (on) Color.WHITE else if (big) 0x29FFFFFF else 0) }
            setTextColor(if (on) Color.BLACK else Color.WHITE)
        }
        paint(false)
        setOnFocusChangeListener { _, on -> paint(on) }
        setOnClickListener { onTap(); hideSoon() }
    }

    private fun chip(glyph: String, label: String, onTap: () -> Unit) = LinearLayout(this).apply {
        gravity = Gravity.CENTER_VERTICAL; isFocusable = true
        setPadding(dp(14), dp(9), dp(14), dp(9))
        val i = text(icon(glyph), 18f, icons)
        val t = text(label, 13f, bold)
        addView(i); addView(t, LinearLayout.LayoutParams(-2, -2).apply { marginStart = dp(7) })
        fun paint(on: Boolean) {
            background = round(if (on) Color.WHITE else 0x14FFFFFF, 20 * d)
            for (x in listOf(i, t)) x.setTextColor(if (on) Color.BLACK else Color.WHITE)
        }
        paint(false)
        setOnFocusChangeListener { _, on -> paint(on) }
        setOnClickListener { onTap() }
    }

    private fun LinearLayout.label(t: String) { (getChildAt(1) as TextView).text = t }

    /** Barre de progression : la même que celle d'UTOPIA (tampon, position, pastille), au doigt aussi. */
    inner class SeekLine(c: Context) : View(c) {
        private val p = Paint(Paint.ANTI_ALIAS_FLAG)
        var pos = 0f
        var buf = 0f
        init {
            isFocusable = true
            setOnFocusChangeListener { _, _ -> invalidate() }
            setOnClickListener { if (seekTarget != null) commitSeek() else toggle() } // OK valide l'endroit visé
        }

        override fun onDraw(c: Canvas) {
            val h = (if (isFocused) 6 else 4) * d / 2
            val y = height / 2f
            fun line(to: Float, color: Int) { p.color = color; c.drawRoundRect(0f, y - h, width * to, y + h, h, h, p) }
            line(1f, 0x3DFFFFFF); line(buf, 0x61FFFFFF); line(pos, accent)
            p.color = if (isFocused) Color.WHITE else accent
            c.drawCircle(width * pos, y, (if (isFocused) 9 else 6) * d, p)
        }

        @Suppress("ClickableViewAccessibility")
        override fun onTouchEvent(e: MotionEvent): Boolean {
            val dur = player?.duration ?: 0L
            if (dur <= 0) return false
            seekTarget = (dur * (e.x / width).coerceIn(0f, 1f)).toLong()
            refresh(); hideSoon(); showBox(seekTarget!!)
            if (e.actionMasked == MotionEvent.ACTION_UP) commitSeek()
            return true
        }
    }

    // ---------- Lecture

    private fun startPlayer() {
        val http = DefaultHttpDataSource.Factory().setUserAgent(intent.getStringExtra("ua"))
            .setAllowCrossProtocolRedirects(true).setConnectTimeoutMs(20000).setReadTimeoutMs(20000)
        val p = ExoPlayer.Builder(this, DefaultRenderersFactory(this).setEnableDecoderFallback(true))
            .setMediaSourceFactory(DefaultMediaSourceFactory(http)).build()
        player = p
        val subs = intent.getStringExtra("subs") ?: ""
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
            .setPreferredAudioLanguage((intent.getStringExtra("audio") ?: "").ifEmpty { "fr" })
            .setPreferredTextLanguage(subs.ifEmpty { null })
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, subs.isEmpty()).build()
        p.addListener(object : Player.Listener {
            override fun onRenderedFirstFrame() { seen = true; showQuality() }
            override fun onPlayerError(e: PlaybackException) = end(false, e.errorCodeName)
            override fun onIsPlayingChanged(on: Boolean) {
                play.text = icon(if (p.playWhenReady) "pause" else "play")
                hideSoon()
            }
            override fun onPlaybackStateChanged(s: Int) {
                spinner.visibility = if (s == Player.STATE_BUFFERING) View.VISIBLE else View.GONE
                play.visibility = if (s == Player.STATE_BUFFERING) View.INVISIBLE else View.VISIBLE
                if (s == Player.STATE_READY && controls.visibility == View.VISIBLE && currentFocus == null) play.requestFocus()
                if (s == Player.STATE_ENDED) end(true, null)
                if (s == Player.STATE_READY) main.postDelayed({ if (!seen && !done && p.isPlaying) end(false, "aucune image") }, 12000)
            }
            override fun onTracksChanged(t: Tracks) { frenchOfFrance(t); showQuality() }
        })
        view.player = p
        p.setMediaItem(MediaItem.fromUri(intent.getStringExtra("url")!!), intent.getLongExtra("start", 0L))
        p.prepare()
        p.play()
        main.post(tick)
    }

    private val tick = object : Runnable {
        override fun run() {
            if (done) return
            if (controls.visibility == View.VISIBLE) refresh()
            main.postDelayed(this, 500)
        }
    }

    private fun clock(ms: Long): String {
        val s = (ms / 1000).coerceAtLeast(0)
        return if (s >= 3600) String.format(Locale.US, "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) else String.format(Locale.US, "%02d:%02d", s / 60, s % 60)
    }

    private fun refresh() {
        val p = player ?: return
        val dur = p.duration
        val at = seekTarget ?: p.currentPosition
        left.text = clock(at)
        right.text = if (dur > 0) "-" + clock(dur - at) else "--:--"
        bar.pos = if (dur > 0) (at.toFloat() / dur).coerceIn(0f, 1f) else 0f
        bar.buf = if (dur > 0) (p.bufferedPosition.toFloat() / dur).coerceIn(0f, 1f) else 0f
        bar.invalidate()
    }

    private fun toggle() {
        val p = player ?: return
        if (p.playWhenReady) p.pause() else p.play()
        play.text = icon(if (p.playWhenReady) "pause" else "play")
        showControls(play)
    }

    /** Les appuis se cumulent : une seule demande au serveur, quand on a fini d'appuyer. */
    private fun seekBy(delta: Long) {
        val p = player ?: return
        val dur = p.duration
        if (dur <= 0) return
        seekTarget = ((seekTarget ?: p.currentPosition) + delta).coerceIn(0L, (dur - 2000).coerceAtLeast(0L))
        refresh()
        showBox(seekTarget!!)
        // Un petit saut part vite ; quand on cherche un endroit, on laisse le temps de voir l'image
        presses++
        main.removeCallbacks(commit)
        waiting = true
        main.postDelayed(commit, if (presses > 2) 5000 else 600)
        hideSoon()
    }

    private var presses = 0
    private var waiting = false
    private val commit = Runnable { commitSeek() }
    private fun commitSeek() {
        main.removeCallbacks(commit)
        presses = 0
        val to = seekTarget ?: return
        ask?.invoke(-1)
        player?.seekTo(to)
        seekTarget = null
        main.removeCallbacks(hideBox)
        main.postDelayed(hideBox, 900)
    }

    /** Plusieurs pistes françaises : la version de France avant la québécoise, et une piste que l'appareil sait lire. */
    private fun frenchOfFrance(t: Tracks) {
        if (audioChosen) return
        val p = player ?: return
        if (t.groups.none { it.type == C.TRACK_TYPE_AUDIO }) return
        audioChosen = true
        val french = t.groups.filter { it.type == C.TRACK_TYPE_AUDIO && it.isSupported && it.getTrackFormat(0).language?.startsWith("fr") == true }
        if (french.size < 2) return
        val quebec = Regex("vfq|qu[eé]b|canad|fr-ca", RegexOption.IGNORE_CASE)
        val best = french.firstOrNull { val f = it.getTrackFormat(0); !quebec.containsMatchIn("${f.label} ${f.language}") } ?: return
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
            .setOverrideForType(TrackSelectionOverride(best.mediaTrackGroup, 0)).build()
    }

    // ---------- Qualité réelle

    private fun hdr(f: Format): String = when {
        f.sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION -> "Dolby Vision"
        f.colorInfo?.colorTransfer == C.COLOR_TRANSFER_ST2084 -> "HDR10"
        f.colorInfo?.colorTransfer == C.COLOR_TRANSFER_HLG -> "HLG"
        else -> ""
    }

    /** Taille réelle de l'image envoyée à la TV (l'interface, elle, est souvent dessinée en Full HD). */
    private fun screen(): Pair<Int, Int> {
        @Suppress("DEPRECATION")
        val s = windowManager.defaultDisplay
        val m = s.mode
        return Pair(maxOf(m.physicalWidth, m.physicalHeight), minOf(m.physicalWidth, m.physicalHeight))
    }

    private var modeAsked = false
    private fun showQuality() {
        val f = player?.videoFormat ?: return
        if (f.width <= 0) return
        val size = when { f.width >= 3200 -> "4K"; f.width >= 1800 -> "FULL HD"; f.width >= 1200 -> "HD"; else -> "SD" }
        quality.text = listOf(size, hdr(f).uppercase()).filter { it.isNotEmpty() }.joinToString("  ·  ")
        quality.visibility = View.VISIBLE
        // Film 4K et sortie réglée plus bas alors que la TV sait faire : on demande la 4K, même fréquence
        if (modeAsked || f.width < 3200 || screen().first >= 3200) return
        modeAsked = true
        @Suppress("DEPRECATION")
        val s = windowManager.defaultDisplay
        val best = s.supportedModes.filter { maxOf(it.physicalWidth, it.physicalHeight) >= 3200 }
            .minByOrNull { Math.abs(it.refreshRate - s.mode.refreshRate) } ?: return
        window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
    }

    private fun qualityText(): String {
        val f = player?.videoFormat ?: return ""
        val (w, h) = screen()
        val codec = when (f.sampleMimeType) {
            MimeTypes.VIDEO_H265 -> "HEVC"; MimeTypes.VIDEO_H264 -> "H.264"; MimeTypes.VIDEO_AV1 -> "AV1"
            MimeTypes.VIDEO_DOLBY_VISION -> "Dolby Vision"; else -> f.sampleMimeType?.substringAfter('/') ?: ""
        }
        val file = listOf("${f.width} × ${f.height}", codec, hdr(f)).filter { it.isNotEmpty() }.distinct().joinToString(" · ")
        val verdict = if (f.width >= 3200) (if (w >= 3200) "" else "\nL'écran n'est pas en 4K : image réduite") else ""
        return "Fichier : $file\nÉcran : $w × $h$verdict"
    }

    // ---------- Panneaux d'options, à droite comme dans UTOPIA

    private data class Opt(val label: String, val sub: String, val on: Boolean, val run: () -> Unit)

    private fun openPanel(title: String, subtitle: String, sections: List<Pair<String, List<Opt>>>) {
        closePanel(false)
        panelFrom = currentFocus
        main.removeCallbacks(hide)
        val veil = FrameLayout(this)
        veil.setBackgroundColor(0x8C000000.toInt())
        veil.setOnClickListener { closePanel() }
        val side = ScrollView(this).apply { setBackgroundColor(intent.getIntExtra("sheet", 0xF7111118.toInt())); isFocusable = false; isVerticalScrollBarEnabled = false; isClickable = true }
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(20), dp(26), dp(20), dp(26)) }
        side.addView(col)
        col.addView(text(title, 22f, heavy).apply { setPadding(dp(8), 0, 0, 0) })
        if (subtitle.isNotEmpty()) col.addView(text(subtitle, 13f, regular, 0x99FFFFFF.toInt()).apply { setPadding(dp(8), dp(8), 0, 0); setLineSpacing(dp(4).toFloat(), 1f) })
        val list = mutableListOf<View>()
        var first: View? = null
        for ((name, opts) in sections) {
            col.addView(text(name.uppercase(), 11.5f, heavy, 0x99FFFFFF.toInt()).apply { letterSpacing = .12f; setPadding(dp(8), dp(22), 0, dp(8)) })
            for (o in opts) {
                val row = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL; isFocusable = true; if (Build.VERSION.SDK_INT >= 26) defaultFocusHighlightEnabled = false; setPadding(dp(14), dp(11), dp(14), dp(11)) }
                val names = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
                val l = text(o.label, 15f, if (o.on) heavy else bold)
                names.addView(l)
                val s = if (o.sub.isEmpty()) null else text(o.sub, 12f, regular).apply { setPadding(0, dp(4), 0, 0) }
                if (s != null) names.addView(s)
                val check = text(if (o.on) icon("check") else "", 20f, icons)
                row.addView(names, LinearLayout.LayoutParams(0, -2, 1f)); row.addView(check)
                fun paint(f: Boolean) {
                    row.background = round(if (f) Color.WHITE else if (o.on) 0x1FFFFFFF else 0, 12 * d)
                    l.setTextColor(if (f) Color.BLACK else Color.WHITE)
                    s?.setTextColor(if (f) 0xAA000000.toInt() else 0x99FFFFFF.toInt())
                    check.setTextColor(if (f) Color.BLACK else accent)
                }
                paint(false)
                row.setOnFocusChangeListener { _, f -> paint(f) }
                row.setOnClickListener { closePanel(); o.run() }
                col.addView(row, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(4) })
                list.add(row)
                if (o.on && first == null) first = row
            }
        }
        val w = minOf(dp(400), resources.displayMetrics.widthPixels)
        veil.addView(side, FrameLayout.LayoutParams(w, -1, Gravity.END))
        root.addView(veil, FrameLayout.LayoutParams(-1, -1))
        panel = veil
        panelRows = list
        side.translationX = w.toFloat()
        side.animate().translationX(0f).setDuration(200).start()
        side.post { (first ?: list.firstOrNull())?.requestFocus() }
    }

    private fun closePanel(back: Boolean = true) {
        val v = panel ?: return
        panel = null
        panelRows = listOf()
        root.removeView(v)
        if (back) showControls(panelFrom)
    }

    private fun language(code: String?): String {
        if (code.isNullOrEmpty() || code == "und") return "Langue inconnue"
        return Locale(code.substringBefore('-')).getDisplayLanguage(Locale.FRENCH).replaceFirstChar { it.uppercase() }
    }

    private fun openTracks() {
        val p = player ?: return
        val audio = mutableListOf<Opt>()
        val subs = mutableListOf<Opt>()
        val off = p.trackSelectionParameters.disabledTrackTypes.contains(C.TRACK_TYPE_TEXT)
        subs.add(Opt("Aucun", "", off || p.currentTracks.groups.none { it.type == C.TRACK_TYPE_TEXT && it.isSelected }) {
            p.trackSelectionParameters = p.trackSelectionParameters.buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true).build()
        })
        for (g in p.currentTracks.groups) {
            val f = g.getTrackFormat(0)
            val label = language(f.language) + (if (f.label.isNullOrBlank()) "" else " · ${f.label}")
            val pick = {
                p.trackSelectionParameters = p.trackSelectionParameters.buildUpon().setTrackTypeDisabled(g.type, false)
                    .setOverrideForType(TrackSelectionOverride(g.mediaTrackGroup, 0)).build()
            }
            if (g.type == C.TRACK_TYPE_AUDIO) {
                val ch = when (f.channelCount) { 1 -> "Mono"; 2 -> "Stéréo"; 6 -> "5.1"; 8 -> "7.1"; else -> "" }
                audio.add(Opt(label, listOf(ch, if (g.isSupported) "" else "non lisible sur cet appareil").filter { it.isNotEmpty() }.joinToString(" · "), g.isSelected, pick))
            } else if (g.type == C.TRACK_TYPE_TEXT) subs.add(Opt(label, "", g.isSelected && !off, pick))
        }
        openPanel("Audio et sous-titres", "", listOf("Audio" to audio, "Sous-titres" to subs))
    }

    private fun openFit() = openPanel("Image", qualityText(), listOf("Format" to FITS.mapIndexed { i, f ->
        Opt(f.first, f.second, i == fit) {
            fit = i
            view.resizeMode = intArrayOf(AspectRatioFrameLayout.RESIZE_MODE_FIT, AspectRatioFrameLayout.RESIZE_MODE_ZOOM, AspectRatioFrameLayout.RESIZE_MODE_FILL)[i]
            fitChip.label(f.first)
            flash(f.first)
        }
    }))

    private fun openSpeed() {
        val p = player ?: return
        val cur = p.playbackParameters.speed
        openPanel("Vitesse", "", listOf("Lecture" to listOf(.5f, .75f, 1f, 1.25f, 1.5f, 2f).map { v ->
            val name = if (v == 1f) "Normale" else (if (v % 1f == 0f) v.toInt().toString() else v.toString()) + "x"
            Opt(name, "", v == cur) { p.setPlaybackSpeed(v); speedChip.label(if (v == 1f) "Vitesse" else name) }
        }))
    }

    private fun flash(t: String) {
        toast.text = t
        toast.animate().cancel()
        toast.alpha = 1f
        toast.animate().alpha(0f).setStartDelay(1200).setDuration(300).start()
    }

    // ---------- Commandes : apparition, télécommande

    private val hide = Runnable { if (player?.isPlaying == true && panel == null) hideControls() }
    private fun hideSoon() {
        main.removeCallbacks(hide)
        main.postDelayed(hide, 6000) // comme le lecteur UTOPIA sur TV
    }

    private fun showControls(focus: View?) {
        if (controls.visibility != View.VISIBLE) { controls.alpha = 0f; controls.visibility = View.VISIBLE }
        controls.animate().alpha(1f).setDuration(180).setListener(null).start()
        view.subtitleView?.setBottomPaddingFraction(.26f)
        refresh()
        focus?.requestFocus()
        hideSoon()
    }

    private fun hideControls() {
        main.removeCallbacks(hide)
        view.subtitleView?.setBottomPaddingFraction(.08f)
        controls.animate().cancel()
        controls.visibility = View.INVISIBLE
        currentFocus?.clearFocus()
    }

    override fun dispatchKeyEvent(e: KeyEvent): Boolean {
        val k = e.keyCode
        val arrows = k == KeyEvent.KEYCODE_DPAD_LEFT || k == KeyEvent.KEYCODE_DPAD_RIGHT || k == KeyEvent.KEYCODE_DPAD_UP || k == KeyEvent.KEYCODE_DPAD_DOWN
        val ok = k == KeyEvent.KEYCODE_DPAD_CENTER || k == KeyEvent.KEYCODE_ENTER || k == KeyEvent.KEYCODE_NUMPAD_ENTER || k == KeyEvent.KEYCODE_BUTTON_A
        if (k == KeyEvent.KEYCODE_BACK) {
            // Un panneau ouvert se ferme ; sinon Retour quitte toujours, dès le premier appui
            if (e.action == KeyEvent.ACTION_UP) { if (panel != null) closePanel() else end(false, null) }
            return true
        }
        val media = when (k) {
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_SPACE, KeyEvent.KEYCODE_MEDIA_PLAY, KeyEvent.KEYCODE_MEDIA_PAUSE,
            KeyEvent.KEYCODE_MEDIA_FAST_FORWARD, KeyEvent.KEYCODE_MEDIA_REWIND -> true
            KeyEvent.KEYCODE_MEDIA_NEXT -> intent.getBooleanExtra("hasNext", false)
            else -> false
        }
        if (!arrows && !ok && !media) return super.dispatchKeyEvent(e)
        if (e.action != KeyEvent.ACTION_DOWN) return true
        held = e.repeatCount
        if (held > 0 && (ok || k == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE || k == KeyEvent.KEYCODE_SPACE)) return true
        when (k) {
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_SPACE -> { toggle(); return true }
            KeyEvent.KEYCODE_MEDIA_PLAY -> { player?.play(); return true }
            KeyEvent.KEYCODE_MEDIA_PAUSE -> { player?.pause(); showControls(play); return true }
            KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> { showControls(bar); seekBy(30000); return true }
            KeyEvent.KEYCODE_MEDIA_REWIND -> { showControls(bar); seekBy(-30000); return true }
            KeyEvent.KEYCODE_MEDIA_NEXT -> { next = true; end(false, null); return true }
        }
        val at = currentFocus
        if (panel != null) {
            val i = panelRows.indexOf(at)
            when {
                ok -> at?.performClick()
                k == KeyEvent.KEYCODE_DPAD_UP -> panelRows.getOrNull(if (i < 0) 0 else i - 1)?.requestFocus()
                k == KeyEvent.KEYCODE_DPAD_DOWN -> panelRows.getOrNull(i + 1)?.requestFocus()
                k == KeyEvent.KEYCODE_DPAD_LEFT -> closePanel()
            }
            return true
        }
        val sign = if (k == KeyEvent.KEYCODE_DPAD_LEFT) -1 else 1
        if (controls.visibility != View.VISIBLE) {
            when {
                ok -> toggle()
                k == KeyEvent.KEYCODE_DPAD_LEFT || k == KeyEvent.KEYCODE_DPAD_RIGHT -> { showControls(bar); seekBy(sign * step) }
                else -> showControls(play)
            }
            return true
        }
        hideSoon()
        val r = rows.indexOfFirst { it.contains(at) }
        if (r < 0) { play.requestFocus(); return true }
        val c = rows[r].indexOf(at)
        when {
            ok -> at?.performClick()
            k == KeyEvent.KEYCODE_DPAD_UP || k == KeyEvent.KEYCODE_DPAD_DOWN -> {
                val to = rows.getOrNull(r + (if (k == KeyEvent.KEYCODE_DPAD_UP) -1 else 1)) ?: return true
                (if (to.contains(play)) play else to[0]).requestFocus()
            }
            // Touche maintenue sur la barre : de plus en plus vite, comme dans UTOPIA
            at === bar -> seekBy(sign * (if (held > 12) maxOf(60000L, step) else if (held > 4) maxOf(30000L, step) else step))
            else -> rows[r].getOrNull(c + sign)?.requestFocus()
        }
        return true
    }

    /** Commandes envoyées par le téléphone. */
    fun remote(what: String, v: Long): Map<String, Any>? {
        val p = player ?: return null
        when (what) {
            "toggle" -> toggle()
            "seek" -> { p.seekTo(v); showControls(bar) }
            "stop" -> end(false, null)
        }
        return mapOf("pos" to p.currentPosition, "dur" to p.duration.coerceAtLeast(0L), "playing" to p.playWhenReady, "loading" to (p.playbackState == Player.STATE_BUFFERING))
    }

    // ---------- Fermeture

    private fun end(ended: Boolean, error: String?) {
        if (done) return
        done = true
        val p = player
        setResult(RESULT_OK, Intent().putExtra("pos", seekTarget ?: p?.currentPosition ?: 0L)
            .putExtra("dur", (p?.duration ?: 0L).coerceAtLeast(0L)).putExtra("ended", ended).putExtra("next", next)
            .putExtra("seen", seen).putExtra("error", error))
        finish()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() = end(false, null)

    override fun onPause() {
        super.onPause()
        player?.pause()
    }

    override fun onDestroy() {
        done = true
        main.removeCallbacksAndMessages(null)
        if (current === this) current = null
        view.player = null
        player?.release()
        player = null
        super.onDestroy()
    }

    // ---------- Aperçu de l'endroit visé (les images viennent de lib/player/thumbs.dart)

    private lateinit var box: LinearLayout
    private lateinit var boxImage: ImageView
    private lateinit var boxTime: TextView

    private fun buildBox() {
        box = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER_HORIZONTAL; visibility = View.INVISIBLE }
        boxImage = ImageView(this).apply {
            background = GradientDrawable().apply { setColor(0xFF15151C.toInt()); cornerRadius = 10 * d; setStroke(dp(2), Color.WHITE) }
            setPadding(dp(2), dp(2), dp(2), dp(2)); scaleType = ImageView.ScaleType.CENTER_CROP; clipToOutline = true
        }
        boxTime = text("", 15f, heavy).apply { gravity = Gravity.CENTER; setPadding(0, dp(6), 0, 0); fontFeatureSettings = "tnum" }
        box.addView(boxImage, LinearLayout.LayoutParams(dp(224), dp(126)))
        box.addView(boxTime)
        controls.addView(box, FrameLayout.LayoutParams(dp(224), -2, Gravity.BOTTOM or Gravity.START).apply { bottomMargin = dp(112) })
    }

    private fun showBox(at: Long) {
        val dur = player?.duration ?: return
        boxTime.text = clock(at)
        val x = dp(40) + dp(64) + bar.width * (at.toFloat() / dur) - dp(112)
        box.translationX = x.coerceIn(dp(40).toFloat(), (root.width - dp(264)).toFloat().coerceAtLeast(dp(40).toFloat()))
        play.alpha = .25f
        box.visibility = View.VISIBLE
        main.removeCallbacks(hideBox)
        ask?.invoke(at.toInt())
    }

    private val hideBox = Runnable { box.visibility = View.INVISIBLE; play.alpha = 1f }

    fun thumb(w: Int, h: Int, px: ByteArray) {
        if (done || w <= 0 || px.size < w * h * 4) return
        val c = IntArray(w * h)
        java.nio.ByteBuffer.wrap(px).order(java.nio.ByteOrder.LITTLE_ENDIAN).asIntBuffer().get(c)
        boxImage.setImageBitmap(android.graphics.Bitmap.createBitmap(c, w, h, android.graphics.Bitmap.Config.ARGB_8888))
        // L'image est là : encore un instant pour la voir, puis on y va
        if (waiting && seekTarget != null && presses > 2) {
            waiting = false
            main.removeCallbacks(commit)
            main.postDelayed(commit, 1300)
        }
    }

    companion object {
        /** Demande une image (en ms), ou -1 : on a fini d'avancer. Branché par MainActivity. */
        var ask: ((Int) -> Unit)? = null
        var current: LecteurActivity? = null
        private val FITS = listOf("Original" to "Image entière, bandes noires si besoin", "Remplir l'écran" to "Zoome pour supprimer les bandes noires", "Étirer" to "Déforme l'image pour remplir tout l'écran")
    }
}
