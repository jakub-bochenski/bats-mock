#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031 # The stub evaluates these positional parameters.

load '../stub'

setup() {
  case "$OSTYPE" in
    msys*|cygwin*) ;;
    *) skip 'Native Windows callers require Windows' ;;
  esac
}

teardown() {
  unstub --allow-missing mycommand
}

@test "A native caller can invoke a stub with no arguments" {
  stub mycommand ': for arg; do printf "%s\0" "$arg"; done'
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program mycommand -Case empty
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}

@test "A native caller preserves backslashes spaces and empty arguments" {
  stub mycommand 'for arg; do printf "%s\0" "$arg"; done'
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program mycommand -Case mixed
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}

@test "Known MSYS2 limitation: a native escaped quote becomes a backslash" {
  # The native command line a\"b means a"b under Windows argv rules.
  # MSYS2 startup receives it as a\b instead; assert that alteration so a fix is visible.
  stub mycommand 'for arg; do printf "%s\0" "$arg"; done'
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program mycommand -Case quotes
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}

@test "Known MSYS2 limitation: native glob and response-file arguments expand or crash" {
  # Wildcards/braces/tilde expand against the working directory, and @file reads
  # file contents. A native trial also crashed with Windows status 0xC0000005.
  skip "Known MSYS2 limitation: expansion depends on cwd and an earlier native trial crashed (0xC0000005)"
}

@test "Native shims are removed when a stub is verified" {
  stub mycommand ': :'
  [ -f "$BATS_MOCK_BINDIR/mycommand.exe" ]
  [ -f "$BATS_MOCK_BINDIR/mycommand.shim" ]
  [ ! -L "$BATS_MOCK_BINDIR/mycommand" ]
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program mycommand -Case empty
  [ "$status" -eq 0 ]
  unstub mycommand
  [ ! -e "$BATS_MOCK_BINDIR/mycommand.exe" ]
  [ ! -e "$BATS_MOCK_BINDIR/mycommand.shim" ]
  [ ! -e "$BATS_MOCK_BINDIR/mycommand" ]
}

@test "Native callers preserve names ending in EXE" {
  stub 'native.EXE' 'for arg; do printf "%s\0" "$arg"; done'
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program native.EXE -Case mixed
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub native.EXE
  [ ! -e "$BATS_MOCK_BINDIR/native.EXE" ]
  [ ! -e "$BATS_MOCK_BINDIR/native.EXE.exe" ]
}

@test "Native callers find stubs with spaces and non-ASCII names" {
  stub 'my náme' 'for arg; do printf "%s\0" "$arg"; done'
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program 'my náme' -Case mixed
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub 'my náme'
}

@test "Native callers find stubs in a directory with spaces and non-ASCII characters" {
  BATS_MOCK_TMPDIR=$BATS_TEST_TMPDIR/'space dir á'
  BATS_MOCK_BINDIR=$BATS_MOCK_TMPDIR/bin
  PATH=$BATS_MOCK_BINDIR:$PATH
  stub mycommand 'for arg; do printf "%s\0" "$arg"; done'
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program mycommand -Case mixed
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}

@test "Native callers preserve stdin stdout stderr and exit status" {
  stub mycommand "'native arg' : cat; printf 'synthetic stderr' >&2; exit 42"
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program mycommand -Case streams
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}

@test "Native calls consume incremental exact plans" {
  stub mycommand ': :'
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program mycommand -Case empty
  [ "$status" -eq 0 ]
  stub mycommand ': :'
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program mycommand -Case empty
  [ "$status" -eq 0 ]
  unstub mycommand
}

@test "Native arguments satisfy the same exact plan patterns as shell arguments" {
  stub mycommand "'C:\work\repo' 'plain' '' 'two words' : :"
  run powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$BATS_TEST_DIRNAME/fixtures/native-caller.ps1" -Program mycommand -Case exact
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}

@test "Bash callers select the plain script and preserve literal quotes" {
  stub mycommand "'a\"b' '' 'two words' : printf preserved"
  run command -v mycommand
  [ "$status" -eq 0 ]
  [ "$output" == "$BATS_MOCK_BINDIR/mycommand" ]
  run bash -c 'mycommand '\''a"b'\'' "" "two words"'
  [ "$status" -eq 0 ]
  [ "$output" == preserved ]
  unstub mycommand
}
