from concurrent.futures import ThreadPoolExecutor
import sys
from pathlib import Path


def _read_fragment(fragment: Path) -> str:
    return fragment.read_text(encoding="utf-8") + "\n"


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit("usage: merge_ru_names.py <header> <fragments-dir> <output>")

    header, fragments, output = map(Path, sys.argv[1:4])
    if not header.is_file():
        sys.exit(f"merge_ru_names.py: header not found: {header}")

    output.parent.mkdir(parents=True, exist_ok=True)
    tmp = output.with_suffix(output.suffix + ".tmp")
    files = sorted(fragments.rglob("*.toml"))
    parts = [header.read_text(encoding="utf-8")]
    with ThreadPoolExecutor(max_workers=32) as executor:
        parts.extend(executor.map(_read_fragment, files))
    tmp.write_text("".join(parts), encoding="utf-8")
    tmp.replace(output)
