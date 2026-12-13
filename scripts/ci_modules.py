"""CI pilote : graphe des cibles réelles et contrôles Swift autonomes."""
import argparse
import fnmatch
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
# Les dépendances désignent les cibles amont, pas les dossiers métier.
# L'application est encore une seule cible Xcode : aucun test UI n'est exclu.
RULES = {
    "quality": ("Sidenotes/Services/QualitySupport.swift", "Sidenotes/Services/Quality/*",
                "Sidenotes/Services/PageLayoutIndex.swift", "tests/QualityChecks/*"),
    "share": ("Sidenotes/Services/ShareCrypto.swift", "tests/ShareChecks/*", "tests/vectors/*"),
    "release": ("scripts/release_metadata.py", "scripts/test_release_metadata.py",
                "scripts/check_app_icons.py"),
    "partition": ("UITests/*", "InkTests/*", "scripts/ui_test_shards.py",
                  "scripts/test_ui_test_shards.py", ".github/workflows/ui-tests.yml"),
    "app": ("Sidenotes/*", "project.yml", "scripts/render_app_icons.swift",
            "docs/design/approved/knowledge-flow-palettes.json"),
    "ipa": (".github/workflows/build-ipa.yml",),
    "simulator": (".github/workflows/ui-tests.yml",),
    "mac": (".github/workflows/build-mac.yml",),
    "pc": ("pc/*", "scripts/pc/*", "docs/design/PARTAGE_PC.md",
           ".github/workflows/build-pc.yml"),
}
DEPENDS = {
    "app": {"quality", "share"},
    "ipa": {"app", "release"},
    "simulator": {"app", "partition"},
    "mac": {"app"},
    "pc": {"share"},
}
DOC_ONLY = ("README.md", "docs/TESTS.md", "docs/memory/*", "docs/CI_MODULES.md")
SWIFT = {
    "quality": ("Sidenotes/Services/QualitySupport.swift", "Sidenotes/Services/PageLayoutIndex.swift",
                "tests/QualityChecks/main.swift"),
    "share": ("Sidenotes/Services/ShareCrypto.swift", "tests/ShareChecks/main.swift"),
}


def impact(paths, force_full=False):
    selected, unknown = set(), []
    for path in sorted(set(paths)):
        matches = {target for target, patterns in RULES.items()
                   if any(fnmatch.fnmatchcase(path, p) for p in patterns)}
        if matches:
            selected.update(matches)
        elif not any(fnmatch.fnmatchcase(path, p) for p in DOC_ONLY):
            unknown.append(path)
    if force_full or unknown:
        selected = set(RULES)
    else:
        while True:
            expanded = selected | {target for target, deps in DEPENDS.items()
                                   if deps & selected}
            if expanded == selected:
                break
            selected = expanded
    return {"targets": sorted(selected), "unknown": unknown,
            "full": bool(force_full or unknown)}


def changed_paths(base, root=ROOT):
    # --no-renames garantit que les chemins source ET destination sont analysés.
    ancestor = subprocess.check_output(
        ["git", "merge-base", base, "HEAD"], cwd=root, text=True).strip()
    if not ancestor:
        raise ValueError("Base de comparaison absente")
    raw = subprocess.check_output(
        ["git", "diff", "--no-renames", "--name-only", "-z", ancestor, "HEAD", "--"],
        cwd=root)
    return [p.decode("utf-8", errors="strict") for p in raw.split(b"\0") if p]


def swift_sources(target, root=ROOT):
    sources = list(SWIFT[target])
    if target == "quality":
        sources += sorted(p.relative_to(root).as_posix()
                          for p in (root / "Sidenotes/Services/Quality").glob("*.swift"))
    return sources


def fingerprint(target, root=ROOT, toolchain=()):
    # Les vecteurs sont aussi des entrées du test (même s'ils ne sont pas compilés).
    files = swift_sources(target, root) + ["scripts/ci_modules.py"]
    if target == "share":
        files.append("tests/vectors/share-v1.json")
    digest = hashlib.sha256()
    for part in ("sidenotes-module-v1", target, *toolchain):
        digest.update(part.encode("utf-8") + b"\0")
    for name in sorted(files):
        digest.update(name.encode("utf-8") + b"\0")
        digest.update(hashlib.sha256((root / name).read_bytes()).digest())
    return digest.hexdigest()


def native_toolchain():
    return (platform.machine(), platform.mac_ver()[0],
            os.environ.get("ImageOS", ""), os.environ.get("ImageVersion", ""),
            *(subprocess.check_output(cmd, text=True).strip() for cmd in (
                ["xcodebuild", "-version"],
                ["xcrun", "swiftc", "--version"],
                ["xcrun", "--sdk", "macosx", "--show-sdk-build-version"],
            )))


def run_native(target, cache_dir, fresh=False):
    executable = cache_dir / target / "check"
    executable.parent.mkdir(parents=True, exist_ok=True)
    start = time.monotonic()
    compiled = fresh or not executable.is_file() or not os.access(executable, os.X_OK)
    if compiled:
        # -O pour les contrôles purs : même optimisation que l'app (scénarios RG-152 rapides).
        optimize = ["-O"] if target == "quality" else []
        subprocess.run(["xcrun", "swiftc", *optimize, *swift_sources(target), "-o", str(executable)],
                       cwd=ROOT, check=True)
    compile_seconds = time.monotonic() - start
    start = time.monotonic()
    subprocess.run([str(executable.resolve())], cwd=ROOT, check=True)
    test_seconds = time.monotonic() - start
    result = (f"{target}: compilation={'oui' if compiled else 'cache exact'} "
              f"({compile_seconds:.2f} s), tests={test_seconds:.2f} s")
    print(result, flush=True)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(result + "\n\n")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=("plan", "key", "run"))
    parser.add_argument("--base", default="origin/main")
    parser.add_argument("--full", action="store_true")
    parser.add_argument("--target", choices=SWIFT)
    parser.add_argument("--cache-dir", type=Path)
    parser.add_argument("--fresh", action="store_true")
    args = parser.parse_args()
    if args.command == "plan":
        try:
            result = impact([] if args.full else changed_paths(args.base), args.full)
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            result = impact([], True)
            result["fallback"] = str(error)
        print(json.dumps(result, ensure_ascii=True, separators=(",", ":")))
    elif not args.target:
        parser.error("--target requis")
    elif args.command == "key":
        print(fingerprint(args.target, toolchain=native_toolchain()))
    elif args.cache_dir is None:
        parser.error("--cache-dir requis")
    else:
        run_native(args.target, args.cache_dir, args.fresh)


if __name__ == "__main__":
    main()
