"""Build from a deployment-only directory, with just awk on PATH."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from deployment import ROOT, PARTNERS, CAPABILITIES, compose


def main():
    forbidden = [
        path.relative_to(ROOT)
        for folder in [ROOT, *(ROOT / d for d in ("domains", "adapters"))]
        for path in folder.glob("*.py" if folder == ROOT else "**/*.py")
    ]
    assert not forbidden, forbidden

    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        shutil.copy(ROOT / "build_pg18.awk", root)
        for folder in ("domains", "domains/shared", "adapters"):
            (root / folder).mkdir()
            for path in (ROOT / folder).glob("*.sql"):
                shutil.copy(path, root / folder)
        (root / "awk").symlink_to(shutil.which("awk"))

        def run(*args):
            return subprocess.run(
                ["awk", "-f", "build_pg18.awk", *args],
                cwd=root, env={"PATH": temp}, capture_output=True, text=True,
            )

        modules = ("claims", *PARTNERS)
        entries = list((root / "domains").glob("*.sql")) + list((root / "adapters").glob("*.sql"))
        assert sorted(p.stem for p in entries) == sorted(modules)
        for fragment in (root / "domains/shared").glob("*.sql"):
            directive = "--@include domains/shared/" + fragment.name
            assert sum(directive in p.read_text().splitlines() for p in entries) >= 2, fragment
        full = run(*modules)
        assert full.returncode == 0, full.stderr
        assert full.stdout == compose(modules, CAPABILITIES)
        assert not re.search(r"^--@|@(owner|links|capabilities|product)\b", full.stdout, re.M)
        assert run("claims", "--capabilities").stdout == compose(["claims"], [])
        for args in [(), ("claims", "claims"), ("catalog", "--capabilities"),
                     ("claims", "--capabilities", "typo"), ("claims", "../tests"),
                     ("claims", "life"), ("claims", "general")]:
            result = run(*args)
            assert result.returncode and not result.stdout, args
        print("Isolated SQL assembly OK", len(modules), "modules, no Python on PATH")


if __name__ == "__main__":
    main()
