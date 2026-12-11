"""Wait for Godot and capture its console output, including export failures."""
import os, subprocess, sys
result=subprocess.run([os.environ['GODOT_EXE'],*sys.argv[1:]],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,encoding='utf-8',errors='replace')
print(result.stdout,flush=True)
raise SystemExit(result.returncode)
