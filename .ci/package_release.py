from pathlib import Path
import base64,hashlib,json,os,subprocess,zipfile
version=os.environ['RELEASE_TAG'].removeprefix('v')
project=Path('project.godot').read_text()
if f'config/version="{version}"' not in project:raise SystemExit('Release tag must match project version')
repo='https://github.com/arifianilhamnrr/mungkin-misteri'
out=Path('build/release');out.mkdir(parents=True,exist_ok=True)
windows=out/f'RumahSinggah-{version}-windows-x64.zip'
with zipfile.ZipFile(windows,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
    for path in sorted(Path('build/windows').iterdir()):
        if path.is_file():z.write(path,path.name)
android=out/f'RumahSinggah-{version}-android.apk'
android.write_bytes(Path('build/android/RumahSinggah.apk').read_bytes())
platforms={}
for system,path in [('Android',android),('Windows',windows)]:
    platforms[system]={'url':f'{repo}/releases/download/v{version}/{path.name}','sha256':hashlib.file_digest(path.open('rb'),'sha256').hexdigest(),'size':path.stat().st_size}
payload={'schema':1,'version':version,'platforms':platforms}
raw=json.dumps(payload,separators=(',',':'),sort_keys=True).encode()
private=Path('.ci/work/update-private.pem')
subprocess.run([os.environ.get('OPENSSL_EXE','openssl'),'dgst','-sha256','-sign',str(private),'-out','.ci/work/manifest.sig'],input=raw,check=True)
envelope={'algorithm':'rsa-sha256','payload':base64.b64encode(raw).decode(),'signature':base64.b64encode(Path('.ci/work/manifest.sig').read_bytes()).decode()}
(out/'update-manifest.json').write_text(json.dumps(envelope,separators=(',',':'))+'\n')
for name in ['windows-signing.cer','android-signing.pem','update-signing.pub']:(out/name).write_bytes((Path('assets/security')/name).read_bytes())
(out/'BUILD-INFO.txt').write_text(f'Rumah Singgah {version}\nSource: {os.environ["GITHUB_SHA"]}\nEngine: Godot 4.7.2.stable\nWorkflow run: {repo}/actions/runs/{os.environ["GITHUB_RUN_ID"]}\nAndroid package: id.arifian.rumahsinggah\nWindows signature: self-signed development certificate\n')
sums=''.join(f'{hashlib.file_digest(f.open("rb"),"sha256").hexdigest()}  {f.name}\n' for f in sorted(out.iterdir()) if f.is_file())
(out/'SHA256SUMS.txt').write_text(sums)
subprocess.run([os.environ.get('OPENSSL_EXE','openssl'),'dgst','-sha256','-sign',str(private),'-out',str(out/'SHA256SUMS.sig'),str(out/'SHA256SUMS.txt')],check=True)
print('Packaged signed releases and signed update manifest for',version)
