"""Compile our small native bridge against the Godot/Android libraries already in the SDK."""
from pathlib import Path
import argparse, io, os, subprocess, zipfile
p=argparse.ArgumentParser();p.add_argument('--templates',type=Path,required=True);p.add_argument('--sdk',type=Path,required=True);a=p.parse_args()
work=Path('.ci/work/installer');work.mkdir(parents=True,exist_ok=True)
with zipfile.ZipFile(a.templates/'android_source.zip') as z:
    with zipfile.ZipFile(io.BytesIO(z.read('libs/release/godot-lib.template_release.aar'))) as aar:
        (work/'godot.jar').write_bytes(aar.read('classes.jar'))
android=a.sdk/'platforms/android-36/android.jar'
classes=work/'classes';classes.mkdir(exist_ok=True)
java=Path(os.environ.get('JAVA_HOME','/usr/lib/jvm/default'))/'bin'
javac=str(java/('javac.exe' if os.name=='nt' else 'javac'))
subprocess.run([javac,'--release','17','-classpath',os.pathsep.join([str(android),str(work/'godot.jar')]),'-d',str(classes),*[str(f) for f in Path('android-plugin/src').rglob('*.java')]],check=True)
jar=work/'classes.jar'
with zipfile.ZipFile(jar,'w',zipfile.ZIP_DEFLATED) as z:
    for f in sorted(classes.rglob('*.class')):z.write(f,f.relative_to(classes).as_posix())
with zipfile.ZipFile('addons/rumah_updater/installer.aar','w',zipfile.ZIP_DEFLATED) as z:
    z.write(jar,'classes.jar');z.write('android-plugin/AndroidManifest.xml','AndroidManifest.xml');z.writestr('R.txt','')
print('Built our Android installer bridge')
