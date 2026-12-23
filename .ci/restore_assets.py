"""Unpacks the encrypted, allowlisted game assets (needs BUILD_ASSETS_PASSWORD)."""
from pathlib import Path
import hashlib, json, os, subprocess, zipfile

def restore():
    work = Path('.ci/work'); work.mkdir(exist_ok=True)
    openssl = os.environ.get('OPENSSL_EXE', 'openssl')
    manifest = json.loads(Path('.ci/build-assets.json').read_text())
    encrypted = Path('.ci/build-assets.zip.enc')
    if hashlib.file_digest(encrypted.open('rb'), 'sha256').hexdigest() != manifest['sha256']:
        raise SystemExit('Encrypted assets checksum mismatch')
    subprocess.run([openssl, 'enc', '-d', '-aes-256-cbc', '-pbkdf2', '-iter', '200000', '-in', str(encrypted),
                    '-out', str(work / 'assets.zip'), '-pass', 'env:BUILD_ASSETS_PASSWORD'], check=True)
    with zipfile.ZipFile(work / 'assets.zip') as z:
        if set(z.namelist()) != set(manifest['files']): raise SystemExit('Unexpected protected asset')
        for name, digest in manifest['files'].items():
            if not name.startswith(('assets/runtime/', 'assets/audio/')) or '..' in Path(name).parts:
                raise SystemExit('Invalid asset path')
            data = z.read(name)
            if hashlib.sha256(data).hexdigest() != digest: raise SystemExit('Protected asset checksum mismatch')
            dest = Path(name); dest.parent.mkdir(parents=True, exist_ok=True); dest.write_bytes(data)
    (work / 'assets.zip').unlink()

if __name__ == '__main__':
    restore()
