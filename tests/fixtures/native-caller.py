"""Synthetic native Windows invocations; Python uses the Windows CRT quoting rules."""
import os
import shutil
import subprocess
import sys

CASES = {
    "empty": [],
    "exact": [r"C:\work\repo", "plain", "", "two words"],
    "mixed": ["", "plain", "two words", "", r"C:\work\repo", "C:\\two words\\repo\\", ""],
    "quotes": ['a"b', '"', 'a\\"b', 'two \\" words', "it's literal", 'trailing \\'],
    "special": ["*", "?", "[abc]", "{a,b}", "~", "@README.md", "/unix/path", "--path=/unix/path"],
}


def expected(arguments):
    return b"".join(arg.encode("utf-8") + b"\0" for arg in arguments)


if sys.argv[1] == "--probe":
    script = os.path.join(os.environ["RUNNER_TEMP"], "bats-mock-print-arguments.bash")
    with open(script, "w", encoding="utf-8", newline="\n") as stream:
        stream.write('for arg; do printf "%s\\0" "$arg"; done\n')
    for mode in ["default", "noglob", "arg-conv-excl"]:
        env = dict(os.environ)
        if mode == "noglob":
            env["MSYS"] = "noglob"
        if mode == "arg-conv-excl":
            env["MSYS2_ARG_CONV_EXCL"] = "*"
        for name, arguments in CASES.items():
            result = subprocess.run([os.environ["BATS_MOCK_BASH"], script, *arguments], env=env, capture_output=True)
            print(mode, name, "PASS" if result.returncode == 0 and result.stdout == expected(arguments) else "FAIL", flush=True)
            print("  expected:", repr(expected(arguments)), flush=True)
            print("  received:", repr(result.stdout), "status:", result.returncode, "stderr:", repr(result.stderr), flush=True)
else:
    program, case = sys.argv[1:]
    arguments = ["native arg"] if case == "streams" else CASES[case]
    executable = shutil.which(program)
    if executable is None:
        raise SystemExit("Native caller cannot find " + program)
    result = subprocess.run([executable, *arguments], input=b"synthetic stdin\x00\n" if case == "streams" else None, capture_output=True)
    if case == "streams":
        assert result.returncode == 42, result
        assert result.stdout == b"synthetic stdin\x00\n", result
        assert result.stderr == b"synthetic stderr", result
        raise SystemExit(0)
    wanted = b"" if case == "exact" else expected(arguments)
    if result.returncode != 0 or result.stdout != wanted or result.stderr:
        print("expected:", repr(wanted))
        print("received:", repr(result.stdout), "status:", result.returncode, "stderr:", repr(result.stderr))
        raise SystemExit(1)
