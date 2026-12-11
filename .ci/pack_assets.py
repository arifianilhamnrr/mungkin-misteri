"""Rebuild the encrypted CI input after an approved local asset/audio change.
Usage: python .ci/pack_assets.py --password-file /private/path/assets-password
The password and raw artist files never enter Git.
"""
from pathlib import Path
import argparse,hashlib,json,subprocess,tempfile,zipfile
p=argparse.ArgumentParser();p.add_argument('--password-file',type=Path,required=True);a=p.parse_args()
files=[Path(f'assets/runtime/{name}.scn') for name in ['military_left','military_right','zombie','creeping_flesh','flyboy']]+[Path(f'assets/audio/{name}.ogg') for name in ['wind','designed','menu']]+list(Path('assets/audio/sfx').glob('*.wav'))
for file in files:
    if not file.is_file():raise SystemExit('Missing build asset: '+str(file))
with tempfile.TemporaryDirectory(prefix='rumah-build-assets-') as folder:
    archive=Path(folder)/'assets.zip'
    with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
        for file in sorted(files):z.write(file,file.as_posix())
    subprocess.run(['openssl','enc','-aes-256-cbc','-salt','-pbkdf2','-iter','200000','-in',str(archive),'-out','.ci/build-assets.zip.enc','-pass','file:'+str(a.password_file)],check=True)
output=Path('.ci/build-assets.zip.enc')
manifest={'cipher':'AES-256-CBC/PBKDF2-SHA256/200000','sha256':hashlib.file_digest(output.open('rb'),'sha256').hexdigest(),'files':{f.as_posix():hashlib.file_digest(f.open('rb'),'sha256').hexdigest() for f in sorted(files)}}
Path('.ci/build-assets.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('Updated encrypted build input:',len(files),'files,',output.stat().st_size,'bytes')
