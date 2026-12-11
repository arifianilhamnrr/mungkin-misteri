"""Wait for the GUI-subsystem Godot executable and propagate its real exit code on Windows."""
import os, subprocess, sys
raise SystemExit(subprocess.call([os.environ['GODOT_EXE'],*sys.argv[1:]]))
