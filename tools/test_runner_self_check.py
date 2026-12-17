"""Check test selection and failure reporting in actual headless runs."""
import subprocess
import sys
from pathlib import Path


def check(*args, code, required, forbidden=()):
    result = subprocess.run(
        [sys.argv[1], "--headless", "--path", ".", "--script", "tests/run_tests.gd", "--", *args],
        capture_output=True, text=True, timeout=60,
    )
    log = result.stdout + result.stderr
    forbidden += ("resources still in use at exit", "instances were leaked at exit")
    if (result.returncode != code or not all(marker in log for marker in required)
            or any(marker in log for marker in forbidden)):
        print(log)
        raise SystemExit(f"Unexpected runner result for {args} (exit {result.returncode}, expected {code})")
    return log


check("--self-test-runtime-error", code=1, required=(
    "FAIL  runtime_error.gd::test_exception_before_assertion",
    "FAIL  runtime_error.gd::test_deferred_engine_error",
    "2 tests, 2 failed",
    "Unexpected engine error:",
    "Deferred runner probe",
))
print("PASS: immediate and deferred errors fail their tests and playback is released")

for option, why in (
    ("--only=test_geo.gd,test_does_not_exist.gd", "Unknown test suite 'test_does_not_exist.gd'"),
    ("--only=", "--only needs a suite name"),
):
    check(option, code=2, required=(why, "ERROR No tests run"), forbidden=("PASS  ", "0 failed ----"))

selected = check("--only=test_geo.gd, test_clock.gd", "--only=test_geo.gd", code=0,
                 required=("PASS  test_clock.gd::", "PASS  test_geo.gd::", "0 failed ----"))
passed = [line for line in selected.splitlines() if line.startswith("PASS  ")]
if len(set(passed)) != len(passed):
    raise SystemExit("The same test ran more than once")
names = [line.split("::", 1)[0] for line in passed]
if set(names) != {"PASS  test_clock.gd", "PASS  test_geo.gd"} or names != sorted(names):
    raise SystemExit(f"Unexpected suite selection or order: {names}")
print("PASS: targeted runs reject missing suites and run each selected file in order")

# Optimized Python removes assert statements. The verifiers must still fail CI.
for script in ("test_replay_verifiers.py", "test_smoke_scenarios.py"):
    subprocess.run([sys.executable, "-O", str(Path(__file__).with_name(script))], check=True)
