"""Wait for Godot and stream exporter diagnostics to the Actions log."""
import os,subprocess,sys,time
process=subprocess.Popen([os.environ['GODOT_EXE'],*sys.argv[1:]],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,encoding='utf-8',errors='replace',bufsize=1)
try:
    for line in process.stdout:
        print(line,end='',flush=True)
    raise SystemExit(process.wait())
except BaseException:
    if process.poll() is None:process.terminate()
    raise
