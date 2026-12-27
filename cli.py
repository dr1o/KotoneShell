"""
Fast IPC CLI for P3R Kotone Shell.
Usage:
    python cli.py toggle searchapp
    python cli.py open searchapp
    python cli.py close searchapp
    python cli.py darkhour
    python cli.py quit
"""
from __future__ import annotations

import sys
from backend.ipc import send_ipc_command


def main() -> int:
    cmd = " ".join(sys.argv[1:]).strip() or "toggle searchapp"
    ok = send_ipc_command(cmd, timeout_ms=500)
    if not ok:
        print("P3R Kotone Shell daemon is not running.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
