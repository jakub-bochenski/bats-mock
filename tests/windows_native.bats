#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031 # The stub and PowerShell evaluate their own variables.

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

# Pass a literal Windows command line without either shell serializing its arguments.
# Only the executable name is resolved; its argument tail reaches CreateProcess intact.
native() {
  BATS_MOCK_NATIVE_COMMAND=$1 \
    MSYS2_ENV_CONV_EXCL="${MSYS2_ENV_CONV_EXCL:+$MSYS2_ENV_CONV_EXCL;}BATS_MOCK_NATIVE_COMMAND" \
    powershell.exe -NoProfile -NonInteractive -Command '
      $ErrorActionPreference = "Stop"
      if ($env:BATS_MOCK_NATIVE_COMMAND -notmatch "^(?:\x22(?<program>[^\x22]+)\x22|(?<program>\S+)) *(?<tail>[\s\S]*)$") {
        throw "Expected an executable and its optional argument tail"
      }
      $program = $Matches.program
      if (-not $program.EndsWith(".exe", [StringComparison]::OrdinalIgnoreCase)) { $program += ".exe" }
      $start = New-Object System.Diagnostics.ProcessStartInfo
      $start.FileName = (Get-Command -Name $program -CommandType Application -ErrorAction Stop).Source
      $start.Arguments = $Matches.tail
      $start.UseShellExecute = $false
      $process = [System.Diagnostics.Process]::Start($start)
      $process.WaitForExit()
      exit $process.ExitCode
    '
}

@test "A native caller can invoke a stub with no arguments" {
  stub mycommand ': printf "argc=%s" "$#"'
  run native 'mycommand'
  [ "$status" -eq 0 ]
  [ "$output" == 'argc=0' ]
  unstub mycommand
}

@test "A native caller preserves backslashes spaces and empty arguments" {
  stub mycommand 'for arg; do printf "<%s>\n" "$arg"; done'
  run native 'mycommand "" plain "two words" "" C:\work\repo "C:\two words\repo\\" ""'
  [ "$status" -eq 0 ]
  [ "$output" == '<>
<plain>
<two words>
<>
<C:\work\repo>
<C:\two words\repo\>
<>' ]
  unstub mycommand
}

@test "Known MSYS2 limitation: a native escaped quote becomes a backslash" {
  # Windows argv rules yield a"b; MSYS2 startup instead yields a\b.
  # Asserting the alteration makes a future MSYS2 fix visible.
  stub mycommand 'for arg; do printf "<%s>\n" "$arg"; done'
  run native 'mycommand a\"b'
  [ "$status" -eq 0 ]
  [ "$output" == '<a\b>' ]
  unstub mycommand
}

@test "Known MSYS2 limitation: native glob and response-file arguments expand or crash" {
  # Wildcards/braces/tilde expand against cwd; @file reads file contents.
  # The received arguments are unstable; a trial crashed with status 0xC0000005.
  skip "Known MSYS2 limitation: expansion depends on cwd and an earlier native trial crashed (0xC0000005)"
  stub mycommand 'for arg; do printf "<%s>\n" "$arg"; done'
  run native 'mycommand * {a,b} ~ @synthetic-response-file'
}

@test "Native shims are removed when a stub is verified" {
  stub mycommand ': :'
  [ -f "$BATS_MOCK_BINDIR/mycommand.exe" ]
  [ -f "$BATS_MOCK_BINDIR/mycommand.shim" ]
  [ ! -L "$BATS_MOCK_BINDIR/mycommand" ]
  run native 'mycommand'
  [ "$status" -eq 0 ]
  unstub mycommand
  [ ! -e "$BATS_MOCK_BINDIR/mycommand.exe" ]
  [ ! -e "$BATS_MOCK_BINDIR/mycommand.shim" ]
  [ ! -e "$BATS_MOCK_BINDIR/mycommand" ]
}

@test "Native callers preserve names ending in EXE" {
  stub 'native.EXE' 'for arg; do printf "<%s>\n" "$arg"; done'
  run native 'native.EXE "" plain "two words" "" C:\work\repo "C:\two words\repo\\" ""'
  [ "$status" -eq 0 ]
  [ "$output" == '<>
<plain>
<two words>
<>
<C:\work\repo>
<C:\two words\repo\>
<>' ]
  unstub native.EXE
  [ ! -e "$BATS_MOCK_BINDIR/native.EXE" ]
  [ ! -e "$BATS_MOCK_BINDIR/native.EXE.exe" ]
}

@test "Native callers find stubs with spaces and non-ASCII names" {
  stub 'my náme' 'for arg; do printf "<%s>\n" "$arg"; done'
  run native '"my náme" "" plain "two words" "" C:\work\repo "C:\two words\repo\\" ""'
  [ "$status" -eq 0 ]
  [ "$output" == '<>
<plain>
<two words>
<>
<C:\work\repo>
<C:\two words\repo\>
<>' ]
  unstub 'my náme'
}

@test "Native callers find stubs in a directory with spaces and non-ASCII characters" {
  BATS_MOCK_TMPDIR=$BATS_TEST_TMPDIR/'space dir á'
  BATS_MOCK_BINDIR=$BATS_MOCK_TMPDIR/bin
  PATH=$BATS_MOCK_BINDIR:$PATH
  stub mycommand 'for arg; do printf "<%s>\n" "$arg"; done'
  run native 'mycommand "" plain "two words" "" C:\work\repo "C:\two words\repo\\" ""'
  [ "$status" -eq 0 ]
  [ "$output" == '<>
<plain>
<two words>
<>
<C:\work\repo>
<C:\two words\repo\>
<>' ]
  unstub mycommand
}

@test "Native callers preserve stdin stdout stderr and exit status" {
  stub mycommand "'native arg' : cat; printf 'synthetic stderr' >&2; exit 42"
  # Synthetic binary stdin also tests that inherited stdout has no encoding/BOM conversion.
  printf 'synthetic stdin\0\n' > "$BATS_TEST_TMPDIR/input"
  local result=0
  native 'mycommand "native arg"' < "$BATS_TEST_TMPDIR/input" \
    > "$BATS_TEST_TMPDIR/output" 2> "$BATS_TEST_TMPDIR/error" || result=$?
  [ "$result" -eq 42 ]
  cmp "$BATS_TEST_TMPDIR/input" "$BATS_TEST_TMPDIR/output"
  printf 'synthetic stderr' > "$BATS_TEST_TMPDIR/expected-error"
  cmp "$BATS_TEST_TMPDIR/expected-error" "$BATS_TEST_TMPDIR/error"
  unstub mycommand
}

@test "Native calls consume incremental exact plans" {
  stub mycommand ': :'
  run native 'mycommand'
  [ "$status" -eq 0 ]
  stub mycommand ': :'
  run native 'mycommand'
  [ "$status" -eq 0 ]
  unstub mycommand
}

@test "Native arguments satisfy the same exact plan patterns as shell arguments" {
  stub mycommand "'C:\work\repo' 'plain' '' 'two words' : :"
  run native 'mycommand C:\work\repo plain "" "two words"'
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
