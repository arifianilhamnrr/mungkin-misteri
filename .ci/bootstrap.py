"""Pinned official Godot binaries; no marketplace Actions or shell install scripts."""
from pathlib import Path
import hashlib, json, os, shutil, subprocess, urllib.request, zipfile
VERSION='4.7.2'
BASE=f'https://github.com/godotengine/godot-builds/releases/download/{VERSION}-stable/'
FILES={
    f'Godot_v{VERSION}-stable_win64.exe.zip':'731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953',
    f'Godot_v{VERSION}-stable_export_templates.tpz':'f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011',
}
work=Path(os.environ.get('RUNNER_TEMP','.ci/work'))/'rumah-toolchain';work.mkdir(parents=True,exist_ok=True)
blocklist=Path.home()/'third-party-blocklist.txt'
blocked=blocklist.read_text() if blocklist.exists() else ''
for name,digest in FILES.items():
    if digest in blocked: raise SystemExit('Blocked toolchain digest')
    file=work/name
    print('Downloading official Godot:',name,flush=True)
    urllib.request.urlretrieve(BASE+name,file)
    if hashlib.file_digest(file.open('rb'),'sha256').hexdigest()!=digest: raise SystemExit('Godot checksum mismatch')
    if name.endswith('.exe.zip'):
        with zipfile.ZipFile(file) as z:z.extractall(work)
    else:
        dest=Path(os.environ['APPDATA'])/'Godot/export_templates'/f'{VERSION}.stable';dest.mkdir(parents=True,exist_ok=True)
        needed={'android_source.zip','android_release.apk','android_debug.apk','windows_release_x86_64.exe','windows_release_x86_64_console.exe','version.txt'}
        with zipfile.ZipFile(file) as z:
            for entry in z.infolist():
                base=Path(entry.filename).name
                if base in needed:
                    with z.open(entry) as source,(dest/base).open('wb') as target:shutil.copyfileobj(source,target)
    file.unlink()
exe=next(work.glob('*_win64_console.exe'))
with open(os.environ['GITHUB_ENV'],'a') as env:
    env.write(f'GODOT_EXE={exe}\nGODOT_TEMPLATES={dest}\n')
print('Verified official Godot toolchain',VERSION,flush=True)
