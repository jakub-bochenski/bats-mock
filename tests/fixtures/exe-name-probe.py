"""Synthetic bounded diagnostic for native executable names; test-only runner."""
import os
import subprocess
import tempfile
from pathlib import Path

wrapper = str(Path(os.environ['ProgramFiles']) / 'Git' / 'bin' / 'bash.exe')
assert Path(wrapper).is_file(), wrapper
print('NATIVE_WRAPPER_PATH', wrapper, flush=True)
with tempfile.TemporaryDirectory() as directory:
    script = Path(directory) / 'probe.bash'
    script.write_text('''set -x
export BATS_TEST_TMPDIR=$(mktemp -d)
source "$1/stub.bash"
stub "$2" 'llamas : echo preserved'
printf 'BEFORE CALL\\n'
if [[ $3 == wrapper ]]; then
  wrapper=$4
  target=$(cygpath -am "$BATS_MOCK_BINDIR/.scripts/$2")
  printf 'path = "%s"\nargs = "%s"\n' "$wrapper" "$target" > "$BATS_MOCK_BINDIR/${2%.[eE][xX][eE]}.shim"
fi
"$2" llamas
printf 'AFTER CALL\\n'
unstub "$2"
printf 'AFTER UNSTUB\\n'
''')
    for name, mode in [('native.EXE', 'direct'), ('native.EXE', 'wrapper'), ('CMD.EXE', 'wrapper')]:
        process = subprocess.Popen([os.environ['BATS_MOCK_BASH'], str(script), os.getcwd(), name, mode, wrapper], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        try:
            output, _ = process.communicate(timeout=15)
            print('EXE_NAME', name, mode, 'status', process.returncode, flush=True)
        except subprocess.TimeoutExpired as error:
            print('EXE_NAME', name, mode, 'TIMEOUT', (error.output or b'').decode(errors='replace'), flush=True)
            subprocess.run(['taskkill.exe', '/PID', str(process.pid), '/T', '/F'], capture_output=True)
            output, _ = process.communicate(timeout=10)
        print(output.decode(errors='replace'), flush=True)
