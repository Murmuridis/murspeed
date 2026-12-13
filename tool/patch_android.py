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
]
add = ''.join(f'    <uses-permission android:name="{x}"/>\n' for x in perms if x not in s)
s = s.replace('<application', add + '    <application', 1)
s = re.sub(r'android:label="[^"]*"', 'android:label="МурСкорость"', s, count=1)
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
