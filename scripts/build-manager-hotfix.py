"""Build the current portrait manager against the previous official release inventory."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import tempfile
from contextlib import nullcontext
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[1]
VERSION = "2.2.7"
PREVIOUS = "2.2.6"
BUILD = "26844506"
NAME = f"ZhaoHuoPortraitManager-v{VERSION}-win-x64"
BASE = f"verification/history-v{PREVIOUS}/ReleaseManifest.json"
BASE_SHA256 = "2ACDC2E8CB8146AEEBB715874C1F5F6C822266008669791B5021F70A80B221B1"
UPDATE_REPORT = f"verification/package-updater-tests-v{VERSION}.json"
COFFEE_REPORT = f"verification/coffee-companion-v{VERSION}.json"
COFFEE_RUNTIME = f"verification/coffee-runtime-v{VERSION}.json"
COFFEE_TEST = "tests/Test-CoffeeCompanion.ps1"
COFFEE_MODULE = "installer/CoffeeCompanion.ps1"
INSTALLER_CHANGES = {
    "installer/ZhaoHuoInstaller.psm1", "installer/CharacterManager.ps1",
    "installer/CharacterState.ps1", "installer/CharacterTransactions.ps1",
}
VERSION_FILES = ("VariantCatalog.json", "installer/CharacterCatalog.ps1")
CHANGED = {
    "CHANGELOG.md", "README.md", "docs/小包更新.md", "docs/形象管理器安装指南.md",
    "docs/角色管理器常见问题.md", "verification/README.md",
    "scripts/Build-Release.ps1", "scripts/build-manager-hotfix.py", "scripts/CharacterReleaseRules.ps1",
    "updates/Update-Manager.ps1", "updates/先看这里.txt", "updates/tests/Test-UpdateManager.ps1",
    *INSTALLER_CHANGES, *VERSION_FILES,
}
ADDED = {
    BASE, UPDATE_REPORT, COFFEE_REPORT, COFFEE_RUNTIME, COFFEE_TEST, COFFEE_MODULE, f"docs/release-notes-v{VERSION}.md",
}


def digest(data):
    return hashlib.sha256(data).hexdigest().upper()


def source_bytes(name):
    path = ROOT / name
    if not path.resolve().is_relative_to(ROOT) or path.is_symlink():
        raise ValueError(f"Unexpected source path: {name}")
    return path.read_bytes()


def checked_report(name, required, count_field):
    report = json.loads(source_bytes(name))
    if report["Passed"] is not True or report[count_field] < 1:
        raise ValueError(f"Regression checks did not pass: {name}")
    if report["CodeHashAlgorithm"] != "SHA256-UTF8-noBOM-LF-v1":
        raise ValueError(f"Unknown code-hash format: {name}")
    entries = report["CodeHashes"]
    hashes = entries if isinstance(entries, dict) else {row["Path"]: row["Sha256"] for row in entries}
    if not required.issubset(hashes):
        raise ValueError(f"Regression report is missing tested files: {name}")
    for file, expected in hashes.items():
        source = source_bytes(file).decode("utf-8-sig").replace("\r\n", "\n").replace("\r", "\n")
        if digest(source.encode()) != expected.upper():
            raise ValueError(f"Code changed after testing: {file}")
    return {"Path": name, "SHA256": digest(source_bytes(name)), count_field: report[count_field]}


def frozen_bytes(name, data, expected):
    if digest(data) == expected:
        return data
    # Git checkouts on different platforms can apply different text endings.
    if name == "LICENSE" or Path(name).suffix.lower() in {".ps1", ".psm1", ".cmd", ".md", ".py", ".json", ".cs", ".txt", ".tsv"}:
        lf = data.replace(b"\r\n", b"\n")
        for candidate in (lf, lf.replace(b"\n", b"\r\n")):
            if digest(candidate) == expected:
                return candidate
    raise ValueError(f"File differs from the verified v{PREVIOUS} release: {name}")


def package_bytes(name, original):
    data = source_bytes(name)
    if name in original and name not in CHANGED:
        return frozen_bytes(name, data, original[name])
    if name in VERSION_FILES:
        old = frozen_bytes(name, data.replace(VERSION.encode(), PREVIOUS.encode()), original[name])
        return old.replace(PREVIOUS.encode(), VERSION.encode())
    if name.startswith("verification/") and name.endswith(".json"):
        return data
    lf = data.replace(b"\r\n", b"\n")
    return lf.replace(b"\n", b"\r\n") if Path(name).suffix.lower() in {".ps1", ".psm1", ".cmd"} else lf


def build(output, check_only):
    baseline_bytes = source_bytes(BASE)
    if digest(baseline_bytes) != BASE_SHA256:
        raise ValueError(f"The pinned v{PREVIOUS} release inventory changed.")
    baseline = json.loads(baseline_bytes)
    original = {row["Path"]: row["SHA256"] for row in baseline["Files"]}
    if baseline["Version"] != PREVIOUS or ADDED.intersection(original) or not CHANGED.issubset(original):
        raise ValueError("The baseline and the hotfix file list disagree.")
    for name in VERSION_FILES:
        data = source_bytes(name)
        if data.count(VERSION.encode()) != 1:
            raise ValueError(f"Unexpected version metadata: {name}")
        frozen_bytes(name, data.replace(VERSION.encode(), PREVIOUS.encode()), original[name])
    updater = checked_report(UPDATE_REPORT, {
        "updates/Update-Manager.ps1", "updates/tests/Test-UpdateManager.ps1", "updates/双击更新管理器.cmd",
    }, "AssertionCount")
    coffee = checked_report(COFFEE_REPORT, INSTALLER_CHANGES | {COFFEE_MODULE, COFFEE_TEST}, "TestCount")
    runtime_bytes = source_bytes(COFFEE_RUNTIME)
    if json.loads(runtime_bytes)["Passed"] is not True:
        raise ValueError("Coffee Companion runtime verification did not pass.")
    coffee_runtime = {"Path": COFFEE_RUNTIME, "SHA256": digest(runtime_bytes)}
    if updater["AssertionCount"] < 58:
        raise ValueError("Incomplete regression coverage for the six supported upgrade sources.")

    # All game fingerprints, fixed resources, runtime DLLs and earlier evidence are
    # locked by the previous manifest. Only its installer and package metadata change.
    groups = baseline["KnownGameFingerprintGroups"]
    compat = baseline["CompatibilityCheck"]
    if groups[-1]["BuildId"] != BUILD or compat["Baselines"][-1]["BuildIds"] != [BUILD]:
        raise ValueError("Unexpected game compatibility baseline.")
    previous_runtime = baseline["Validation"]["GameRuntime"]
    runtime = json.loads(source_bytes(previous_runtime["Path"]))
    if (previous_runtime["SHA256"] != original[previous_runtime["Path"]]
            or runtime["PackageVersion"] != PREVIOUS or str(runtime["GameBuildId"]) != BUILD
            or runtime["CatalogSha256"] != baseline["Catalog"]["SHA256"]
            or runtime["PluginSha256"] != baseline["SharedPluginFiles"][0]["Sha256"]
            or runtime["Passed"] is not True or runtime["ActualGameRun"] is not True):
        raise ValueError("The historical runtime report does not match its original package.")
    paths = sorted(set(original) | ADDED)
    archive = output / (NAME + ".zip")
    if not check_only:
        output.mkdir(parents=True, exist_ok=True)
        if archive.exists() or Path(str(archive) + ".sha256").exists():
            raise FileExistsError(archive)
    with tempfile.TemporaryDirectory(dir=output if not check_only else None) as tmp:
        tmpzip = Path(tmp) / "release.zip"
        with (nullcontext() if check_only else ZipFile(tmpzip, "x", ZIP_DEFLATED, compresslevel=6)) as zipped:
            def write(name, data):
                if zipped is not None:
                    zipped.writestr(f"{NAME}/{name}", data)

            entries = []
            for name in paths:
                data = package_bytes(name, original)
                entries.append({"Path": name, "SHA256": digest(data), "Bytes": len(data)})
                write(name, data)
            manifest = {key: baseline[key] for key in (
                "Package", "RuntimeVersion", "Platform", "SteamAppId", "DefaultCharacterId",
                "CatalogSchemaVersion", "InstallationSchemaVersion", "Characters", "Variants",
                "PortraitCount", "SharedPluginFiles",
            )}
            manifest.update({
                "Version": VERSION, "Catalog": {"Path": "VariantCatalog.json", "SHA256": digest(package_bytes("VariantCatalog.json", original))},
                "KnownGameFingerprintGroups": groups, "CompatibilityCheck": compat,
                "Validation": {"OfflineUpdater": updater, "CoffeeCompanion": coffee, "CoffeeRuntime": coffee_runtime},
                "HistoricalValidation": {
                    "Version": PREVIOUS, "Manifest": BASE, "SHA256": BASE_SHA256,
                    "GameRuntime": previous_runtime,
                    "Scope": "Steam game testing was performed on v2.2.6. The game fingerprints, portrait art, "
                             "layouts and runtime plugin are unchanged. See CoffeeRuntime for the v2.2.7 tests.",
                },
                "Files": entries,
            })
            manifest_bytes = (json.dumps(manifest, ensure_ascii=False, indent=2) + "\n").encode()
            write("ReleaseManifest.json", manifest_bytes)
            sums = {row["Path"]: row["SHA256"] for row in entries}
            sums["ReleaseManifest.json"] = digest(manifest_bytes)
            write("SHA256SUMS.txt", "".join(f"{sums[n]}  {n}\n" for n in sorted(sums)).encode())
        if not check_only:
            with tmpzip.open("rb") as stream:
                checksum = hashlib.file_digest(stream, "sha256").hexdigest().upper()
            # Windows rename refuses to overwrite a target produced by another build.
            os.rename(tmpzip, archive)
            with Path(str(archive) + ".sha256").open("x", encoding="ascii") as stream:
                stream.write(f"{checksum}  {archive.name}\n")
    return {"Status": "passed", "Version": VERSION, "Files": len(paths),
            "Characters": manifest["Characters"], "CustomVariants": len(manifest["Variants"]),
            "PortraitCount": manifest["PortraitCount"], "ManifestSHA256": digest(manifest_bytes),
            "NoOutputWritten": check_only, "Archive": None if check_only else str(archive)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--check-only", action="store_true")
    args = parser.parse_args()
    print(json.dumps(build(args.output, args.check_only)))
