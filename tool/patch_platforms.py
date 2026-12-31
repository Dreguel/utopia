#!/usr/bin/env python3
"""Adapte les dossiers android/ et ios/ générés par `flutter create`.

- Android : Internet, flux http autorisés, Android TV / Fire TV (leanback, banner,
  pas d'écran tactile requis), nom UTOPIA, icône, signature fixe si une clé est fournie.
- iOS : flux http autorisés, nom UTOPIA, icône, lecture audio en arrière-plan.
"""
import json
import os
import re
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICON = os.path.join(ROOT, "assets", "icon.png")
BANNER = os.path.join(ROOT, "assets", "banner.png")
ALT_ICON = os.path.join(ROOT, "assets", "alt_icon.png")
ALT_BANNER = os.path.join(ROOT, "assets", "alt_banner.png")
# Lecteur natif d'Android (tool/LecteurActivity.kt)
MEDIA3 = [f"androidx.media3:media3-{x}:1.8.0" for x in ("exoplayer", "exoplayer-hls", "ui")]


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def write(p, s):
    with open(p, "w", encoding="utf-8") as f:
        f.write(s)


def patch_android():
    if not os.path.isdir(os.path.join(ROOT, "android")):
        return
    main = os.path.join(ROOT, "android", "app", "src", "main")
    manifest_p = os.path.join(main, "AndroidManifest.xml")
    m = read(manifest_p)

    perms = (
        '    <uses-permission android:name="android.permission.INTERNET"/>\n'
        '    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>\n'
        '    <uses-permission android:name="android.permission.WAKE_LOCK"/>\n'
        '    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>\n'
        '    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>\n'
        '    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>\n'
        '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n'
        '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>\n'
        '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC"/>\n'
        '    <uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE"/>\n'
        '    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>\n'
        '    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>\n'
        '    <uses-feature android:name="android.software.leanback" android:required="false"/>\n'
        '    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>\n'
    )
    if "android.permission.INTERNET" not in m:
        m = re.sub(r"(<manifest[^>]*>\s*\n)", lambda x: x.group(1) + perms, m, count=1)

    def app_attrs(match):
        tag = match.group(0)
        tag = re.sub(r'android:label="[^"]*"', 'android:label="UTOPIA"', tag)
        for attr in ('android:usesCleartextTraffic="true"', 'android:banner="@drawable/banner"'):
            name = attr.split("=")[0]
            if name not in tag:
                tag = tag.replace("<application", "<application\n        " + attr, 1)
        return tag

    m = re.sub(r"<application[^>]*>", app_attrs, m, count=1, flags=re.S)

    # Bannière aussi sur l'activité principale : certains lanceurs (Fire TV) lisent celle-ci
    # plutôt que celle de l'alias qui l'ouvre
    def act_attrs(match):
        tag = match.group(0)
        if "android:banner" not in tag:
            tag = tag.replace("<activity", '<activity\n            android:banner="@drawable/banner"', 1)
        if "supportsPictureInPicture" not in tag:
            tag = tag.replace("<activity", '<activity\n            android:supportsPictureInPicture="true"', 1)
        return tag

    m = re.sub(r'<activity\s[^>]*android:name="\.MainActivity"[^>]*>', act_attrs, m, count=1, flags=re.S)

    # Deux « portes d'entrée » (activity-alias) pour pouvoir changer l'icône depuis les Réglages
    if "LauncherDefault" not in m:
        # On retire l'intent-filter MAIN/LAUNCHER de MainActivity…
        m = re.sub(
            r"\s*<intent-filter>\s*<action android:name=\"android.intent.action.MAIN\"\s*/>.*?</intent-filter>",
            "",
            m,
            count=1,
            flags=re.S,
        )
        def alias(name, icon, banner, enabled):
            return (
                f'        <activity-alias\n'
                f'            android:name=".{name}"\n'
                f'            android:targetActivity=".MainActivity"\n'
                f'            android:enabled="{enabled}"\n'
                f'            android:exported="true"\n'
                f'            android:label="UTOPIA"\n'
                f'            android:icon="@mipmap/{icon}"\n'
                f'            android:roundIcon="@mipmap/{icon}"\n'
                f'            android:banner="@drawable/{banner}">\n'
                f'            <intent-filter>\n'
                f'                <action android:name="android.intent.action.MAIN"/>\n'
                f'                <category android:name="android.intent.category.LAUNCHER"/>\n'
                f'                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>\n'
                f'            </intent-filter>\n'
                f'        </activity-alias>\n'
            )
        aliases = alias("LauncherDefault", "ic_launcher", "banner", "true") + alias(
            "LauncherAlt", "ic_launcher_alt", "banner_alt", "false"
        )
        # …et on ajoute les alias juste après </activity> (le premier = MainActivity)
        m = m.replace("</activity>", "</activity>\n" + aliases, 1)
    if "androidx.core.content.FileProvider" not in m:
        m = m.replace(
            "</application>",
            '        <provider\n'
            '            android:name="androidx.core.content.FileProvider"\n'
            '            android:authorities="${applicationId}.updates"\n'
            '            android:exported="false"\n'
            '            android:grantUriPermissions="true">\n'
            '            <meta-data\n'
            '                android:name="android.support.FILE_PROVIDER_PATHS"\n'
            '                android:resource="@xml/update_paths"/>\n'
            '        </provider>\n'
            "    </application>",
            1,
        )
    if 'android:largeHeap' not in m:
        m = m.replace("<application", '<application\n        android:largeHeap="true"', 1)
    if ".LecteurActivity" not in m:
        m = m.replace("</application>", '''        <activity
            android:name=".LecteurActivity"
            android:exported="false"
            android:theme="@android:style/Theme.Black.NoTitleBar.Fullscreen"
            android:screenOrientation="sensorLandscape"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|screenLayout|uiMode|navigation"/>
    </application>''', 1)
    if ".TelechargeService" not in m:
        m = m.replace("</application>", '        <service android:name=".TelechargeService" android:exported="false" android:foregroundServiceType="dataSync"/>\n    </application>', 1)
    if ".RappelReceiver" not in m:
        m = m.replace("</application>", '        <receiver android:name=".RappelReceiver" android:exported="false"/>\n    </application>', 1)
    if "android.speech.action.RECOGNIZE_SPEECH" not in m:
        # Android 11 et plus : sans cela, l'appli ne voit pas la reconnaissance vocale
        q = '<intent><action android:name="android.speech.action.RECOGNIZE_SPEECH"/></intent>'
        m = m.replace("<queries>", "<queries>\n        " + q, 1) if "<queries>" in m else m.replace("</manifest>", "    <queries>" + q + "</queries>\n</manifest>", 1)
    # Le lecteur gère lui-même l'orientation ; on évite que l'activité redémarre
    write(manifest_p, m)
    print("AndroidManifest.xml OK")

    patch_android_splash(main)

    xml_dir = os.path.join(main, "res", "xml")
    os.makedirs(xml_dir, exist_ok=True)
    write(os.path.join(xml_dir, "update_paths.xml"),
          '<?xml version="1.0" encoding="utf-8"?>\n<paths>\n    <cache-path name="updates" path="."/>\n</paths>\n')

    # Bannières Android TV
    drawable = os.path.join(main, "res", "drawable")
    os.makedirs(drawable, exist_ok=True)
    # Une bannière par densité (Fire TV / Android TV prennent la plus nette, sinon ils affichent
    # l'icône carrée au milieu d'une tuile grise)
    banner_sizes = {"": (320, 180), "-mdpi": (160, 90), "-hdpi": (240, 135), "-xhdpi": (320, 180),
                    "-xxhdpi": (480, 270), "-xxxhdpi": (640, 360)}
    for suffix, size in banner_sizes.items():
        d = os.path.join(main, "res", "drawable" + suffix)
        os.makedirs(d, exist_ok=True)
        Image.open(BANNER).convert("RGB").resize(size, Image.LANCZOS).save(os.path.join(d, "banner.png"))
        Image.open(ALT_BANNER).convert("RGB").resize(size, Image.LANCZOS).save(os.path.join(d, "banner_alt.png"))

    # Icônes (normale + alternative)
    sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for src_path, name in ((ICON, "ic_launcher"), (ALT_ICON, "ic_launcher_alt")):
        src = Image.open(src_path).convert("RGBA")
        for dens, px in sizes.items():
            d = os.path.join(main, "res", f"mipmap-{dens}")
            os.makedirs(d, exist_ok=True)
            src.resize((px, px), Image.LANCZOS).save(os.path.join(d, f"{name}.png"))
    # Pas d'icône adaptative du modèle Flutter qui écraserait la nôtre
    for d in ("mipmap-anydpi-v26", "mipmap-anydpi"):
        path = os.path.join(main, "res", d)
        if os.path.isdir(path):
            for f in os.listdir(path):
                if f.startswith("ic_launcher"):
                    os.remove(os.path.join(path, f))
    print("Icônes Android OK")
    patch_main_activity()

    app_kts = os.path.join(ROOT, "android", "app", "build.gradle.kts")
    app_groovy = os.path.join(ROOT, "android", "app", "build.gradle")
    if os.path.exists(app_kts):
        g = read(app_kts)
        if "androidx.core:core" not in g:
            write(app_kts, g + '\ndependencies {\n    implementation("androidx.core:core:1.13.1")\n' + "".join(f'    implementation("{x}")\n' for x in MEDIA3) + '}\n')
    elif os.path.exists(app_groovy):
        g = read(app_groovy)
        if "androidx.core:core" not in g:
            write(app_groovy, g + "\ndependencies {\n    implementation 'androidx.core:core:1.13.1'\n" + "".join(f"    implementation '{x}'\n" for x in MEDIA3) + "}\n")

    # Toutes les TV et tous les téléphones ont un processeur ARM : sans les moteurs x86, l'APK perd 38 Mo
    app = app_kts if os.path.exists(app_kts) else app_groovy
    g = read(app)
    if "lib/x86_64" not in g:
        items = '("lib/x86_64/**", "lib/x86/**")'
        items = "setOf" + items if app.endswith(".kts") else items.replace("(", "[").replace(")", "]")
        write(app, g + "\nandroid {\n    packaging {\n        jniLibs {\n            excludes += " + items + "\n        }\n    }\n}\n")

    # Certains modules (ex. bonsoir 5) visent une vieille version d'Android :
    # on force une compileSdk récente pour tous les modules Android.
    fixes = os.path.join(ROOT, "android", "onde-fixes.gradle")
    write(fixes, """subprojects { p ->
    p.plugins.withId("com.android.library") {
        p.androidComponents.finalizeDsl { ext ->
            if (ext.compileSdk == null || ext.compileSdk < 36) {
                ext.compileSdk = 36
            }
        }
    }
    // L'analyse « lint » d'Android plante sur certains plugins (webview) : inutile pour nous
    p.plugins.withId("com.android.application") {
        p.android.lint.checkReleaseBuilds = false
        p.android.lint.abortOnError = false
    }
    p.tasks.configureEach { t ->
        if (t.name.startsWith("lintVital")) t.enabled = false
    }
}
""")
    root_kts = os.path.join(ROOT, "android", "build.gradle.kts")
    root_groovy = os.path.join(ROOT, "android", "build.gradle")
    root = root_kts if os.path.exists(root_kts) else root_groovy
    if os.path.exists(root):
        r = read(root)
        if "onde-fixes.gradle" not in r:
            line = 'apply(from = "onde-fixes.gradle")\n' if root.endswith(".kts") else "apply from: 'onde-fixes.gradle'\n"
            idx = r.find("subprojects {")
            r = r[:idx] + line + "\n" + r[idx:] if idx >= 0 else r + "\n" + line
            write(root, r)
        print("compileSdk forcée pour les modules OK")

    # Signature : seulement si une clé est fournie par les secrets GitHub
    # (ONDE_KEYSTORE_PATH / ONDE_KEYSTORE_PASSWORD). Sinon, clé de debug.
    if not os.environ.get("ONDE_KEYSTORE_PATH"):
        print("Pas de clé de signature fournie : signature debug")
        return
    app_dir = os.path.join(ROOT, "android", "app")
    kts = os.path.join(app_dir, "build.gradle.kts")
    groovy = os.path.join(app_dir, "build.gradle")
    if os.path.exists(kts):
        g = read(kts)
        block = (
            "    signingConfigs {\n"
            '        create("release") {\n'
            '            storeFile = file(System.getenv("ONDE_KEYSTORE_PATH"))\n'
            '            storePassword = System.getenv("ONDE_KEYSTORE_PASSWORD")\n'
            '            keyAlias = System.getenv("ONDE_KEY_ALIAS") ?: "onde"\n'
            '            keyPassword = System.getenv("ONDE_KEYSTORE_PASSWORD")\n'
            "        }\n"
            "    }\n"
        )
        if 'create("release")' not in g:
            g = re.sub(r"(android\s*\{\s*\n)", lambda x: x.group(1) + block, g, count=1)
        g = g.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = signingConfigs.getByName("release")')
        write(kts, g)
    elif os.path.exists(groovy):
        g = read(groovy)
        block = (
            "    signingConfigs {\n"
            "        release {\n"
            "            storeFile file(System.getenv('ONDE_KEYSTORE_PATH'))\n"
            "            storePassword System.getenv('ONDE_KEYSTORE_PASSWORD')\n"
            "            keyAlias System.getenv('ONDE_KEY_ALIAS') ?: 'onde'\n"
            "            keyPassword System.getenv('ONDE_KEYSTORE_PASSWORD')\n"
            "        }\n"
            "    }\n"
        )
        if "signingConfigs {" not in g:
            g = re.sub(r"(android\s*\{\s*\n)", lambda x: x.group(1) + block, g, count=1)
        g = g.replace("signingConfig signingConfigs.debug", "signingConfig signingConfigs.release")
        write(groovy, g)
    print("Signature Android OK")


MAIN_ACTIVITY = """package com.dreguel.onde

import android.app.PendingIntent
import android.app.UiModeManager
import android.content.ComponentName
import android.content.Context
import android.content.res.Configuration
import android.net.wifi.WifiManager
import androidx.core.content.FileProvider
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Rappel d'un programme : la notification s'affiche même si l'appli est fermée. */
class RappelReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
        if (Build.VERSION.SDK_INT >= 26) nm.createNotificationChannel(
            android.app.NotificationChannel("rappels", "Rappels", android.app.NotificationManager.IMPORTANCE_HIGH))
        val open = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(c, "rappels") else android.app.Notification.Builder(c)
        try {
            nm.notify(i.getIntExtra("id", 0), b.setSmallIcon(android.R.drawable.ic_media_play).setContentTitle(i.getStringExtra("title"))
                .setContentText(i.getStringExtra("body")).setContentIntent(open).setAutoCancel(true).build())
        } catch (e: Exception) {
        }
    }

    companion object {
        fun intent(c: Context, id: Int, title: String?, body: String?): PendingIntent = PendingIntent.getBroadcast(c, id,
            Intent(c, RappelReceiver::class.java).putExtra("id", id).putExtra("title", title).putExtra("body", body),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
}

/**
 * Le transfert des téléchargements, sans l'appli : le service continue la file même une fois l'appli fermée.
 * L'appli lui donne la file (« file ») et vient lire où il en est (« etat »). Un seul fichier à la fois.
 */
object Moteur {
    class Element(val cle: String, val fichier: String, val urls: List<String>, val titre: String)
    class Etat(var nom: String = "wait", var recu: Long = 0, var total: Long = 0, var vitesse: Double = 0.0, var pourquoi: String = "")

    private const val RESERVE = 300L * 1024 * 1024
    private var file = listOf<Element>()
    private val etats = HashMap<String, Etat>()
    private var ua = ""
    private var wifi = true
    @Volatile private var pause = false
    @Volatile private var sansWifi = false
    @Volatile private var conn: java.net.HttpURLConnection? = null
    @Volatile private var enCours: String? = null
    private var fil: Thread? = null
    private var lu = false

    fun dossier(c: Context) = File(c.noBackupFilesDir, "telechargements").apply { mkdirs() }
    // (à l'abri dans l'appli, hors sauvegardes : les adresses contiennent le compte)
    private fun memoire(c: Context) = File(dossier(c), "file.json")

    private fun range(c: Context) {
        try {
            val j = org.json.JSONObject().put("ua", ua).put("wifi", wifi)
            j.put("file", org.json.JSONArray(file.map { org.json.JSONObject().put("cle", it.cle).put("fichier", it.fichier).put("titre", it.titre).put("urls", org.json.JSONArray(it.urls)) }))
            j.put("etats", org.json.JSONObject().apply { for ((k, e) in etats) put(k, org.json.JSONObject().put("nom", if (e.nom == "run") "wait" else e.nom).put("total", e.total).put("pourquoi", e.pourquoi)) })
            val t = File(dossier(c), "file.tmp")
            t.writeText(j.toString())
            t.renameTo(memoire(c))
        } catch (e: Exception) {
        }
    }

    @Synchronized private fun relit(c: Context) {
        if (lu) return
        lu = true
        try {
            val f = memoire(c)
            if (!f.exists()) return
            val j = org.json.JSONObject(f.readText())
            ua = j.optString("ua")
            wifi = j.optBoolean("wifi", true)
            val l = j.getJSONArray("file")
            file = (0 until l.length()).map { l.getJSONObject(it) }.map { x ->
                val u = x.getJSONArray("urls")
                Element(x.getString("cle"), x.getString("fichier"), (0 until u.length()).map { u.getString(it) }, x.getString("titre"))
            }
            val s = j.getJSONObject("etats")
            for (k in s.keys()) s.getJSONObject(k).let { etats[k] = Etat(it.getString("nom"), 0, it.optLong("total"), 0.0, it.optString("pourquoi")) }
        } catch (e: Exception) {
        }
    }

    /** La file voulue par l'appli. Ce qui est déjà en cours et toujours voulu n'est pas interrompu. */
    fun recoit(c: Context, l: List<Map<String, Any?>>, agent: String, enWifi: Boolean, enPause: Boolean): Boolean {
        relit(c)
        val coupe: Boolean
        val travail: Boolean
        synchronized(this) {
            val avant = file.map { it.cle }.toSet()
            ua = agent
            wifi = enWifi
            file = l.map { Element(it["cle"] as String, File(it["fichier"] as String).name, (it["urls"] as List<*>).map { u -> "$u" }, it["titre"] as String) }
            val voulus = file.map { it.cle }.toSet()
            etats.keys.retainAll(voulus)
            for (x in file) if (x.cle !in avant || x.cle !in etats) etats[x.cle] = Etat(total = (l.first { it["cle"] == x.cle }["total"] as? Number)?.toLong() ?: 0)
            pause = enPause
            coupe = enCours != null && (enPause || enCours !in voulus)
            travail = reste() != null
            range(c)
        }
        if (coupe) coupe()
        val tourne = TelechargeService.actif && synchronized(this) { fil?.isAlive == true }
        if (travail && !tourne && !enPause) TelechargeService.ouvre(c)
        return coupe
    }

    /** L'appli vient d'être fermée : plus aucune vidéo n'est regardée. */
    fun appliFermee() { pause = false }

    fun etat(c: Context): Map<String, Any?> {
        relit(c)
        val d = dossier(c)
        return synchronized(this) {
            mapOf("sansWifi" to sansWifi, "etats" to file.associate { x ->
                val e = etats[x.cle] ?: Etat()
                x.cle to mapOf("nom" to e.nom, "recu" to (if (e.nom == "run") e.recu else File(d, x.fichier).length()), "total" to e.total, "vitesse" to e.vitesse, "pourquoi" to e.pourquoi)
            })
        }
    }

    @Synchronized private fun reste(): Element? = file.firstOrNull { etats[it.cle]?.nom.let { n -> n == "wait" || n == "run" } }
    private fun voulu(x: Element) = !pause && TelechargeService.actif && synchronized(this) { file.any { it.cle == x.cle } }
    private fun coupe() { val k = conn; Thread { try { k?.disconnect() } catch (e: Exception) {} }.start() }

    fun surWifi(c: Context): Boolean = !(c.getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager).isActiveNetworkMetered

    /** Tourne dans le service tant qu'il y a du travail. */
    fun lance(s: TelechargeService) {
        relit(s)
        synchronized(this) {
            if (fil?.isAlive == true) return
            fil = Thread {
                try { boucle(s) } catch (e: Exception) { }
                synchronized(this) { fil = null }
                s.fini()
            }.apply { start() }
        }
    }

    fun arrete() = coupe()

    /** Reste-t-il du travail faisable ? Alors on repart. */
    fun encore(s: TelechargeService): Boolean {
        if (reste() == null || wifi && !surWifi(s)) return false
        lance(s)
        return true
    }

    private fun boucle(s: TelechargeService) {
        var attente = 0L
        while (TelechargeService.actif) {
            val x = reste() ?: break
            val non = wifi && !surWifi(s)
            sansWifi = non && !pause
            if (pause || non) {
                if (attente == 0L) attente = System.currentTimeMillis()
                // Une heure sans Wi-Fi : on rend la main, ça reprendra à la prochaine ouverture de l'appli
                if (!pause && System.currentTimeMillis() - attente > 3600_000L) break
                s.montre(x.titre, if (pause) "En pause pendant ta vidéo" else "Attend le Wi-Fi", -1)
                Thread.sleep(1000)
                continue
            }
            attente = 0
            val e = synchronized(this) { etats[x.cle]?.also { it.nom = "run" } } ?: continue
            enCours = x.cle
            val pourquoi = try { telecharge(s, x, e) } catch (t: Exception) { "Une erreur est survenue" }
            enCours = null
            synchronized(this) {
                e.vitesse = 0.0
                if (pourquoi == null) e.nom = "done" else if (pourquoi.isNotEmpty()) { e.nom = "error"; e.pourquoi = pourquoi } else e.nom = "wait"
                range(s)
            }
            // (le serveur met un instant à libérer la connexion)
            Thread.sleep(1200)
        }
        sansWifi = false
    }

    /** Null : fichier complet. Vide : interrompu, à reprendre. Sinon la raison de l'échec. */
    private fun telecharge(s: TelechargeService, x: Element, e: Etat): String? {
        val f = File(dossier(s), x.fichier)
        if (x.urls.isEmpty()) return "Pas de compte ouvert"
        var rates = 0
        var tour = 0
        var dernier = ""
        while (voulu(x)) {
            if (rates > 0) {
                if (rates > 7) return dernier
                val fin = System.currentTimeMillis() + 3000L * minOf(rates, 4)
                while (voulu(x) && System.currentTimeMillis() < fin) Thread.sleep(100)
                if (!voulu(x) || wifi && !surWifi(s)) return ""
            }
            val avant = f.length()
            val r = tire(s, x, e, x.urls[tour % x.urls.size], f)
            if (r == null) return null
            if (!voulu(x) || r.isEmpty()) return ""
            if (r == "place") return "Plus assez de place sur le téléphone"
            dernier = r
            if (f.length() > avant + 256 * 1024) rates = 1 else { rates++; tour++ }
        }
        return ""
    }

    private fun ouvre(url: String, de: Long): java.net.HttpURLConnection {
        var u = java.net.URL(url)
        for (i in 0..6) {
            val k = u.openConnection() as java.net.HttpURLConnection
            conn = k
            k.instanceFollowRedirects = false // (Java refuse de passer de http à https tout seul)
            k.connectTimeout = 15000
            k.readTimeout = 30000
            if (ua.isNotEmpty()) k.setRequestProperty("User-Agent", ua)
            k.setRequestProperty("Accept-Encoding", "identity")
            if (de > 0) k.setRequestProperty("Range", "bytes=$de-")
            val code = k.responseCode
            val ou = k.getHeaderField("Location")
            if (code !in listOf(301, 302, 303, 307, 308) || ou == null) return k
            k.disconnect()
            u = java.net.URL(u, ou)
        }
        throw java.io.IOException("trop de détours")
    }

    private fun tire(s: TelechargeService, x: Element, e: Etat, url: String, f: File): String? {
        var k: java.net.HttpURLConnection? = null
        try {
            var recu = f.length()
            e.recu = recu
            k = ouvre(url, recu)
            val code = k.responseCode
            if (code == 416 && e.total > 0 && recu == e.total) return null
            if (code != 200 && code != 206) return if (code == 404) "Cette vidéo n’est plus disponible" else "Le serveur a refusé ($code)"
            val type = (k.contentType ?: "").lowercase()
            if (type.startsWith("text/") || "json" in type || "mpegurl" in type) return "Le serveur n’a pas envoyé la vidéo"
            val suite = code == 206
            if (!suite) recu = 0 // il ne sait pas reprendre : on recommence le fichier
            val long = k.getHeaderField("Content-Length")?.toLongOrNull() ?: -1
            val total = k.getHeaderField("Content-Range")?.substringAfterLast('/')?.toLongOrNull()?.takeIf { suite } ?: if (long > 0) long + recu else 0
            if (total > 0) e.total = total
            val besoin = RESERVE + (if (e.total > 0) e.total - recu else 0L)
            if (f.parentFile!!.usableSpace < besoin) return "place"
            java.io.FileOutputStream(f, suite).use { out ->
                val b = ByteArray(128 * 1024)
                var vu = System.currentTimeMillis()
                var marque = recu
                var pc = -2
                var reseau = vu
                k.inputStream.use { flux ->
                    while (true) {
                        val n = flux.read(b)
                        if (n < 0) break
                        out.write(b, 0, n)
                        recu += n
                        e.recu = recu
                        val t = System.currentTimeMillis()
                        if (t - vu >= 700) {
                            val v = (recu - marque) * 1000.0 / (t - vu)
                            e.vitesse = if (e.vitesse == 0.0) v else e.vitesse * .7 + v * .3
                            marque = recu
                            vu = t
                            val p = if (e.total > 0) (recu * 100 / e.total).toInt() else -1
                            if (p != pc) { pc = p; s.montre(x.titre, if (p >= 0) "Téléchargement · $p %" else "Téléchargement en cours", p) }
                            if (t - reseau > 4000) { reseau = t; if (wifi && !surWifi(s)) return "" }
                        }
                        if (!voulu(x)) return ""
                    }
                }
            }
            if (e.total > 0 && recu < e.total) return "La connexion s’est coupée"
            if (recu < 64 * 1024) return "Le serveur n’a pas envoyé la vidéo"
            e.total = recu
            return null
        } catch (t: java.net.SocketTimeoutException) {
            return "Le serveur ne répond plus"
        } catch (t: java.io.IOException) {
            return if ("ENOSPC" in "${t.message}") "place" else "Pas de connexion au serveur"
        } finally {
            conn = null
            try { k?.disconnect() } catch (t: Exception) {}
        }
    }
}

class TelechargeService : android.app.Service() {
    private var veille: android.os.PowerManager.WakeLock? = null
    private var ondes: WifiManager.WifiLock? = null

    override fun onBind(i: Intent?): android.os.IBinder? = null

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        val n = notif(this, "UTOPIA", "Téléchargement", -1)
        try {
            if (Build.VERSION.SDK_INT >= 29) startForeground(NUM, n, android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            else startForeground(NUM, n)
        } catch (e: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        actif = true
        try {
            if (veille == null) veille = (getSystemService(Context.POWER_SERVICE) as android.os.PowerManager)
                .newWakeLock(android.os.PowerManager.PARTIAL_WAKE_LOCK, "utopia:telechargement").apply { setReferenceCounted(false); acquire(6 * 3600_000L) }
            @Suppress("DEPRECATION")
            if (ondes == null) ondes = (applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager)
                .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "utopia:telechargement").apply { setReferenceCounted(false); acquire() }
        } catch (e: Exception) {
        }
        Moteur.lance(this)
        return START_STICKY // arrêté par Android faute de mémoire : relancé, il relit sa file
    }

    fun montre(titre: String, texte: String, pc: Int) {
        if (!actif) return
        try { (getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager).notify(NUM, notif(this, titre, texte, pc)) } catch (e: Exception) {}
    }

    /** Plus rien à faire (ou presque : la file a pu se remplir à l'instant). */
    fun fini() = android.os.Handler(android.os.Looper.getMainLooper()).post { if (actif && !Moteur.encore(this)) stopSelf() }

    // Android 15 : durée limitée. On s'arrête proprement, le fichier reprendra à la prochaine ouverture.
    override fun onTimeout(startId: Int, type: Int) = stopSelf()

    // Appli fermée depuis les applis récentes : le téléchargement, lui, continue
    override fun onTaskRemoved(i: Intent?) = Moteur.appliFermee()

    override fun onDestroy() {
        actif = false
        Moteur.arrete()
        try { veille?.release(); ondes?.release() } catch (e: Exception) {}
        super.onDestroy()
    }

    companion object {
        const val NUM = 7301
        @Volatile var actif = false

        fun notif(c: Context, title: String, texte: String, percent: Int): android.app.Notification {
            val nm = c.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            if (Build.VERSION.SDK_INT >= 26) nm.createNotificationChannel(
                android.app.NotificationChannel("telechargements", "Téléchargements", android.app.NotificationManager.IMPORTANCE_LOW))
            val open = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            @Suppress("DEPRECATION")
            val b = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(c, "telechargements") else android.app.Notification.Builder(c)
            return b.setSmallIcon(android.R.drawable.stat_sys_download).setContentTitle(title).setContentText(texte)
                .setProgress(100, maxOf(percent, 0), percent < 0).setOngoing(true).setOnlyAlertOnce(true).setContentIntent(open).build()
        }

        fun ouvre(c: Context) {
            val i = Intent(c, TelechargeService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(i) else c.startService(i)
            } catch (e: Exception) {
                // appli déjà en arrière-plan : Android refuse, ça partira à la prochaine ouverture
            }
        }
    }
}

class MainActivity : FlutterActivity() {
    private var pendingPick: MethodChannel.Result? = null
    private var lecteur: MethodChannel.Result? = null
    private var voix: MethodChannel.Result? = null
    private var pipVoulu = false
    private var canalUtopia: MethodChannel? = null

    // ---------- Mini-fenêtre (téléphones) ----------
    private fun ouvrePip(): Boolean {
        if (Build.VERSION.SDK_INT < 26 || isTv() || !packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) return false
        return try {
            enterPictureInPictureMode(android.app.PictureInPictureParams.Builder().setAspectRatio(android.util.Rational(16, 9)).build())
        } catch (e: Exception) { false }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (pipVoulu) ouvrePip()
    }

    override fun onPictureInPictureModeChanged(on: Boolean, c: Configuration) {
        super.onPictureInPictureModeChanged(on, c)
        canalUtopia?.invokeMethod("pip", on)
    }

    // ---------- Télécommande du téléphone ----------
    private fun touche(k: String) {
        val a: android.app.Activity = LecteurActivity.current ?: this
        val son = getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
        val E = android.view.KeyEvent.KEYCODE_ENTER
        val code = when (k) {
            "haut" -> android.view.KeyEvent.KEYCODE_DPAD_UP
            "bas" -> android.view.KeyEvent.KEYCODE_DPAD_DOWN
            "gauche" -> android.view.KeyEvent.KEYCODE_DPAD_LEFT
            "droite" -> android.view.KeyEvent.KEYCODE_DPAD_RIGHT
            "ok" -> android.view.KeyEvent.KEYCODE_DPAD_CENTER
            "menu" -> android.view.KeyEvent.KEYCODE_MENU
            "lecture" -> android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
            "son+" -> return son.adjustStreamVolume(android.media.AudioManager.STREAM_MUSIC, android.media.AudioManager.ADJUST_RAISE, android.media.AudioManager.FLAG_SHOW_UI)
            "son-" -> return son.adjustStreamVolume(android.media.AudioManager.STREAM_MUSIC, android.media.AudioManager.ADJUST_LOWER, android.media.AudioManager.FLAG_SHOW_UI)
            "retour" -> { @Suppress("DEPRECATION") a.onBackPressed(); return }
            else -> E
        }
        if (code == E) return
        val t = android.os.SystemClock.uptimeMillis()
        for (sens in intArrayOf(android.view.KeyEvent.ACTION_DOWN, android.view.KeyEvent.ACTION_UP))
            a.dispatchKeyEvent(android.view.KeyEvent(t, t, sens, code, 0, 0, android.view.KeyCharacterMap.VIRTUAL_KEYBOARD, 0, android.view.KeyEvent.FLAG_FROM_SYSTEM, android.view.InputDevice.SOURCE_KEYBOARD))
    }

    private fun intentVoix() = Intent(android.speech.RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
        .putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE_MODEL, android.speech.RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        .putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE, "fr-FR")
        .putExtra(android.speech.RecognizerIntent.EXTRA_PROMPT, "Dis un film, une série, une chaîne…")

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        // TV : UTOPIA a son propre clavier. Celui de la TV (ou d'un autre launcher) s'ouvrait par-dessus,
        // et la télécommande bougeait alors l'écran caché derrière.
        if (isTv()) window.addFlags(android.view.WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM)
        // Android dessine un cadre vert autour de toute l'image à la télécommande : l'appli a le sien
        if (Build.VERSION.SDK_INT >= 26) {
            fun plain(v: android.view.View) {
                v.defaultFocusHighlightEnabled = false
                if (v is android.view.ViewGroup) for (i in 0 until v.childCount) plain(v.getChildAt(i))
            }
            val root = window.decorView
            root.viewTreeObserver.addOnGlobalFocusChangeListener { _, v -> if (v != null) plain(v) }
            root.post { plain(root) }
            root.postDelayed({ plain(root) }, 1500)
        }
        // Téléphones / tablettes : fréquence d'affichage la plus haute (90 / 120 Hz) à la même résolution.
        // Pas sur TV : changer de mode ferait clignoter l'écran (HDMI).
        if (!isTv() && Build.VERSION.SDK_INT >= 23) {
            try {
                @Suppress("DEPRECATION")
                val d = windowManager.defaultDisplay
                val cur = d.mode
                val best = d.supportedModes
                    .filter { it.physicalWidth == cur.physicalWidth && it.physicalHeight == cur.physicalHeight }
                    .maxByOrNull { it.refreshRate }
                if (best != null && best.refreshRate > cur.refreshRate) {
                    val p = window.attributes
                    p.preferredDisplayModeId = best.modeId
                    window.attributes = p
                }
            } catch (e: Exception) {
            }
        }
    }

    // ---------- Sauvegarde (Téléchargements/UTOPIA, garde le fichier après désinstallation) ----------
    private fun ownBackup(name: String): Uri? {
        if (Build.VERSION.SDK_INT < 29) return null
        val coll = android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI
        contentResolver.query(
            coll, arrayOf(android.provider.MediaStore.MediaColumns._ID),
            "${android.provider.MediaStore.MediaColumns.DISPLAY_NAME}=?", arrayOf(name), null
        )?.use { c -> if (c.moveToFirst()) return android.content.ContentUris.withAppendedId(coll, c.getLong(0)) }
        return null
    }

    private fun legacyFile(name: String): File {
        val dir = File(android.os.Environment.getExternalStoragePublicDirectory(android.os.Environment.DIRECTORY_DOWNLOADS), "UTOPIA")
        dir.mkdirs()
        return File(dir, name)
    }

    private fun hasLegacyAccess(): Boolean =
        checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED

    private fun askLegacyAccess() {
        requestPermissions(arrayOf(
            android.Manifest.permission.WRITE_EXTERNAL_STORAGE,
            android.Manifest.permission.READ_EXTERNAL_STORAGE), 4343)
    }

    private fun writeBackup(name: String, content: String): String {
        if (Build.VERSION.SDK_INT >= 29) {
            val uri = ownBackup(name) ?: contentResolver.insert(
                android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                android.content.ContentValues().apply {
                    put(android.provider.MediaStore.MediaColumns.DISPLAY_NAME, name)
                    put(android.provider.MediaStore.MediaColumns.MIME_TYPE, "application/json")
                    put(android.provider.MediaStore.MediaColumns.RELATIVE_PATH, android.os.Environment.DIRECTORY_DOWNLOADS + "/UTOPIA")
                }) ?: throw Exception("impossible de créer le fichier")
            contentResolver.openOutputStream(uri, "wt")!!.use { it.write(content.toByteArray()) }
        } else {
            if (!hasLegacyAccess()) {
                askLegacyAccess()
                throw Exception("autorise l'accès au stockage puis réessaie")
            }
            legacyFile(name).writeText(content)
        }
        return "Téléchargements/UTOPIA"
    }

    private fun readBackup(name: String): String? {
        if (Build.VERSION.SDK_INT >= 29) {
            val uri = ownBackup(name) ?: return null
            return contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
        }
        if (!hasLegacyAccess()) {
            askLegacyAccess()
            return null
        }
        val f = legacyFile(name)
        return if (f.exists()) f.readText() else null
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 4243) {
            val r = lecteur
            lecteur = null
            r?.success(if (data == null) null else mapOf(
                "pos" to data.getLongExtra("pos", 0L), "dur" to data.getLongExtra("dur", 0L), "ended" to data.getBooleanExtra("ended", false), "next" to data.getBooleanExtra("next", false),
                "seen" to data.getBooleanExtra("seen", false), "error" to data.getStringExtra("error")))
            return
        }
        if (requestCode == 4245) {
            val r = voix
            voix = null
            r?.success(data?.getStringArrayListExtra(android.speech.RecognizerIntent.EXTRA_RESULTS)?.firstOrNull() ?: "")
            return
        }
        if (requestCode != 4242) return
        val r = pendingPick
        pendingPick = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            r?.success(null)
            return
        }
        try {
            r?.success(contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() })
        } catch (e: Exception) {
            r?.success(null)
        }
    }
    private var intro: android.media.MediaPlayer? = null

    private fun stopIntro() {
        intro?.release()
        intro = null
    }

    /** Répond dès que le son avance vraiment : l'animation part exactement avec lui. */
    private fun whenHeard(result: MethodChannel.Result, tries: Int) {
        val at = try { intro?.currentPosition ?: -1 } catch (e: Exception) { -1 }
        if (at != 0 || tries <= 0) return result.success(at)
        android.os.Handler(mainLooper).postDelayed({ whenHeard(result, tries - 1) }, 10)
    }

    /** Intro passée : le son s'efface en 0,3 s au lieu d'être coupé net. */
    private fun fadeIntro(v: Float) {
        val p = intro ?: return
        if (v <= 0f) return stopIntro()
        try { p.setVolume(v, v) } catch (e: Exception) { return stopIntro() }
        android.os.Handler(mainLooper).postDelayed({ if (intro === p) fadeIntro(v - 0.1f) }, 30)
    }

    // ---- Voix et bruitages : compresseur posé sur la session audio du lecteur
    private var voiceSession = 0
    private var voiceFx: android.media.audiofx.AudioEffect? = null

    /** Règle le compresseur et répond la session à donner au lecteur (-1 : impossible ici). */
    private fun voice(mode: Int): Int {
        try { voiceFx?.release() } catch (e: Exception) {}
        voiceFx = null
        if (mode == 0) return -1
        if (voiceSession == 0) voiceSession = (getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager).generateAudioSessionId()
        if (voiceSession <= 0) return -1
        voiceFx = try { compressor(mode) } catch (e: Throwable) { null } ?: try {
            // Avant Android 9 : amplificateur simple, qui retient de lui-même les sons déjà forts
            android.media.audiofx.LoudnessEnhancer(voiceSession).apply {
                setTargetGain(when (mode) { 2 -> 1200; 3 -> 500; else -> 800 })
                enabled = true
            }
        } catch (e: Throwable) { null }
        return if (voiceFx == null) -1 else voiceSession
    }

    // Réglages trouvés en mesurant une vraie voix faible suivie d'une explosion brutale.
    private fun compressor(mode: Int): android.media.audiofx.AudioEffect? {
        if (Build.VERSION.SDK_INT < 28) return null
        // Rapport, seuil (dB), gain (dB), retrait des basses (dB), plafond (dB), relâchement du plafond (ms)
        val m = when (mode) {
            2 -> floatArrayOf(6f, -40f, 14f, 12f, -25f, 200f) // nuit
            3 -> floatArrayOf(2f, -36f, 9f, 4f, -13f, 120f) // léger
            else -> floatArrayOf(3f, -38f, 14f, 6f, -20f, 160f) // voix claires
        }
        val ratio = m[0]; val floor = m[1]; val gain = m[2]
        // Par bande : fréquence haute, attaque, relâchement (ms), rapport, seuil, silence (dB), gain, égaliseur
        val bands = arrayOf(
            floatArrayOf(120f, 2f, 160f, ratio * 2, floor, -62f, gain - m[3], -1f), // explosions
            floatArrayOf(300f, 2f, 160f, ratio * 1.5f, floor, -62f, gain - m[3] / 2, -1f),
            floatArrayOf(3400f, 3f, 140f, ratio, floor - 2, -62f, gain, 1f), // voix
            floatArrayOf(7000f, 3f, 120f, ratio, floor - 6, -66f, gain, 2.5f), // consonnes : ce qui se comprend
            floatArrayOf(20000f, 3f, 120f, ratio * 1.3f, floor - 6, -66f, gain - 3, 0f)
        )
        val cfg = android.media.audiofx.DynamicsProcessing.Config.Builder(
            android.media.audiofx.DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
            2, true, bands.size, true, bands.size, false, 0, true).build()
        for ((i, b) in bands.withIndex()) {
            cfg.setPreEqBandAllChannelsTo(i, android.media.audiofx.DynamicsProcessing.EqBand(true, b[0], b[7]))
            cfg.setMbcBandAllChannelsTo(i,
                android.media.audiofx.DynamicsProcessing.MbcBand(true, b[0], b[1], b[2], b[3], b[4], 8f, b[5], 1.6f, 0f, b[6]))
        }
        cfg.setLimiterAllChannelsTo(
            android.media.audiofx.DynamicsProcessing.Limiter(true, true, 0, 1f, m[5], 10f, m[4], 0f))
        return android.media.audiofx.DynamicsProcessing(0, voiceSession, cfg).apply { enabled = true }
    }

    // ---- Intro des TV : une vraie vidéo, lue par la puce vidéo (la puce graphique est trop lente)
    private var introBox: android.widget.FrameLayout? = null
    private var introVideo: android.media.MediaPlayer? = null
    private var introAnswer: MethodChannel.Result? = null

    private fun answerIntro(ok: Boolean) {
        introAnswer?.success(ok)
        introAnswer = null
    }

    private fun closeIntroVideo(ok: Boolean) {
        answerIntro(ok)
        try { introVideo?.release() } catch (e: Exception) {}
        introVideo = null
        // Oublié avant d'être retiré : le retrait détruit la surface, qui rappelle cette fonction
        val box = introBox
        introBox = null
        (box?.parent as? android.view.ViewGroup)?.removeView(box)
    }

    /** Montre ou efface l'image sans arrêter la lecture. */
    private fun showIntroBox(box: android.widget.FrameLayout, on: Boolean) {
        val size = if (on) -1 else 1
        if (box.layoutParams?.width == size) return
        box.setBackgroundColor(if (on) 0xFF08080E.toInt() else 0)
        box.layoutParams = box.layoutParams.apply { width = size; height = size }
    }

    private fun playIntroVideo(name: String, sound: Boolean, endMs: Int, gap: IntRange?, result: MethodChannel.Result) {
        closeIntroVideo(false)
        introAnswer = result
        val main = android.os.Handler(mainLooper)
        val box = android.widget.FrameLayout(this)
        introBox = box
        box.setBackgroundColor(0xFF08080E.toInt())
        val screen = android.view.SurfaceView(this)
        screen.setZOrderMediaOverlay(true) // devant l'affichage de l'appli
        box.addView(screen, android.widget.FrameLayout.LayoutParams(-1, -1))
        screen.holder.addCallback(object : android.view.SurfaceHolder.Callback {
            override fun surfaceCreated(h: android.view.SurfaceHolder) {
                if (introBox !== box || introVideo != null) return
                try {
                    val key = io.flutter.FlutterInjector.instance().flutterLoader().getLookupKeyForAsset("assets/intro_$name.mp4")
                    val fd = assets.openFd(key)
                    val p = android.media.MediaPlayer()
                    introVideo = p
                    p.setAudioAttributes(android.media.AudioAttributes.Builder()
                        .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                        .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MOVIE).build())
                    p.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length)
                    fd.close()
                    p.setDisplay(h)
                    if (!sound) p.setVolume(0f, 0f)
                    p.setOnErrorListener { _, _, _ -> closeIntroVideo(false); true }
                    p.setOnCompletionListener { closeIntroVideo(true) }
                    p.setOnPreparedListener {
                        it.setVideoScalingMode(android.media.MediaPlayer.VIDEO_SCALING_MODE_SCALE_TO_FIT_WITH_CROPPING)
                        it.start()
                    }
                    p.prepareAsync()
                } catch (e: Exception) {
                    closeIntroVideo(false)
                }
            }
            override fun surfaceChanged(h: android.view.SurfaceHolder, f: Int, w: Int, hh: Int) {}
            override fun surfaceDestroyed(h: android.view.SurfaceHolder) { if (introBox === box) closeIntroVideo(true) }
        })
        addContentView(box, android.view.ViewGroup.LayoutParams(-1, -1))
        val born = android.os.SystemClock.uptimeMillis()
        var step = 0
        main.post(object : Runnable {
            override fun run() {
                if (introBox !== box || introAnswer == null) return
                val at = try { introVideo?.currentPosition ?: 0 } catch (e: Exception) { 0 }
                if (at >= endMs) return hideIntroVideo()
                // Position irrégulière selon les appareils : on cache une fois, on remontre une fois
                if (gap != null) {
                    if (step == 0 && at >= gap.first) { step = 1; showIntroBox(box, false) }
                    if (step == 1 && at > gap.last) { step = 2; showIntroBox(box, true) }
                }
                // Rien au bout de 3 s : on n'attend pas
                if (at == 0 && android.os.SystemClock.uptimeMillis() - born > 3000) return closeIntroVideo(false)
                main.postDelayed(this, 16)
            }
        })
    }

    /** L'image est finie : on montre l'appli, l'écho du son se termine derrière. */
    private fun hideIntroVideo() {
        introBox?.let {
            it.setBackgroundColor(0)
            it.layoutParams = it.layoutParams.apply { width = 1; height = 1 }
        }
        answerIntro(true)
    }

    private fun fadeIntroVideo(v: Float) {
        val p = introVideo ?: return
        if (v <= 0f) return closeIntroVideo(true)
        try { p.setVolume(v, v) } catch (e: Exception) { return closeIntroVideo(true) }
        android.os.Handler(mainLooper).postDelayed({ if (introVideo === p) fadeIntroVideo(v - 0.1f) }, 30)
    }

    override fun onStop() {
        stopIntro()
        closeIntroVideo(true)
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val canal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "onde/update")
        canalUtopia = canal
        LecteurActivity.ask = { canal.invokeMethod("apercu", it) }
        canal.setMethodCallHandler { call, result ->
            when (call.method) {
                "cacheDir" -> result.success(cacheDir.absolutePath)
                "getIcon" -> result.success(isAltIcon())
                "isTv" -> result.success(isTv())
                "backupWrite" -> {
                    try {
                        result.success(writeBackup(call.argument<String>("name")!!, call.argument<String>("content")!!))
                    } catch (e: Exception) {
                        result.error("BACKUP", e.message, null)
                    }
                }
                "backupRead" -> {
                    try {
                        result.success(readBackup(call.argument<String>("name")!!))
                    } catch (e: Exception) {
                        result.success(null)
                    }
                }
                "backupPick" -> {
                    pendingPick = result
                    val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    try {
                        startActivityForResult(i, 4242)
                    } catch (e: Exception) {
                        pendingPick = null
                        result.success(null)
                    }
                }
                "lowEnd" -> {
                    val am = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                    val mi = android.app.ActivityManager.MemoryInfo()
                    am.getMemoryInfo(mi)
                    result.success(am.isLowRamDevice || mi.totalMem < 1_800_000_000L)
                }
                "voice" -> result.success(voice(call.argument<Int>("mode") ?: 0))
                "introSound" -> {
                    stopIntro()
                    try {
                        val key = io.flutter.FlutterInjector.instance().flutterLoader()
                            .getLookupKeyForAsset("assets/intro_" + call.argument<String>("name") + ".m4a")
                        val fd = assets.openFd(key)
                        intro = android.media.MediaPlayer().apply {
                            setAudioAttributes(android.media.AudioAttributes.Builder()
                                .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                            setDataSource(fd.fileDescriptor, fd.startOffset, fd.length)
                            setOnCompletionListener { stopIntro() }
                            prepare()
                            start()
                        }
                        fd.close()
                        whenHeard(result, 60)
                    } catch (e: Exception) {
                        stopIntro()
                        result.success(-1)
                    }
                }
                "introPosition" -> result.success(try { (introVideo ?: intro)?.currentPosition ?: -1 } catch (e: Exception) { -1 })
                "deviceName" -> result.success(
                    android.provider.Settings.Global.getString(contentResolver, "device_name")?.takeIf { it.isNotBlank() } ?: Build.MODEL)
                "lecteurCommande" -> result.success(
                    LecteurActivity.current?.remote(call.argument<String>("c")!!, call.argument<Number>("v")?.toLong() ?: 0L))
                "apercu" -> {
                    LecteurActivity.current?.thumb(call.argument<Int>("w")!!, call.argument<Int>("h")!!, call.argument<ByteArray>("px")!!)
                    result.success(null)
                }
                "lecteur" -> {
                    lecteur?.success(null)
                    lecteur = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(Intent(this, LecteurActivity::class.java).apply {
                        for ((k, v) in call.argument<Map<String, Any>>("look") ?: mapOf()) when (v) {
                            is Boolean -> putExtra(k, v)
                            is Number -> putExtra(k, v.toLong().toInt()) // couleurs : 0xFF… dépasse un entier signé
                            else -> putExtra(k, v.toString())
                        }
                    }
                        .putExtra("url", call.argument<String>("url")).putExtra("title", call.argument<String>("title"))
                        .putExtra("ua", call.argument<String>("ua"))
                        .putExtra("start", call.argument<Number>("start")?.toLong() ?: 0L), 4243)
                }
                "introVideo" -> playIntroVideo(
                    call.argument<String>("name")!!, call.argument<Boolean>("sound") == true, call.argument<Int>("end")!!,
                    call.argument<Int>("gapFrom")?.let { it until (call.argument<Int>("gapTo") ?: it) }, result)
                "stopIntro" -> {
                    fadeIntro(1f)
                    if (introVideo != null) {
                        hideIntroVideo()
                        fadeIntroVideo(1f)
                    } else if (introBox != null) closeIntroVideo(true)
                    result.success(true)
                }
                "touche" -> { touche(call.argument<String>("k") ?: ""); result.success(true) }
                "pipReady" -> { pipVoulu = call.argument<Boolean>("on") == true; result.success(true) }
                "pipNow" -> result.success(ouvrePip())
                "peutEcouter" -> result.success(intentVoix().resolveActivity(packageManager) != null)
                "ecoute" -> {
                    voix?.success("")
                    voix = result
                    try { startActivityForResult(intentVoix(), 4245) } catch (e: Exception) { voix = null; result.success("") }
                }
                "notifyAt" -> {
                    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED)
                        requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 4344)
                    val alarms = getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager
                    val id = call.argument<Int>("id") ?: 0
                    val at = (call.argument<Number>("at") ?: 0).toLong()
                    alarms.setAndAllowWhileIdle(android.app.AlarmManager.RTC_WAKEUP, at,
                        RappelReceiver.intent(this, id, call.argument<String>("title"), call.argument<String>("body")))
                    result.success(true)
                }
                "arriere" -> result.success(moveTaskToBack(true))
                "demandeNotif" -> {
                    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED)
                        requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 4344)
                    result.success(true)
                }
                // Téléchargements : la file voulue, et où elle en est
                "dlFile" -> result.success(Moteur.recoit(applicationContext, call.argument<List<Map<String, Any?>>>("file") ?: emptyList(),
                    call.argument<String>("ua") ?: "", call.argument<Boolean>("wifi") ?: true, call.argument<Boolean>("pause") ?: false))
                "dlEtat" -> result.success(Moteur.etat(applicationContext))
                "wifi" -> {
                    val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
                    result.success(!cm.isActiveNetworkMetered)
                }
                // Fréquences possibles de l'écran, à la même résolution (TV)
                "ecranModes" -> result.success(try {
                    @Suppress("DEPRECATION")
                    val d = windowManager.defaultDisplay
                    val cur = d.mode
                    mapOf("id" to cur.modeId, "modes" to d.supportedModes
                        .filter { it.physicalWidth == cur.physicalWidth && it.physicalHeight == cur.physicalHeight }
                        .map { mapOf("id" to it.modeId, "hz" to it.refreshRate.toDouble()) })
                } catch (e: Exception) { null })
                "ecran" -> result.success(try {
                    val p = window.attributes
                    p.preferredDisplayModeId = call.argument<Int>("id") ?: 0 // 0 : le réglage de la TV
                    window.attributes = p
                    true
                } catch (e: Exception) { false })
                "place" -> result.success(try { android.os.StatFs(filesDir.absolutePath).availableBytes } catch (e: Exception) { null })
                "notifyCancel" -> {
                    (getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager).cancel(RappelReceiver.intent(this, call.argument<Int>("id") ?: 0, null, null))
                    result.success(true)
                }
                "exit" -> {
                    result.success(true)
                    finishAndRemoveTask()
                    overridePendingTransition(0, 0)
                    // Laisse le temps d'écrire les réglages, puis ferme vraiment le processus
                    android.os.Handler(mainLooper).postDelayed({
                        android.os.Process.killProcess(android.os.Process.myPid())
                    }, 700)
                }
                "multicast" -> {
                    setMulticast(call.argument<Boolean>("on") == true)
                    result.success(true)
                }
                "canInstall" -> result.success(
                    if (Build.VERSION.SDK_INT >= 26) packageManager.canRequestPackageInstalls() else true)
                "openInstallSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "installIntent" -> {
                    val path = call.argument<String>("path")
                    try {
                        installWithIntent(File(path!!))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INSTALL", e.toString(), null)
                    }
                }
                "setIcon" -> {
                    try {
                        setAltIcon(call.argument<Boolean>("alt") == true)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ICON", e.message, null)
                    }
                }
                "install" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("ARG", "path manquant", null)
                    } else {
                        try {
                            installApk(File(path))
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private var multicastLock: WifiManager.MulticastLock? = null

    private fun isTv(): Boolean {
        val ui = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
        return ui.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
            packageManager.hasSystemFeature("amazon.hardware.fire_tv")
    }

    // Nécessaire pour trouver les TV DLNA sur le Wi-Fi
    private fun setMulticast(on: Boolean) {
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        if (on) {
            if (multicastLock == null) {
                multicastLock = wifi.createMulticastLock("utopia-cast").apply {
                    setReferenceCounted(false)
                    acquire()
                }
            }
        } else {
            multicastLock?.release()
            multicastLock = null
        }
    }

    // Installation « classique » : ouvre l'écran d'installation d'Android (marche aussi sur Fire TV)
    private fun installWithIntent(file: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    private fun alias(name: String) = ComponentName(this, "$packageName.$name")

    private fun isAltIcon(): Boolean =
        packageManager.getComponentEnabledSetting(alias("LauncherAlt")) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED

    private fun setAltIcon(alt: Boolean) {
        val on = PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        val off = PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        // On active d'abord la nouvelle porte d'entrée, puis on désactive l'ancienne
        packageManager.setComponentEnabledSetting(
            alias(if (alt) "LauncherAlt" else "LauncherDefault"), on, PackageManager.DONT_KILL_APP)
        packageManager.setComponentEnabledSetting(
            alias(if (alt) "LauncherDefault" else "LauncherAlt"), off, PackageManager.DONT_KILL_APP)
    }

    private fun installApk(file: File) {
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        val sessionId = installer.createSession(params)
        val session = installer.openSession(sessionId)
        try {
            file.inputStream().use { input ->
                session.openWrite("onde.apk", 0, file.length()).use { output ->
                    input.copyTo(output)
                    session.fsync(output)
                }
            }
            val intent = Intent(this, MainActivity::class.java).setAction(ACTION_STATUS)
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= 31) flags = flags or PendingIntent.FLAG_MUTABLE
            val pending = PendingIntent.getActivity(this, 0, intent, flags)
            session.commit(pending.intentSender)
        } finally {
            session.close()
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action != ACTION_STATUS) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            @Suppress("DEPRECATION")
            val confirm: Intent? = if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
            } else {
                intent.getParcelableExtra(Intent.EXTRA_INTENT)
            }
            if (confirm != null) {
                confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(confirm)
            }
        }
    }

    companion object {
        const val ACTION_STATUS = "com.dreguel.onde.INSTALL_STATUS"
    }
}
"""


def patch_android_splash(main):
    """Écran de lancement sombre avec le logo (fini le flash blanc)."""
    res = os.path.join(main, "res")
    for d in ("drawable", "drawable-v21", "values", "values-night", "values-v31", "values-night-v31"):
        os.makedirs(os.path.join(res, d), exist_ok=True)
    write(os.path.join(res, "values", "utopia_colors.xml"),
          '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="utopia_bg">#08080E</color>\n</resources>\n')
    icon = Image.open(ICON).convert("RGBA")
    icon.resize((160, 160), Image.LANCZOS).save(os.path.join(res, "drawable", "splash_logo.png"))
    icon.resize((288, 288), Image.LANCZOS).save(os.path.join(res, "drawable", "splash_icon.png"))
    layer = (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <item android:drawable="@color/utopia_bg"/>\n'
        '    <item><bitmap android:gravity="center" android:src="@drawable/splash_logo"/></item>\n'
        '</layer-list>\n'
    )
    for d in ("drawable", "drawable-v21"):
        write(os.path.join(res, d, "launch_background.xml"), layer)
    base = (
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        '    <style name="LaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">\n'
        '        <item name="android:windowBackground">@drawable/launch_background</item>\n'
        '{extra}'
        '    </style>\n'
        '    <style name="NormalTheme" parent="@android:style/Theme.Black.NoTitleBar">\n'
        '        <item name="android:windowBackground">@color/utopia_bg</item>\n'
        '    </style>\n</resources>\n'
    )
    for d in ("values", "values-night"):
        write(os.path.join(res, d, "styles.xml"), base.replace("{extra}", ""))
    splash12 = (
        '        <item name="android:windowSplashScreenBackground">@color/utopia_bg</item>\n'
        '        <item name="android:windowSplashScreenAnimatedIcon">@drawable/splash_icon</item>\n'
    )
    for d in ("values-v31", "values-night-v31"):
        write(os.path.join(res, d, "styles.xml"), base.replace("{extra}", splash12))
    print("Écran de lancement Android OK")


def patch_main_activity():
    base = os.path.join(ROOT, "android", "app", "src", "main")
    found = None
    for d, _, files in os.walk(base):
        for f in files:
            if f in ("MainActivity.kt", "MainActivity.java"):
                found = os.path.join(d, f)
    if found is None:
        sys.exit("MainActivity introuvable")
    if found.endswith(".java"):
        os.remove(found)
        found = found[:-5] + ".kt"
    write(found, MAIN_ACTIVITY)
    write(os.path.join(os.path.dirname(found), "LecteurActivity.kt"),
          re.search(r"^package .*$", MAIN_ACTIVITY, re.M)[0] + "\n\n" + read(os.path.join(ROOT, "tool", "LecteurActivity.kt")))
    print("MainActivity (installeur de mises à jour) OK :", os.path.relpath(found, ROOT))


def patch_ios():
    ios = os.path.join(ROOT, "ios")
    if not os.path.isdir(ios):
        return
    plist_p = os.path.join(ios, "Runner", "Info.plist")
    p = read(plist_p)
    extra = (
        "\t<key>NSAppTransportSecurity</key>\n\t<dict>\n\t\t<key>NSAllowsArbitraryLoads</key>\n\t\t<true/>\n"
        "\t\t<key>NSAllowsArbitraryLoadsForMedia</key>\n\t\t<true/>\n\t</dict>\n"
        "\t<key>UIBackgroundModes</key>\n\t<array>\n\t\t<string>audio</string>\n\t</array>\n"
    )
    extra += (
        "\t<key>NSLocalNetworkUsageDescription</key>\n"
        "\t<string>UTOPIA utilise le réseau local pour trouver tes Chromecast et téléviseurs.</string>\n"
        "\t<key>NSBonjourServices</key>\n\t<array>\n"
        "\t\t<string>_googlecast._tcp</string>\n\t\t<string>_CC1AD845._googlecast._tcp</string>\n"
        "\t</array>\n"
    )
    extra += (
        "\t<key>CADisableMinimumFrameDurationOnPhone</key>\n\t<true/>\n"
        "\t<key>UIFileSharingEnabled</key>\n\t<true/>\n"
        "\t<key>LSSupportsOpeningDocumentsInPlace</key>\n\t<true/>\n"
    )
    if "NSAppTransportSecurity" not in p:
        p = p.replace("<dict>\n", "<dict>\n" + extra, 1)
    p = re.sub(r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)", r"\1UTOPIA\2", p)
    p = re.sub(r"(<key>CFBundleName</key>\s*<string>)[^<]*(</string>)", r"\1UTOPIA\2", p)
    write(plist_p, p)
    print("Info.plist OK")

    xc = os.path.join(ios, "Runner", "Assets.xcassets")
    icons = os.path.join(xc, "AppIcon.appiconset")
    contents_p = os.path.join(icons, "Contents.json")
    if os.path.exists(contents_p):
        contents = json.loads(read(contents_p))
        alt_dir = os.path.join(xc, "AppIconAlt.appiconset")
        os.makedirs(alt_dir, exist_ok=True)
        for src_path, folder in ((ICON, icons), (ALT_ICON, alt_dir)):
            src = Image.open(src_path).convert("RGB")  # iOS refuse la transparence
            for img in contents.get("images", []):
                fn = img.get("filename")
                if not fn:
                    continue
                size = float(img["size"].split("x")[0])
                scale = float(img.get("scale", "1x").rstrip("x"))
                px = int(round(size * scale))
                src.resize((px, px), Image.LANCZOS).save(os.path.join(folder, fn))
        write(os.path.join(alt_dir, "Contents.json"), json.dumps(contents, indent=2))
        print("Icônes iOS OK (normale + alternative)")

    # Écran de lancement sombre avec le logo
    sb = os.path.join(ios, "Runner", "Base.lproj", "LaunchScreen.storyboard")
    if os.path.exists(sb):
        x = read(sb)
        x = re.sub(r'<color key="backgroundColor"[^>]*/>',
                   '<color key="backgroundColor" red="0.031" green="0.031" blue="0.055" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>',
                   x)
        write(sb, x)
    li = os.path.join(xc, "LaunchImage.imageset")
    if os.path.isdir(li):
        src = Image.open(ICON).convert("RGBA")
        for fn, px in (("LaunchImage.png", 100), ("LaunchImage@2x.png", 200), ("LaunchImage@3x.png", 300)):
            if os.path.exists(os.path.join(li, fn)):
                src.resize((px, px), Image.LANCZOS).save(os.path.join(li, fn))
    print("Écran de lancement iOS OK")

    # Déclare l'icône alternative à Xcode
    pbx = os.path.join(ios, "Runner.xcodeproj", "project.pbxproj")
    if os.path.exists(pbx):
        x = read(pbx)
        if "ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES" not in x:
            x = x.replace(
                "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;",
                "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;\n\t\t\t\tASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES = AppIconAlt;",
            )
            write(pbx, x)
        print("project.pbxproj OK")


if __name__ == "__main__":
    patch_android()
    patch_ios()
