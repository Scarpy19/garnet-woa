#!/usr/bin/env python3
"""Export the classified live Mu tree without modifying it."""
import argparse
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
LIVE = ROOT / "sources/Mu-Silicium-v4.1"
KEP = "Silicon/Silicium/SiliciumPkg/Library/KernelErrataPatcherLib/"
GROUPS = {
    "Mu-Silicium": {
        "0001-kernel-errata-and-pil": [
            KEP + n for n in ("KernelErrataPatcherLib.c", "KernelErrataPatcherLib.h",
                              "KernelErrataPatcherLib.inf", "MemoryAttribute.c", "Winload.c")
        ] + ["Silicon/Silicium/SiliciumPkg/Include/Library/KernelErrataPatcherLib.h",
             "Silicon/Qualcomm/QcomPkg/Library/ErrataPatchesLib/ErrataPatchesLib.c"],
        "0002-boot-manager": [
            "Silicon/Silicium/SiliciumPkg/Library/BootManagerLib/BootManager.c",
            "Silicon/Silicium/SiliciumPkg/Library/BootManagerLib/BootManagerLib.inf",
            "Silicon/Silicium/SiliciumPkg/SiliciumPkg.dsc.inc"],
        "0003-garnet-platform": [
            "Platforms/Xiaomi/garnetPkg/Include/APRIORI.inc",
            "Platforms/Xiaomi/garnetPkg/Include/DXE.inc",
            "Platforms/Xiaomi/garnetPkg/Library/MemoryMapLib/MemoryMapLib.c",
            "Platforms/Xiaomi/garnetPkg/garnet.dsc",
            "Platforms/Xiaomi/garnetPkg/garnet.fdf"],
        "0012-garnet-phy-gate": ["Platforms/Xiaomi/garnetPkg/garnet.dsc"],
        "0021-gic-routine-registers": [
            "Silicon/Qualcomm/QcomPkg/Library/ErrataPatchesLib/ShellCode.h"],
        "0022-hyp-reserved-ram": [
            "Platforms/Xiaomi/garnetPkg/Library/MemoryMapLib/MemoryMapLib.c"],
    },
    "Mu_Basecore": {
        "0001-arm-timers": [
            "ArmPkg/Library/ArmGenericTimer" + kind + "CounterLib/ArmGenericTimer" + kind + "CounterLib." + ext
            for kind in ("Phy", "Virt") for ext in ("c", "inf")],
        "0002-boot-menu": [
            "MdeModulePkg/Application/BootManagerMenuApp/BootManagerMenu.c",
            "MdeModulePkg/Application/BootManagerMenuApp/BootManagerMenu.h"],
        "0003-usb-tpl": ["MdeModulePkg/Bus/Usb/UsbBusDxe/UsbBus.h"],
        "0004-runtime-variables": [
            "SecurityPkg/Library/AuthVariableLib/AuthService.c",
            "SecurityPkg/Library/AuthVariableLib/AuthVariableLib.inf"],
        "0005-xhci-mu": [
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c",
            "MdeModulePkg/Bus/Pci/XhciDxe/XhciSched.c",
            "MdeModulePkg/Bus/Pci/XhciDxe/XhciSched.h"],
        "0006-usb-ok-line": ["MdeModulePkg/Bus/Usb/UsbBusDxe/UsbEnumer.c"],
        "0007-xhci-hub-slot-retry": [
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c",
            "MdeModulePkg/Bus/Pci/XhciDxe/XhciSched.c",
            "MdeModulePkg/Bus/Pci/XhciDxe/XhciSched.h"],
        "0008-xhci-keep-pending-slot": [
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c",
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.h",
            "MdeModulePkg/Bus/Pci/XhciDxe/XhciSched.c"],
        "0009-xhci-root-reset-fallback-dwc3-quirks": [
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c",
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.h"],
        "0010-xhci-root-reset-retry": ["MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c"],
        "0011-xhci-hsphy-tune": [
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c",
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.h",
            "MdeModulePkg/Bus/Pci/XhciDxe/XhciDxe.inf"],
        "0012-garnet-phy-gate": [
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c",
            "MdeModulePkg/Bus/Pci/XhciDxe/XhciDxe.inf",
            "MdeModulePkg/MdeModulePkg.dec"],
        "0013-root-reset-safety": ["MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c"],
        "0014-pending-state-safety": [
            "MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c",
            "MdeModulePkg/Bus/Pci/XhciDxe/XhciSched.c"],
        "0015-xhci-ack-fallback-reset": ["MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c"],
        "0016-xhci-parent-lifetime": ["MdeModulePkg/Bus/Pci/XhciDxe/XhciSched.c"],
        "0017-xhci-reset-speed-checks": ["MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c"],
        "0018-xhci-fatal-retry": ["MdeModulePkg/Bus/Pci/XhciDxe/XhciSched.c"],
        "0019-xhci-pending-portsc": ["MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c"],
        "0020-xhci-hub-port-14": ["MdeModulePkg/Bus/Pci/XhciDxe/XhciSched.c"],
        "0021-xhci-release-hsphy": ["MdeModulePkg/Bus/Pci/XhciDxe/Xhci.c"],
        "0022-usb-no-ss-retry": [
            "MdeModulePkg/Bus/Usb/UsbBusDxe/UsbBus.h",
            "MdeModulePkg/Bus/Usb/UsbBusDxe/UsbBusDxe.inf",
            "MdeModulePkg/Bus/Usb/UsbBusDxe/UsbEnumer.c"],
    },
    "Binaries": {"0001-pil-config": ["garnet/RawFiles/uefipil.cfg"]},
}
USB = "garnet/QcomPkg/Drivers/UsbConfigDxe/UsbConfigDxe.efi"
XHCI_EMUL = "garnet/QcomPkg/Drivers/XhciPciEmulationDxe/XhciPciEmulationDxe.efi"
BINARIES = ((USB, "usb-host.json"), (XHCI_EMUL, "xhci-emul.json"))
TABLE = "Silicium-ACPI/Platforms/Xiaomi/garnet"
REV = "6b3d90b79e191e08171bfedd3980234a7e49d340"


def run(cmd, cwd=LIVE, env=None, input=None):
    return subprocess.run(cmd, cwd=cwd, env=env, input=input, check=True,
                          stdout=subprocess.PIPE).stdout


def sha(data):
    return hashlib.sha256(data).hexdigest()


def classified():
    result = {}
    repo = None
    for line in (HERE / "CLASSIFICATION.md").read_text().splitlines():
        if line.startswith("## "):
            repo = line[3:]
        match = re.fullmatch(r"- `([^`]+)` — (.+)", line)
        if match:
            key = (repo, match[1])
            if key in result:
                raise ValueError(f"duplicate classification: {key}")
            result[key] = match[2]
    return result


def check_status(config, profile):
    if run(["git", "rev-parse", "HEAD"]).decode().strip() != REV:
        raise ValueError("unexpected Mu-Silicium revision")
    statuses = run(["git", "submodule", "status", "--recursive"]).decode().splitlines()
    if any(line.startswith(("-", "+", "U")) for line in statuses):
        raise ValueError("uninitialized or unpinned submodule")
    subs = run(["git", "submodule", "foreach", "--recursive", "--quiet",
                'printf "%s\\0" "$displaypath"']).decode().split("\0")
    rules = classified()
    exported = {(("." if repo == "Mu-Silicium" else repo), path)
                for repo, groups in GROUPS.items() for files in groups.values() for path in files}
    exported.update(("Binaries", path) for path, _ in BINARIES)
    exported.update(("Silicium-ACPI", "Platforms/Xiaomi/garnet/" + name) for name in (
        "APIC.aml", "AcpiTables.inf", "DSDT.usb5.aml", "DSDT.usb5.dsl", "FACP.aml",
        "GTDT.aml", "GTDT.dsl", "PPTT.aml", "PPTT.dsl"))
    for repo in ["."] + [s for s in subs if s]:
        data = run(["git", "status", "--porcelain=v1", "-z", "--untracked-files=all",
                    "--ignore-submodules=none"], LIVE / repo).split(b"\0")
        i = 0
        while i < len(data) and data[i]:
            entry = data[i].decode()
            status, name = entry[:2], entry[3:]
            if "R" in status or "C" in status:
                raise ValueError(f"rename/copy requires classification: {repo}/{name}")
            if (repo, name) not in rules:
                raise ValueError(f"unclassified change: {repo}/{name} ({status})")
            category = rules[(repo, name)]
            if not (category.startswith(("recipe", "historical/unused")) or category in (
                    "DIAG G81 only", "submodule: see below")):
                raise ValueError(f"unknown classification {category!r}: {repo}/{name}")
            if category.startswith("recipe") and (repo, name) not in exported:
                raise ValueError(f"classified recipe has no export mapping: {repo}/{name}")
            full = name if repo == "." else repo + "/" + name
            if category == "DIAG G81 only" and full not in config["exclude_exact_sha256"]:
                raise ValueError(f"DIAG entry has no exclusion rule: {repo}/{name}")
            i += 1
    for path, digest in config["exclude_exact_sha256"].items():
        source = LIVE / path
        if profile == "g81":
            if not source.is_file() or sha(source.read_bytes()) != digest:
                raise ValueError(f"DIAG file changed or missing; update classification: {path}")
        elif source.exists():
            if path.endswith("/DxeMain.c"):
                base = run(["git", "show", "HEAD:MdeModulePkg/Core/Dxe/DxeMain/DxeMain.c"], LIVE / "Mu_Basecore")
                if source.read_bytes() != base:
                    raise ValueError(f"unclassified DXE change with --diag none: {path}")
            else:
                raise ValueError(f"DIAG file present with --diag none: {path}")


def clean_file(path, config, profile):
    data = (LIVE / path).read_bytes()
    for block in config["remove_exact_blocks"].get(path, []):
        block = block.encode()
        if profile == "g81":
            if data.count(block) != 1:
                raise ValueError(f"DIAG block changed or ambiguous: {path}")
            data = data.replace(block, b"", 1)
    if path in config["remove_exact_blocks"]:
        for token in config["reject_tokens"]:
            if token.encode() in data:
                raise ValueError(f"unclassified DIAG token {token!r}: {path}")
        if sha(data) != config["clean_sha256"][path]:
            raise ValueError(f"mixed recipe/DIAG file changed; review and update clean_sha256: {path}")
    return data


def header(topic):
    return ("From 0000000000000000000000000000000000000000 Mon Sep 17 00:00:00 2001\n"
            "From: Garnet UEFI contributors <noreply@example.invalid>\n"
            f"Subject: [PATCH] {topic.split('-', 1)[1].replace('-', ' ')}\n\n---\n").encode()


def export_patches(stage, config, profile):
    for repo, groups in GROUPS.items():
        source = LIVE if repo == "Mu-Silicium" else LIVE / repo
        clone = stage / ("repo-" + repo)
        run(["git", "clone", "--shared", "--no-checkout", str(source), str(clone)], ROOT)
        paths = sorted({path for files in groups.values() for path in files})
        run(["git", "read-tree", "HEAD"], clone)
        tracked = run(["git", "ls-files", "-z", "--", *paths], clone).split(b"\0")
        for path in tracked:
            if path:
                run(["git", "checkout-index", "-u", "--", path.decode()], clone)
        expected = set(groups)
        if repo == "Mu-Silicium":
            expected.add("0001z-bt-power-on")
        patches = sorted((HERE / "patches" / repo).glob("*.patch"))
        if {patch.stem for patch in patches} != expected:
            raise ValueError(f"unexpected patch topics in {repo}")
        out = stage / "output/patches" / repo
        out.mkdir(parents=True, exist_ok=True)
        for patch in patches:
            topic = "0001-kernel-errata-and-pil" if patch.stem == "0001z-bt-power-on" else patch.stem
            touched = run(["git", "apply", "--numstat", str(patch)], clone).decode().splitlines()
            if any(line.split("\t", 2)[-1] not in groups[topic] for line in touched):
                raise ValueError(f"unclassified patch path: {repo}/{patch.name}")
            run(["git", "apply", "--index", "--whitespace=nowarn", str(patch)], clone)
            (out / patch.name).write_bytes(patch.read_bytes())
        for path in paths:
            data = clean_file(path, config, profile) if repo == "Mu-Silicium" else (source / path).read_bytes()
            if b"\0" in data:
                raise ValueError(f"binary content in text patch input: {repo}/{path}")
            if (clone / path).read_bytes() != data:
                raise ValueError(f"patch series differs from live source: {repo}/{path}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--diag", choices=("g81", "none"), default="none")
    args = parser.parse_args()
    config = json.loads((HERE / "export-diag.json").read_text())
    check_status(config, args.diag)
    with tempfile.TemporaryDirectory(prefix="garnet-export-") as temp:
        stage = Path(temp)
        export_patches(stage, config, args.diag)
        binary_json = {}
        for path, name in BINARIES:
            original = run(["git", "show", "HEAD:" + path], LIVE / "Binaries")
            modified = (LIVE / "Binaries" / path).read_bytes()
            if len(original) != len(modified):
                raise ValueError(f"{path} size changed; review before export")
            edits = [[offset, value] for offset, value in enumerate(modified) if value != original[offset]]
            if len(edits) > 128:
                raise ValueError(f"{path} delta too large; do not export proprietary contents")
            config = {"original_sha256": sha(original), "patched_sha256": sha(modified), "edits": edits}
            binary_json[name] = (json.dumps(config, indent=2) + "\n").encode()
        acpi = stage / "output/acpi"
        acpi.mkdir(parents=True)
        for name in ("DSDT.usb5.dsl", "GTDT.dsl", "PPTT.dsl", "AcpiTables.inf"):
            data = (LIVE / TABLE / name).read_bytes()
            if b"\0" in data:
                raise ValueError(f"binary content in ACPI source: {name}")
            (acpi / name).write_bytes(data)
        for name in ("DSDT.usb5", "GTDT", "PPTT"):
            run(["iasl", name + ".dsl"], acpi)
        for name in ("DSDT.usb5", "GTDT", "PPTT"):
            compiled = bytearray((acpi / (name + ".aml")).read_bytes())
            expected = (LIVE / TABLE / (name + ".aml")).read_bytes()
            if name != "DSDT.usb5":
                compiled[9] = expected[9]
                compiled[28:36] = expected[28:36]
            if compiled != expected:
                raise ValueError(f"{name} AML differs from compiled source")
        kona = LIVE / "Silicium-ACPI/Silicon/Qualcomm/Kona"
        apic_base = (kona / "APIC.aml").read_bytes()
        apic = (LIVE / TABLE / "APIC.aml").read_bytes()
        ops = [[a, b, apic[c:d].hex()] for tag, a, b, c, d in
               difflib.SequenceMatcher(None, apic_base, apic, autojunk=False).get_opcodes()
               if tag != "equal"]
        if sum(max(b - a, len(bytes.fromhex(value))) for a, b, value in ops) > 128:
            raise ValueError("APIC delta too large; do not export proprietary contents")
        facp = (LIVE / TABLE / "FACP.aml").read_bytes()
        if facp != (kona / "FACP.aml").read_bytes():
            raise ValueError("FACP differs from pinned Kona table; review before export")
        tables = {"APIC": {"original_sha256": sha(apic_base), "sha256": sha(apic), "edits": ops},
                  "FACP": {"sha256": sha(facp)}}
        for name in ("GTDT", "PPTT"):
            data = (LIVE / TABLE / (name + ".aml")).read_bytes()
            tables[name] = {"checksum": data[9], "compiler": data[28:36].hex(), "sha256": sha(data)}
        table_json = (json.dumps(tables, indent=2) + "\n").encode()
        dsdt_hash = (sha((acpi / "DSDT.usb5.aml").read_bytes()) + "  DSDT.usb5.aml\n").encode()
        existing = {p.relative_to(HERE / "patches") for p in (HERE / "patches").rglob("*") if p.is_file()}
        generated = {p.relative_to(stage / "output/patches") for p in (stage / "output/patches").rglob("*") if p.is_file()}
        if existing != generated:
            raise ValueError(f"unexpected patch files; review manually: {existing ^ generated}")
        for path in (stage / "output/patches").rglob("*.patch"):
            target = HERE / "patches" / path.relative_to(stage / "output/patches")
            if target.read_bytes() != path.read_bytes():
                target.write_bytes(path.read_bytes())
        for name in ("DSDT.usb5.dsl", "GTDT.dsl", "PPTT.dsl", "AcpiTables.inf"):
            target = HERE / "acpi" / name
            if target.read_bytes() != (acpi / name).read_bytes():
                target.write_bytes((acpi / name).read_bytes())
        for target, data in ((HERE / name, binary_json[name]) for _, name in BINARIES):
            if not target.exists() or target.read_bytes() != data:
                target.write_bytes(data)
        for target, data in ((HERE / "acpi/DSDT.usb5.sha256", dsdt_hash),
                             (HERE / "acpi/tables.json", table_json)):
            if not target.exists() or target.read_bytes() != data:
                target.write_bytes(data)
    print(f"Export complete; DIAG profile: {args.diag}")


if __name__ == "__main__":
    main()
