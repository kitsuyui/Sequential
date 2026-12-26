"""Generate deterministic test data without downloading sample archives."""

from pathlib import Path
import struct
import sys
import zipfile

root = Path(sys.argv[1])
with zipfile.ZipFile(root / "entries.cbz", "w") as archive:
    archive.writestr("deflate", b"z" * 150000, zipfile.ZIP_DEFLATED)
    archive.writestr("画像", bytes(range(256)) * 256)
    archive.writestr("empty", b"")

pages = root / "pages"
pages.mkdir()
width, height = 2048, 1024
size = width * height * 3
header = struct.pack("<2sIHHIIiiHHIIiiII", b"BM", size + 54, 0, 0, 54, 40, width, height,
                     1, 24, 0, size, 0, 0, 0, 0)
with zipfile.ZipFile(root / "pages.cbz", "w", zipfile.ZIP_DEFLATED) as archive:
    for i in range(6):
        page = pages / f"{i + 1}.bmp"
        page.write_bytes(header + bytes([i * 40, 150, 42]) * (width * height))
        archive.write(page, page.name)
