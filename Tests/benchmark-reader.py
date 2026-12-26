"""Measure isolated archive reads including process startup on macOS."""

import os
from pathlib import Path
import statistics
import struct
import subprocess
import sys
import time
import zipfile

reader, scratch = sys.argv[1:]
archive = Path(scratch) / "bench.cbz"
size = 4096 * 4096 * 3
header = struct.pack("<2sIHHIIiiHHIIiiII", b"BM", size + 54, 0, 0, 54, 40,
                     4096, 4096, 1, 24, 0, size, 0, 0, 0, 0)
with zipfile.ZipFile(archive, "w", zipfile.ZIP_STORED) as z:
    z.writestr("page.bmp", header + bytes(range(256)) * (size // 256))
subprocess.run([reader, "test", archive], check=True)
results = {"baseline": [], "bounded": []}
for trial in range(12):
    for mode in (results if trial % 2 == 0 else reversed(results)):
        start = time.monotonic()
        with subprocess.Popen([reader, mode, archive], stdout=subprocess.DEVNULL) as process:
            _, status, usage = os.wait4(process.pid, 0)
            elapsed = time.monotonic() - start
            process.returncode = os.waitstatus_to_exitcode(status)
            if process.returncode:
                raise SystemExit(f"{mode} failed")
        if trial >= 2:
            results[mode].append((elapsed * 1000, usage.ru_maxrss / 1048576))

for mode, samples in results.items():
    elapsed, peak = map(statistics.median, zip(*samples))
    print(f"{mode} median of 10 runs: {elapsed:.1f} ms, {peak:.1f} MiB peak RSS")
