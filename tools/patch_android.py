"""Ajusta el AndroidManifest generado por `flutter create` para esta app:
internet, trafico http (muchos servidores IPTV no usan https), nombre,
y soporte de Android TV (launcher leanback + banner)."""
import pathlib
import shutil

root = pathlib.Path("android/app/src/main")
mf = root / "AndroidManifest.xml"
s = mf.read_text(encoding="utf-8")

perms = (
    '    <uses-permission android:name="android.permission.INTERNET"/>\n'
    '    <uses-permission android:name="android.permission.WAKE_LOCK"/>\n'
    '    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>\n'
    '    <uses-feature android:name="android.software.leanback" android:required="false"/>\n'
)
if "android.permission.INTERNET" not in s:
    s = s.replace("<application", perms + "    <application", 1)

s = s.replace(
    "<application",
    '<application android:usesCleartextTraffic="true" android:banner="@drawable/banner"',
    1,
)

import re
s = re.sub(r'android:label="[^"]*"', 'android:label="IPTV DIGITAL MX"', s, count=1)

leanback = '<category android:name="android.intent.category.LEANBACK_LAUNCHER"/>'
if leanback not in s:
    s = s.replace(
        '<category android:name="android.intent.category.LAUNCHER"/>',
        '<category android:name="android.intent.category.LAUNCHER"/>\n                ' + leanback,
        1,
    )
mf.write_text(s, encoding="utf-8")

drawable = root / "res" / "drawable-xhdpi"
drawable.mkdir(parents=True, exist_ok=True)
shutil.copy("assets/tv_banner.png", drawable / "banner.png")
print("AndroidManifest parcheado:\n", s)

# Logos originales dentro del APK (ver tools/fetch_logos.py)
import subprocess
import sys

subprocess.run([sys.executable, "tools/fetch_logos.py"], check=False)
