"""Run a replay leg without accepting evidence left behind by an earlier run."""
import subprocess
import tempfile
from pathlib import Path


def engine_error(lines):
    """Godot can log a failure and still exit successfully."""
    for line in lines:
        if (line.lstrip().startswith(("ERROR:", "FATAL:"))
                or "SCRIPT ERROR" in line or "Parse Error" in line):
            return line.strip()
    return None


def run_leg(command: list[str], target: Path, log: Path, *, timeout: int, flag: str = "--out") -> None:
    """Give the engine an unused filename, then publish a completed file beside the log."""
    with tempfile.TemporaryDirectory(dir=target.parent) as scratch:
        fresh = Path(scratch) / target.name
        with log.open("w", encoding="utf-8") as stream:
            try:
                result = subprocess.run([*command, f"{flag}={fresh}"], stdout=stream,
                                        stderr=subprocess.STDOUT, timeout=timeout)
            except subprocess.TimeoutExpired:
                raise SystemExit(f"{log.stem} timed out after {timeout}s. See {log}") from None
        if result.returncode:
            raise SystemExit(f"{log.stem} failed (exit {result.returncode}). See {log}")
        with log.open(encoding="utf-8", errors="replace") as stream:
            error = engine_error(stream)
            if error:
                raise SystemExit(f"{log.stem} reported {error}. See {log}")
        if not fresh.is_file() or not fresh.stat().st_size:
            raise SystemExit(f"{log.stem} produced no new data for {target.name}. See {log}")
        fresh.replace(target)
