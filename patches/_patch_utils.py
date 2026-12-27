"""Shared atomic file patching, compile verification, and rollback helpers."""

from __future__ import annotations

import os
from pathlib import Path
import py_compile
import shutil
import tempfile

EXIT_APPLIED = 0
EXIT_FAILED = 1
EXIT_ALREADY_PATCHED = 10
EXIT_SKIPPED = 11

HA_SRC_ROOT = Path(
    os.environ.get("HA_LTS_SRC_ROOT", "/usr/src/homeassistant/homeassistant")
)


def is_dry_run() -> bool:
    """Return True if HA_LTS_DRY_RUN=1."""
    return os.environ.get("HA_LTS_DRY_RUN", "0") == "1"


def replace_exact_once(content: str, target: str, replacement: str, label: str) -> str:
    """Replace an exact unique block, raising ValueError if missing or ambiguous."""
    count = content.count(target)
    if count == 0:
        raise ValueError(f"Target anchor not found: {label}")
    if count > 1:
        raise ValueError(f"Target anchor matched {count} times (expected 1): {label}")
    return content.replace(target, replacement, 1)


def atomic_write_and_verify(path: Path, new_content: str) -> None:
    """Create .bak, write atomically via temp file + os.replace, and py_compile verify."""
    bak_path = path.with_suffix(path.suffix + ".ha-lts.bak")
    if not bak_path.exists():
        shutil.copy2(path, bak_path)

    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent)
    )
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(new_content)
        shutil.copymode(path, tmp_path)
        os.replace(tmp_path, path)
        py_compile.compile(str(path), doraise=True)
    except Exception:
        if tmp_path.exists():
            tmp_path.unlink(missing_ok=True)
        if bak_path.exists():
            shutil.copy2(bak_path, path)
        raise
