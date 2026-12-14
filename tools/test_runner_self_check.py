"""Check that the headless runner catches both immediate and deferred failures."""
import subprocess, sys
result = subprocess.run([sys.argv[1], "--headless", "--path", ".", "--script", "tests/run_tests.gd", "--", "--self-test-runtime-error"], capture_output=True, text=True, timeout=60)
log = result.stdout + result.stderr
required = (
    "FAIL  runtime_error.gd::test_exception_before_assertion",
    "FAIL  runtime_error.gd::test_deferred_engine_error",
    "2 tests, 2 failed",
    "Unexpected engine error:",
    "Deferred runner probe",
)
if result.returncode != 1 or not all(marker in log for marker in required):
    print(log)
    raise SystemExit("Runner self-check missed an immediate or deferred error")
if "resources still in use at exit" in log or "instances were leaked at exit" in log:
    print(log)
    raise SystemExit("Test runner left resources or objects in use after a failure")
print("PASS: immediate and deferred errors fail their tests and playback is released")
