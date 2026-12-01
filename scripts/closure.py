"""Print the wheels a set of Pyodide packages needs, with their checksums, from a pyodide-lock.json.

Usage: closure.py <pyodide-lock.json> <package> [<package> ...]
Prints one "<sha256>  <file_name>" line per wheel of the packages and all their
dependencies (the format of `sha256sum -c`) and writes the lock file trimmed to them
as lock-subset.json in the current directory.
"""

import json
import sys


def closure(lock: dict, wanted: list[str]) -> list[str]:
    packages = lock["packages"]
    seen: list[str] = []
    stack = list(wanted)
    while stack:
        name = stack.pop()
        if name in seen:
            continue
        if name not in packages:
            sys.exit(f"unknown package: {name}")
        seen.append(name)
        stack.extend(packages[name].get("depends", []))
    return sorted(seen)


def main() -> None:
    with open(sys.argv[1], encoding="utf-8") as stream:
        lock = json.load(stream)
    names = closure(lock, sys.argv[2:])
    for name in names:
        package = lock["packages"][name]
        print(f"{package['sha256']}  {package['file_name']}")
    subset = {**lock, "packages": {name: lock["packages"][name] for name in names}}
    with open("lock-subset.json", "w", encoding="utf-8") as stream:
        json.dump(subset, stream, indent=1, sort_keys=True)


if __name__ == "__main__":
    main()
