"""flutter create'in ürettiği Android dosyalarına bildirim ve widget ayarlarını ekler."""
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
man = root / "android/app/src/main/AndroidManifest.xml"
s = man.read_text()

perms = """    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.USE_EXACT_ALARM"/>
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
"""
receivers = """        <service android:name="com.ryanheise.audioservice.AudioService" android:foregroundServiceType="mediaPlayback" android:exported="true">
            <intent-filter>
                <action android:name="android.media.browse.MediaBrowserService" />
            </intent-filter>
        </service>
        <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MEDIA_BUTTON" />
            </intent-filter>
        </receiver>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
"""
if "POST_NOTIFICATIONS" not in s:
    assert "<application" in s
    s = s.replace("<application", perms + """    <queries>
        <intent>
            <action android:name="android.intent.action.TTS_SERVICE" />
        </intent>
    </queries>
""" + "    <application", 1)
    assert "</application>" in s
    s = s.replace("</application>", receivers + "    </application>", 1)
s = re.sub(r'android:label="[^"]*"', 'android:label="Kur\u2019an-ı Kerim"', s, count=1)
man.write_text(s)

kts = root / "android/app/build.gradle.kts"
groovy = root / "android/app/build.gradle"
if kts.exists():
    g = kts.read_text()
    if "isCoreLibraryDesugaringEnabled" not in g:
        assert "compileOptions {" in g, "compileOptions bulunamadı"
        g = g.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
        g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    if "isMinifyEnabled" not in g:
        anchor = 'signingConfig = signingConfigs.getByName("debug")'
        assert anchor in g, "release signingConfig bulunamadı"
        g = g.replace(anchor, anchor + "\n            isMinifyEnabled = false\n            isShrinkResources = false", 1)
    kts.write_text(g)
elif groovy.exists():
    g = groovy.read_text()
    if "coreLibraryDesugaringEnabled" not in g:
        assert "compileOptions {" in g, "compileOptions bulunamadı"
        g = g.replace("compileOptions {", "compileOptions {\n        coreLibraryDesugaringEnabled true", 1)
        g += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    if "minifyEnabled" not in g:
        anchor = "signingConfig signingConfigs.debug"
        assert anchor in g, "release signingConfig bulunamadı"
        g = g.replace(anchor, anchor + "\n            minifyEnabled false\n            shrinkResources false", 1)
    groovy.write_text(g)
else:
    sys.exit("build.gradle bulunamadı")
# MainActivity arka plan sesi için AudioServiceActivity'den türesin
acts = list((root / "android/app/src/main").rglob("MainActivity.kt"))
assert acts, "MainActivity.kt bulunamadı"
for a in acts:
    t = a.read_text()
    if "AudioServiceActivity" not in t:
        assert ": FlutterActivity()" in t, "MainActivity beklenen biçimde değil"
        t = t.replace(": FlutterActivity()", ": com.ryanheise.audioservice.AudioServiceActivity()")
        a.write_text(t)
print("Android ayarları eklendi")
