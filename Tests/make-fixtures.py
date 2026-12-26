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

with zipfile.ZipFile(root / "commented.cbz", "w") as archive:
    entry = zipfile.ZipInfo("画像 #1%.bmp")
    entry.comment = "表紙 #1".encode("utf-8")
    archive.writestr(entry, (pages / "1.bmp").read_bytes(), zipfile.ZIP_DEFLATED)

with zipfile.ZipFile(root / "mixed.cbz", "w", zipfile.ZIP_DEFLATED) as archive:
    archive.writestr("00.txt", "Non-image before the first page")
    archive.write(pages / "1.bmp", "01.bmp")
    archive.write(pages / "2.bmp", "02/01.bmp")
    archive.writestr("02/02.txt", "Non-image inside a folder")
    archive.write(pages / "3.bmp", "02/03.bmp")
    archive.write(pages / "4.bmp", "03.bmp")
    archive.writestr("04.txt", "Non-image between pages")
    archive.write(pages / "5.bmp", "05.bmp")

# Keep insertion order distinct from both numeric and lexicographic order.
numbered = root / "numbered"
numbered.mkdir()
with zipfile.ZipFile(root / "numbered.cbz", "w", zipfile.ZIP_DEFLATED) as archive:
    for i, suffix in enumerate(("10", "01", "2", "1", "11", "001"), 1):
        page = numbered / f"画像{suffix}.bmp"
        page.write_bytes((pages / f"{i}.bmp").read_bytes())
        archive.write(page, page.name)
