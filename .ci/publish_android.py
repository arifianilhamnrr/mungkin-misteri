"""Publish the verified APK before Windows work. Never replace an already published APK."""
from pathlib import Path
import hashlib,json,os,shutil,subprocess
repo=os.environ['GITHUB_REPOSITORY'];tag=os.environ['RELEASE_TAG'];version=tag.removeprefix('v')
openssl=os.environ.get('OPENSSL_EXE','openssl')
out=Path('build/android-release');out.mkdir(parents=True,exist_ok=True)
name=f'RumahSinggah-{version}-android.apk'
def run(args,**kw):return subprocess.run(args,check=True,**kw)
def digest(path):return hashlib.file_digest(Path(path).open('rb'),'sha256').hexdigest()
# Build provenance covers the game and native bridge; workflow-only retries may reuse an APK.
inputs=subprocess.check_output(['git','ls-files'],text=True).splitlines()
inputs=[p for p in inputs if p.startswith(('scripts/','scenes/','assets/','addons/','android-plugin/')) or p in ['project.godot','export_presets.cfg','.ci/build-assets.json','.ci/bootstrap.py','.ci/build_installer.py','.ci/prepare_build.py']]
game=hashlib.sha256()
for file in sorted(inputs):
    game.update(file.encode()+b'\0'+Path(file).read_bytes()+b'\0')
info={'version':version,'game_digest':game.hexdigest(),'source_commit':os.environ['GITHUB_SHA'],'engine':'4.7.2.stable','workflow_run':os.environ['GITHUB_RUN_ID']}
view=subprocess.run(['gh','release','view',tag,'--repo',repo,'--json','assets'],capture_output=True,text=True)
if view.returncode==0:
    assets=json.loads(view.stdout)['assets']
    if not any(a['name']==name for a in assets):raise SystemExit('Existing release has no signed Android checkpoint; refusing to replace it')
    for file in [name,'ANDROID-BUILD-INFO.json','ANDROID-SHA256SUMS.txt','ANDROID-SHA256SUMS.sig']:
        run(['gh','release','download',tag,'--repo',repo,'--pattern',file,'--dir',str(out),'--clobber'])
    run([openssl,'dgst','-sha256','-verify','assets/security/update-signing.pub','-signature',str(out/'ANDROID-SHA256SUMS.sig'),str(out/'ANDROID-SHA256SUMS.txt')])
    for line in (out/'ANDROID-SHA256SUMS.txt').read_text().splitlines():
        expected,file=line.split('  ',1)
        if file not in [name,'ANDROID-BUILD-INFO.json']:raise SystemExit('Unexpected Android checkpoint entry')
        if digest(out/file)!=expected:raise SystemExit('Published APK checkpoint hash mismatch')
    if json.loads((out/'ANDROID-BUILD-INFO.json').read_text())['game_digest']!=info['game_digest']:
        raise SystemExit('Game content changed after this version was published; increment the version')
    shutil.copy2(out/name,'build/android/RumahSinggah.apk')
    print('Reusing the original signed APK for this unchanged game version.',flush=True)
    raise SystemExit(0)
shutil.copy2('build/android/RumahSinggah.apk',out/name)
(out/'ANDROID-BUILD-INFO.json').write_text(json.dumps(info,indent=2)+'\n')
(out/'ANDROID-SHA256SUMS.txt').write_text(''.join(f'{digest(out/file)}  {file}\n' for file in [name,'ANDROID-BUILD-INFO.json']))
run([openssl,'dgst','-sha256','-sign','.ci/work/update-private.pem','-out',str(out/'ANDROID-SHA256SUMS.sig'),str(out/'ANDROID-SHA256SUMS.txt')])
for file in ['android-signing.pem','update-signing.pub']:shutil.copy2(Path('assets/security')/file,out/file)
notes=out/'notes.md'
notes.write_text('APK Android bertanda tangan sudah tersedia dengan UI pengguna, BGM menu, save game dan updater.\n\nWindows sedang disiapkan dan akan menyusul pada halaman ini.\n\nUnduh APK di bawah, buka dari HP, lalu konfirmasi pemasangan Android.\n')
files=[str(p) for p in out.iterdir() if p.name!='notes.md']
run(['gh','release','create',tag,*files,'--repo',repo,'--target',os.environ['GITHUB_SHA'],'--title',f'Rumah Singgah {tag}','--notes-file',str(notes),'--latest'])
print(f'APK AVAILABLE: https://github.com/{repo}/releases/download/{tag}/{name}',flush=True)
