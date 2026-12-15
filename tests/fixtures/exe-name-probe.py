"""Synthetic bounded diagnostic for native executable names; test-only runner."""
import os
import subprocess
import tempfile
from pathlib import Path

with tempfile.TemporaryDirectory() as directory:
    script = Path(directory) / 'probe.bash'
    script.write_text('''set -x
export BATS_TEST_TMPDIR=$(mktemp -d)
source "$1/stub.bash"
stub "$2" 'llamas : echo preserved'
printf 'BEFORE CALL\\n'
"$2" llamas
printf 'AFTER CALL\\n'
unstub "$2"
printf 'AFTER UNSTUB\\n'
''')
    for name in ['native.EXE', 'CMD.EXE']:
        process = subprocess.Popen([os.environ['BATS_MOCK_BASH'], str(script), os.getcwd(), name], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        try:
            output, _ = process.communicate(timeout=15)
            print('EXE_NAME', name, 'status', process.returncode, flush=True)
        except subprocess.TimeoutExpired as error:
            print('EXE_NAME', name, 'TIMEOUT', (error.output or b'').decode(errors='replace'), flush=True)
            subprocess.run(['taskkill.exe', '/PID', str(process.pid), '/T', '/F'], capture_output=True)
            output, _ = process.communicate(timeout=10)
        print(output.decode(errors='replace'), flush=True)
