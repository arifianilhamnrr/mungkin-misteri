"""Wait for Godot itself, not for Gradle/ADB descendants holding an inherited stdout pipe."""
from pathlib import Path
import os,subprocess,sys,time,uuid
folder=Path('.ci/work');folder.mkdir(parents=True,exist_ok=True)
log=folder/('godot-'+uuid.uuid4().hex+'.log')
with log.open('w',encoding='utf-8') as output:
    process=subprocess.Popen([os.environ['GODOT_EXE'],*sys.argv[1:]],stdout=output,stderr=subprocess.STDOUT)
    try:
        with log.open('r',encoding='utf-8',errors='replace') as reader:
            while process.poll() is None:
                chunk=reader.read()
                if chunk:print(chunk,end='',flush=True)
                time.sleep(.2)
            chunk=reader.read()
            if chunk:print(chunk,end='',flush=True)
        code=process.wait()
    except BaseException:
        if process.poll() is None:process.terminate()
        raise
raise SystemExit(code)
