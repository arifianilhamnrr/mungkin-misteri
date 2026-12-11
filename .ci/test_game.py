from pathlib import Path
import json,os,subprocess
exe=os.environ['GODOT_EXE']
reuse=os.environ.get('TEST_REUSE_RUN','')
if reuse:
    if not reuse.isdecimal():raise SystemExit('Invalid test reference')
    repo=os.environ['GITHUB_REPOSITORY']
    run=json.loads(subprocess.check_output(['gh','api',f'repos/{repo}/actions/runs/{reuse}'],text=True))
    jobs=json.loads(subprocess.check_output(['gh','api',f'repos/{repo}/actions/runs/{reuse}/jobs'],text=True))
    passed=any(step.get('name')=='Import project and run regression checks' and step.get('conclusion')=='success' for job in jobs['jobs'] for step in job['steps'])
    if not passed:raise SystemExit('Referenced run did not pass regression checks')
    commit=run['head_sha']
    subprocess.run(['git','fetch','--depth','1','origin',commit],check=True)
    changed=subprocess.check_output(['git','diff','--name-only',commit,'HEAD'],text=True).splitlines()
    allowed={'.github/workflows/release.yml','.ci/test_game.py','.ci/run_godot.py','.ci/smoke_windows.py','.ci/publish_android.py'}
    if set(changed)<=allowed:
        print(f'Reusing PASSED game regression checks from run {reuse}; only release orchestration changed.',flush=True)
        raise SystemExit(0)
    print('Game inputs changed; running every regression check again.',flush=True)
for file in sorted(Path('tests').glob('*_test.gd')):
    result=subprocess.run([exe,'--headless','--path','.','--script',str(file)],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,encoding="utf-8",errors="replace",timeout=120)
    print(result.stdout,flush=True)
    if result.returncode!=0 or 'PASS:' not in result.stdout or 'SCRIPT ERROR' in result.stdout or 'FAILED:' in result.stdout:raise SystemExit('Failed: '+file.name)
