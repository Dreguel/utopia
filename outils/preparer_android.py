#!/usr/bin/env python3
"""Adapte le projet Android généré pour les essais seulement (après tool/patch_platforms.py) :
moteurs x86_64 du simulateur gardés, mode TV forcé si demandé, mesure du volume pour le banc de son.
    python3 outils/preparer_android.py [tv] [son]"""
import glob, re, sys
for p in glob.glob('android/app/build.gradle*'):
    s = open(p).read(); open(p, 'w').write(s.replace('"lib/x86_64/**", "lib/x86/**"', '"lib/aucun/**"'))
k = glob.glob('android/**/MainActivity.kt', recursive=True)[0]; s = open(k).read()
def r(a, b):
    global s
    assert s.count(a) >= 1, a; s = s.replace(a, b, 1)
if 'tv' in sys.argv: r('"isTv" -> result.success(isTv())', '"isTv" -> result.success(true)')
if 'son' in sys.argv:
    r('                "introSound" -> {\n', '''                "rmsOn" -> result.success(try { viz = android.media.audiofx.Visualizer(0).apply { measurementMode = 1; scalingMode = 1; enabled = true }; "ok" } catch (e: Throwable) { e.toString() })
                "rms" -> { val m = android.media.audiofx.Visualizer.MeasurementPeakRms(); viz?.getMeasurementPeakRms(m); result.success(m.mRms) }
                "fxId" -> result.success(voiceFx?.javaClass?.simpleName + " " + voiceSession)
                "introSound" -> {
''')
    r('    private var voiceSession = 0', '    private var viz: android.media.audiofx.Visualizer? = null\n    private var voiceSession = 0')
    m = 'android/app/src/main/AndroidManifest.xml'; t = open(m).read(); a = '    <uses-permission android:name="android.permission.INTERNET"/>'
    assert a in t; open(m, 'w').write(t.replace(a, '    <uses-permission android:name="android.permission.RECORD_AUDIO"/>\n' + a, 1))
open(k, 'w').write(s)
