import glob
f=[x for x in glob.glob('android/**/MainActivity.kt',recursive=True)][0]
s=open(f).read()
s=s.replace('''                "introSound" -> {
''','''                "rmsOn" -> result.success(try { viz = android.media.audiofx.Visualizer(0).apply { measurementMode = 1; scalingMode = 1; enabled = true }; "ok" } catch (e: Throwable) { e.toString() })
                "rms" -> { val m = android.media.audiofx.Visualizer.MeasurementPeakRms(); viz?.getMeasurementPeakRms(m); result.success(m.mRms) }
                "fxId" -> result.success(voiceFx?.javaClass?.simpleName + " " + voiceSession)
                "introSound" -> {
''',1).replace("    private var voiceSession = 0","    private var viz: android.media.audiofx.Visualizer? = null\n    private var voiceSession = 0",1)
open(f,'w').write(s)
m='android/app/src/main/AndroidManifest.xml'; s=open(m).read()
s=s.replace('    <uses-permission android:name="android.permission.INTERNET"/>','    <uses-permission android:name="android.permission.RECORD_AUDIO"/>\n    <uses-permission android:name="android.permission.INTERNET"/>',1); open(m,'w').write(s)
