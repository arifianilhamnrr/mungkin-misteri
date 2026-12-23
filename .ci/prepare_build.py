from pathlib import Path
from restore_assets import restore
import base64, hashlib, json, os, re, shutil, subprocess, zipfile
tag=os.environ['RELEASE_TAG']
if not re.fullmatch(r'v(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})',tag):raise SystemExit('Invalid version tag')
version=tag[1:]
if f'config/version="{version}"' not in Path('project.godot').read_text():raise SystemExit('Tag does not match project version')
major,minor,patch=map(int,version.split('.'));code=major*1000000+minor*1000+patch
presets=Path('export_presets.cfg');text=presets.read_text()
text=re.sub(r'version/code=\d+',f'version/code={code}',text)
text=re.sub(r'version/name="[^"]*"',f'version/name="{version}"',text)
text=re.sub(r'application/(file_version|product_version)="[^"]*"',lambda m:f'application/{m[1]}="{version}.0"',text)
presets.write_text(text)
restore()
work=Path('.ci/work')
for env,name in [('ANDROID_KEYSTORE_BASE64','android-release.jks'),('WINDOWS_PFX_BASE64','windows-signing.pfx'),('UPDATE_PRIVATE_KEY_BASE64','update-private.pem')]:
    dest=work/name;dest.write_bytes(base64.b64decode(os.environ[env],validate=True))
# The wrapper is shipped inside the pinned Godot template; its distribution is independently pinned.
android=Path('android/build');android.mkdir(parents=True,exist_ok=True)
with zipfile.ZipFile(Path(os.environ['GODOT_TEMPLATES'])/'android_source.zip') as z:z.extractall(android)
props=android/'gradle/wrapper/gradle-wrapper.properties'
checksum=os.environ['GRADLE_DISTRIBUTION_SHA256']
if not re.fullmatch('[0-9a-f]{64}',checksum):raise SystemExit('Invalid Gradle digest')
props.write_text(props.read_text()+f'\ndistributionSha256Sum={checksum}\n')
gradle_properties=android/'gradle.properties'
gradle_properties.write_text(gradle_properties.read_text()+'\norg.gradle.daemon=false\n')
# Reuse the installed NDK/build tools; Godot's prebuilt native libraries are unchanged.
config=android/'config.gradle';text=config.read_text()
text=re.sub(r"buildTools\s*:\s*'[^']+'","buildTools         : '36.0.0'",text)
text=re.sub(r"ndkVersion\s*:\s*'[^']+'",f"ndkVersion         : '{os.environ['BUILD_NDK_VERSION']}'",text)
config.write_text(text)
Path('android/.gdignore').touch()
Path('android/.build_version').write_text('4.7.2.stable\n')
# Editor-independent SDK configuration, only inside the ephemeral CI account.
settings=Path(os.environ['APPDATA'])/'Godot/editor_settings-4.7.tres';settings.parent.mkdir(parents=True,exist_ok=True)
java=Path(os.environ['JAVA_HOME']).as_posix();sdk=Path(os.environ['ANDROID_HOME']).as_posix()
settings.write_text('[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/java_sdk_path = '+json.dumps(java)+'\nexport/android/android_sdk_path = '+json.dumps(sdk)+'\n')
print('Prepared complete game assets, Android template, SDK paths and signing inputs.')
