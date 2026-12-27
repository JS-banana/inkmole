"""Run from the project root after make build, passing the Electron executable."""
import select
import subprocess
import sys
import time
from contextlib import contextmanager
from pathlib import Path
from tempfile import TemporaryDirectory


@contextmanager
def launch(command, env=None):
    with subprocess.Popen(command, stdout=subprocess.PIPE, env=env) as process:
        try:
            if not select.select([process.stdout], [], [], 20)[0]:
                raise TimeoutError("No startup signal")
            yield process, process.stdout.readline().strip()
        finally:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()


def snapshot():
    result = {}
    for row in subprocess.check_output(["/bin/ps", "-axo", "pid=,ppid=,rss=,comm="]).splitlines():
        pid, parent, rss, name = row.split(None, 3)
        result[int(pid)] = int(parent), int(rss), name.split(b"/")[-1]
    return result


def measure(engine, pages, port, electron):
    with TemporaryDirectory(dir=Path(".build").resolve()) as directory:
        env = dict(PATH="/usr/bin:/bin", HOME=directory, TMPDIR=directory + "/")
        if engine == "Swift":
            cmd = [".build/AmberKeeperValidation.app/Contents/MacOS/AmberKeeperValidation", "compare"]
        else:
            cmd = [electron, "--user-data-dir=" + directory, str(Path(__file__).with_name("electron.cjs"))]
        before = snapshot()
        start = time.monotonic()
        with launch([*cmd, port, str(pages)], env) as (app, line):
            elapsed = (time.monotonic() - start) * 1000
            if line != b"READY":
                raise RuntimeError(f"{engine} {pages} pages failed to load")
            time.sleep(1)
            sample = snapshot()
            if app.wait(timeout=10) != 0:
                raise RuntimeError(f"{engine} exited abnormally")

        if engine == "Swift":
            # WebKit XPC services are not child processes. Filter both ends of the run.
            time.sleep(0.5)
            candidates = sample.keys() - before.keys() - snapshot().keys()
            groups = [
                {pid for pid in candidates if sample[pid][2] == b"com.apple.WebKit." + role}
                for role in (b"WebContent", b"Networking", b"GPU")
            ]
            helpers = set.union(*groups)
            counts = "/".join(str(len(group)) for group in groups)
            valid = len(groups[0]) == pages and bool(groups[1]) == bool(groups[2]) == bool(pages)
        else:
            helpers = set()
            while True:
                children = {pid for pid, (parent, _, _) in sample.items() if parent in helpers or parent == app.pid}
                if children == helpers:
                    break
                helpers = children
            counts = str(len(helpers))
            valid = sum(sample[p][2].endswith(b"(Renderer)") for p in helpers) == pages
        main = sample[app.pid][1] / 1024
        combined = main + sum(sample[p][1] for p in helpers) / 1024
        estimate = f"{combined:.1f}" if valid else "n/a"
        print(f"{engine} {pages} {elapsed:.0f} {main:.1f} {counts} {estimate}", flush=True)


if __name__ == "__main__":
    _, executable = sys.argv
    print("RSS MiB at READY + 1s. Sums double-count shared pages. Swift XPC attribution is estimated.")
    print("engine pages ready_ms main_RSS helpers(content/network/GPU or descendants) estimated_sum_RSS")
    with launch([".build/amberkeeper-origin", "Validation/WebKit/Chat.html"]) as (_, line):
        port = str(int(line))
        for count in (0, 1, 3, 5):
            for name in ("Swift", "Electron"):
                measure(name, count, port, executable)
