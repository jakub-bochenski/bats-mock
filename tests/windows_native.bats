#!/usr/bin/env bats
# shellcheck disable=SC2016 # The stub evaluates these positional parameters.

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
  run python.exe "$BATS_TEST_DIRNAME/fixtures/native-caller.py" mycommand empty
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}

@test "A native caller preserves backslashes spaces and empty arguments" {
  stub mycommand 'for arg; do printf "%s\0" "$arg"; done'
  run python.exe "$BATS_TEST_DIRNAME/fixtures/native-caller.py" mycommand mixed
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}

@test "A native caller preserves literal quotes and backslashes before quotes" {
  stub mycommand 'for arg; do printf "%s\0" "$arg"; done'
  run python.exe "$BATS_TEST_DIRNAME/fixtures/native-caller.py" mycommand quotes
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}

@test "A native caller preserves glob response-file and Unix path arguments" {
  stub mycommand 'for arg; do printf "%s\0" "$arg"; done'
  run python.exe "$BATS_TEST_DIRNAME/fixtures/native-caller.py" mycommand special
  [ "$status" -eq 0 ]
  [ "$output" == '' ]
  unstub mycommand
}
