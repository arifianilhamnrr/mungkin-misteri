"""Launch the actual exported release and wait only on that process, with a hard timeout."""
from pathlib import Path
import subprocess
exe=Path('build/windows/RumahSinggah.exe').resolve()
log=Path('.ci/work/windows-smoke.log')
with log.open('w',encoding='utf-8') as output:
    process=subprocess.Popen([str(exe),'--headless','--audio-driver','Dummy','--quit-after','3'],cwd=exe.parent,stdout=output,stderr=subprocess.STDOUT)
    try:code=process.wait(timeout=45)
    except subprocess.TimeoutExpired:
        process.kill();process.wait()
        print(log.read_text(encoding='utf-8',errors='replace'),flush=True)
        raise SystemExit('Exported game did not finish its boot smoke test within 45 seconds')
text=log.read_text(encoding='utf-8',errors='replace')
print(text,flush=True)
if code or 'SCRIPT ERROR' in text:raise SystemExit('Exported Windows game failed to boot')
print('PASS: signed Windows release boots successfully',flush=True)
