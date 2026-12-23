"""Builds the browser version into build/web.

CI (Linux x86_64): downloads the pinned Godot editor and web template.
Locally: set GODOT_EXE to your own Godot 4.7.2 with web export templates installed.
"""
from pathlib import Path
import hashlib, os, shutil, subprocess, urllib.request, zipfile

VERSION = '4.7.2'
BASE = f'https://github.com/godotengine/godot-builds/releases/download/{VERSION}-stable/'
EDITOR = f'Godot_v{VERSION}-stable_linux.x86_64.zip'
TEMPLATES = f'Godot_v{VERSION}-stable_export_templates.tpz'
DIGESTS = {
    EDITOR: 'cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4',
    TEMPLATES: 'f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011',
}

def fetch(work, name):
    file = work / name
    print('Downloading official Godot:', name, flush=True)
    urllib.request.urlretrieve(BASE + name, file)
    with file.open('rb') as handle:
        if hashlib.file_digest(handle, 'sha256').hexdigest() != DIGESTS[name]:
            raise SystemExit('Godot checksum mismatch')
    return file

def toolchain():
    work = Path(os.environ.get('RUNNER_TEMP', '.ci/work')) / 'rumah-web'
    work.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(fetch(work, EDITOR)) as z:
        z.extractall(work)
    exe = work / f'Godot_v{VERSION}-stable_linux.x86_64'
    exe.chmod(0o755)
    dest = Path.home() / f'.local/share/godot/export_templates/{VERSION}.stable'
    dest.mkdir(parents=True, exist_ok=True)
    archive = fetch(work, TEMPLATES)
    with zipfile.ZipFile(archive) as z:
        for name in ('web_nothreads_release.zip', 'version.txt'):
            with z.open('templates/' + name) as source, (dest / name).open('wb') as target:
                shutil.copyfileobj(source, target)
    archive.unlink()
    return str(exe.resolve())

def main():
    godot = os.environ.get('GODOT_EXE') or toolchain()
    run = [godot, '--headless', '--path', '.']
    subprocess.run(run + ['--editor', '--import', '--quit'], check=True)
    subprocess.run(run + ['--script', 'tools/optimize_assets.gd'], check=True)
    out = Path('build/web')
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    Path('build/.gdignore').touch()
    subprocess.run(run + ['--export-release', 'Web', str(out / 'index.html')], check=True)
    for name in ('index.html', 'index.wasm', 'index.pck'):
        if not (out / name).is_file():
            raise SystemExit('Export did not produce ' + name)
    shutil.copyfile('assets/runtime/ATTRIBUTION.txt', out / 'ASSET-CREDITS.txt')
    shutil.copyfile('assets/ui/fonts/LIBERATION-LICENSE.txt', out / 'FONT-LICENSE.txt')
    (out / '.nojekyll').touch()
    for file in sorted(out.iterdir()):
        print(f'{file.name:28s} {file.stat().st_size / 1e6:7.2f} MB')

if __name__ == '__main__':
    main()
