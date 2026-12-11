from pathlib import Path
import os,subprocess
exe=os.environ['GODOT_EXE']
for file in sorted(Path('tests').glob('*_test.gd')):
    result=subprocess.run([exe,'--headless','--path','.','--script',str(file)],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,encoding="utf-8",errors="replace",timeout=120)
    print(result.stdout,flush=True)
    if result.returncode!=0 or 'PASS:' not in result.stdout or 'SCRIPT ERROR' in result.stdout or 'FAILED:' in result.stdout:raise SystemExit('Failed: '+file.name)
