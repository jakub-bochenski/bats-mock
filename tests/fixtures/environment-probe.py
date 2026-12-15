"""Investigation only: synthetic native sender, not part of the stub mechanism."""
import base64
import os
import subprocess
import tempfile
from pathlib import Path
from runpy import run_path

# Loading the case definitions must not run native-caller's command-line entry point.
source = Path(__file__).with_name('native-caller.py').read_text()
namespace = {}
exec(source.split('if sys.argv[1]')[0], namespace)
cases = namespace['CASES']
with tempfile.TemporaryDirectory() as directory:
    receiver = Path(directory) / 'receiver.bash'
    receiver.write_text('''mapfile -d '' -t args < <(printf '%s' "$BATS_MOCK_ARGV" | base64 -d)
unset BATS_MOCK_ARGV
set -- "${args[@]}"
for arg; do printf '%s\\0' "$arg"; done
''', encoding='utf-8')
    for name, args in dict(cases, unicode=['synthetic-ą雪', '', 'line\nbreak']).items():
        payload = b''.join(arg.encode() + b'\0' for arg in args)
        env = dict(os.environ, BATS_MOCK_ARGV=base64.b64encode(payload).decode())
        result = subprocess.run([os.environ['BATS_MOCK_BASH'], str(receiver)], env=env, capture_output=True)
        print('ENV', name, 'PASS' if result.returncode == 0 and result.stdout == payload else 'FAIL', repr(result.stderr), flush=True)
        assert result.returncode == 0 and result.stdout == payload
    for length in [24573, 24576, 32768, 65536]:
        payload = b'x' * (length - 1) + b'\0'
        env = dict(os.environ, BATS_MOCK_ARGV=base64.b64encode(payload).decode())
        try:
            result = subprocess.run([os.environ['BATS_MOCK_BASH'], str(receiver)], env=env, capture_output=True)
            print('ENV_SIZE', length, 'base64', len(env['BATS_MOCK_ARGV']), 'status', result.returncode, 'equal', result.stdout == payload, flush=True)
        except OSError as error:
            print('ENV_SIZE', length, type(error).__name__, str(error), flush=True)
    receiver.write_text('for arg; do printf "%s\\0" "$arg"; done\n', encoding='utf-8')
    for name, args in cases.items():
        payload = b''.join(arg.encode() + b'\0' for arg in args)
        result = subprocess.run([str(Path(os.environ['ProgramFiles']) / 'Git' / 'bin' / 'bash.exe'), str(receiver), *args], capture_output=True)
        print('GIT_WRAPPER', name, 'PASS' if result.returncode == 0 and result.stdout == payload else 'FAIL', 'status', result.returncode, flush=True)
