"""Дописывает разрешения и название в сгенерированный android/ (запускается в CI)."""
import re, pathlib

p = pathlib.Path('android/app/src/main/AndroidManifest.xml')
s = p.read_text(encoding='utf-8')
perms = [
    'android.permission.INTERNET',
    'android.permission.ACCESS_FINE_LOCATION',
    'android.permission.ACCESS_COARSE_LOCATION',
    'android.permission.FOREGROUND_SERVICE',
    'android.permission.FOREGROUND_SERVICE_LOCATION',
    'android.permission.POST_NOTIFICATIONS',
    'android.permission.WAKE_LOCK',
    'android.permission.REQUEST_INSTALL_PACKAGES',
    'android.permission.SYSTEM_ALERT_WINDOW',
    'android.permission.FOREGROUND_SERVICE_SPECIAL_USE',
]
add = ''.join(f'    <uses-permission android:name="{x}"/>\n' for x in perms if x not in s)
s = s.replace('<application', add + '    <application', 1)
SERVICE = (
    '        <service android:name="flutter.overlay.window.flutter_overlay_window.OverlayService"\n'
    '            android:exported="false" android:foregroundServiceType="specialUse">\n'
    '            <property android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"\n'
    '                android:value="Speed and camera bubble over navigation apps"/>\n'
    '        </service>\n'
)
if 'OverlayService' not in s:
    s = s.replace('</application>', SERVICE + '    </application>', 1)

# Android 11+: чтобы раздел «Бензин» видел Waze и другие навигаторы, нужны <queries>
QUERIES = (
    '    <queries>\n'
    '        <package android:name="com.waze"/>\n'
    '        <package android:name="com.google.android.apps.maps"/>\n'
    '        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="geo"/></intent>\n'
    '        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="waze"/></intent>\n'
    '        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="google.navigation"/></intent>\n'
    '        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>\n'
    '    </queries>\n'
)
if '<queries>' not in s:
    s = s.replace('<application', QUERIES + '    <application', 1)
s = re.sub(r'android:label="[^"]*"', 'android:label="Бродячие артисты"', s, count=1)
RECEIVER = (
    '        <receiver android:name="com.murmuridis.murspeed.FuelWidget" android:exported="true">\n'
    '            <intent-filter><action android:name="android.appwidget.action.APPWIDGET_UPDATE"/></intent-filter>\n'
    '            <meta-data android:name="android.appwidget.provider" android:resource="@xml/fuel_widget_info"/>\n'
    '        </receiver>\n'
)
if 'FuelWidget' not in s:
    s = s.replace('</application>', RECEIVER + '    </application>', 1)
p.write_text(s, encoding='utf-8')
print('manifest patched')

# Новые библиотеки требуют свежий compileSdk — задаём его явно.
for name in ('android/app/build.gradle.kts', 'android/app/build.gradle'):
    g = pathlib.Path(name)
    if not g.exists():
        continue
    t = g.read_text(encoding='utf-8')
    t2 = re.sub(r'compileSdk(Version)?\s*=?\s*[^\n]+', 'compileSdk = 36' if name.endswith('.kts') else 'compileSdk 36', t, count=1)
    g.write_text(t2, encoding='utf-8')
    print(name, 'compileSdk ->', 36, '(changed)' if t2 != t else '(unchanged!)')

# Плагины (подпроекты) собираются со своим compileSdk — тоже поднимаем до 36.
KTS = '''// murspeed: все модули собираются с compileSdk 36
subprojects {
    val fix: Project.() -> Unit = {
        val ext = extensions.findByName("android")
        if (ext != null) {
            try {
                ext.javaClass.getMethod("compileSdkVersion", Int::class.javaPrimitiveType)
                    .invoke(ext, 36)
            } catch (e: Exception) {
                println("compileSdk fix skipped for " + name + ": " + e)
            }
        }
    }
    if (state.executed) fix() else afterEvaluate { fix() }
}

'''
GROOVY = '''// murspeed: все модули собираются с compileSdk 36
subprojects { p ->
    def fix = {
        def ext = p.extensions.findByName("android")
        if (ext != null) { ext.compileSdkVersion(36) }
    }
    if (p.state.executed) { fix() } else { p.afterEvaluate { fix() } }
}

'''
for name, block in (('android/build.gradle.kts', KTS), ('android/build.gradle', GROOVY)):
    g = pathlib.Path(name)
    if g.exists():
        g.write_text(block + g.read_text(encoding='utf-8'), encoding='utf-8')
        print(name, 'subprojects compileSdk 36 added')

# Иконка «Кибитка»
import shutil
for d in ('mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi'):
    dst = pathlib.Path(f'android/app/src/main/res/mipmap-{d}/ic_launcher.png')
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(f'assets/icon/ic_launcher_{d}.png', dst)
print('icons copied')

# Виджет «Ближайшая заправка с нормальной ценой» (Kotlin + XML из папки tool/widget)
import re as _re
man = pathlib.Path('android/app/src/main/AndroidManifest.xml').read_text(encoding='utf-8')
pkg = 'com.murmuridis.murspeed'
kt = pathlib.Path('android/app/src/main/kotlin/' + pkg.replace('.', '/'))
kt.mkdir(parents=True, exist_ok=True)
shutil.copy('tool/widget/FuelWidget.kt', kt / 'FuelWidget.kt')
res = pathlib.Path('android/app/src/main/res')
for sub, name in (('layout', 'fuel_widget.xml'), ('xml', 'fuel_widget_info.xml'), ('drawable', 'fuel_widget_bg.xml')):
    (res / sub).mkdir(parents=True, exist_ok=True)
    shutil.copy(f'tool/widget/{name}', res / sub / name)
print('widget copied')
