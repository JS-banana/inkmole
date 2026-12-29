"""Measure the signed, nonpersistent Preview fixture. No live site, user library or screenshot."""
import json
import select
import subprocess
import sys
import time
from pathlib import Path

ROLES = (b"com.apple.WebKit.WebContent", b"com.apple.WebKit.Networking", b"com.apple.WebKit.GPU")


class InterruptedSample(Exception):
    """Discard a run that spans sleep or a stalled sampler."""


def cpu_seconds(value):
    seconds = 0.0
    for field in value.split(b":"):
        seconds = seconds * 60 + float(field)
    return seconds


def snapshot(app_pid=None):
    # WebKit XPC services are not children of the host. No command arguments are requested.
    result = {}
    for line in subprocess.check_output(["/bin/ps", "-axo", "pid=,rss=,time=,comm="]).splitlines():
        pid, rss, cpu, command = line.split(None, 3)
        role = command.split(b"/")[-1]
        if int(pid) == app_pid or role in ROLES:
            result[int(pid)] = (role, int(rss) / 1024, cpu_seconds(cpu))
    return result


def read_event(process):
    if not select.select([process.stdout], [], [], 35)[0]:
        raise TimeoutError("No response from the isolated window")
    line = process.stdout.readline()
    if not line.startswith(b"{"):
        raise RuntimeError("Failed preview measurement: " + line[:100].decode("utf-8", "replace"))
    return json.loads(line)


def measure(binary, scenario, browse, seconds):
    before = snapshot()
    args = [str(binary), "--measure-workspace", scenario, str(seconds)]
    if browse:
        args.append("--browse-only")
    start = time.monotonic()
    wall = time.time()
    with subprocess.Popen(args, stdout=subprocess.PIPE, bufsize=0) as process:
        try:
            values = read_event(process)
            values["launch"] = 1000 * (time.monotonic() - start)
            values.update(read_event(process))
            first = snapshot(process.pid)
            t0 = time.monotonic()
            time.sleep(seconds)
            last = snapshot(process.pid)
            interval = time.monotonic() - t0
            values.update(read_event(process))
            if process.wait(timeout=15) != 0:
                raise RuntimeError("Preview exited abnormally")
            if abs(interval - seconds) > 0.75:
                raise InterruptedSample("Unexpected idle interval")
        finally:
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=10)
            if abs((time.time() - wall) - (time.monotonic() - start)) > 1.0:
                raise InterruptedSample("Wall and monotonic durations diverged")

    time.sleep(0.6)
    after = snapshot()
    candidates = (last.keys() & first.keys()) - before.keys() - after.keys() - {process.pid}
    groups = [{pid for pid in candidates if first[pid][0] == last[pid][0] == role} for role in ROLES]
    counts = [len(group) for group in groups]

    def cpu(pid):
        return (last[pid][2] - first[pid][2]) * 100 / interval

    values.update(mainRSS=last[process.pid][1], mainCPU=cpu(process.pid),
                  mainGrowth=last[process.pid][1] - first[process.pid][1], idleSeconds=interval)
    if counts[0] == values["pages"] and all(counts) and all(cpu(pid) >= 0 for pid in candidates):
        pids = set.union(*groups) | {process.pid}
        values.update(totalRSS=sum(last[pid][1] for pid in pids), totalCPU=sum(cpu(pid) for pid in pids),
                      totalGrowth=sum(last[pid][1] - first[pid][1] for pid in pids))
    return dict(scenario=scenario, policy="off" if browse else "sample", helpers=counts,
                **{key: round(value, 3) for key, value in values.items()})


if __name__ == "__main__":
    executable, duration, runs = sys.argv[1:]
    binary = Path(executable).resolve()
    if binary.name != "InkmolePreview" or not (2 <= int(duration) <= 3600 and 1 <= int(runs) <= 10):
        raise SystemExit("Use the Preview executable, 2–3600 seconds, 1–10 repetitions.")
    print("Synthetic workspace. Times in ms except idleSeconds. CPU % of one core. RSS MiB.")
    print("XPC counts are estimates in WebContent/Networking/GPU order. Absent totals are unattributed.")
    for run in range(int(runs)):
        for scenario in ("single", "resident", "pair", "lookup"):
            for browse in ((True, False) if run % 2 == 0 else (False, True)):
                for attempt in range(3):
                    try:
                        result = measure(binary, scenario, browse, int(duration))
                    except InterruptedSample as error:
                        print("DISCARD", scenario, str(error), file=sys.stderr, flush=True)
                        if attempt == 2:
                            raise
                        time.sleep(1)
                    else:
                        print(json.dumps(dict(run=run + 1, **result), sort_keys=True), flush=True)
                        break
