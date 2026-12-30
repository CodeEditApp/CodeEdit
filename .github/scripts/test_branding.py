#!/usr/bin/env python3
"""Validate the fork's project identity and branding without third-party modules."""

import json
from pathlib import Path
import plistlib
import struct
import subprocess
import unittest
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / "C3.CodeEdit.xcodeproj"
APP = ROOT / "C3.CodeEdit"
IDENTIFIER = "net.c0d3d.C3CodeEdit"


def png_dimensions(path):
    with path.open("rb") as image:
        header = image.read(24)
    if header[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"Not a PNG: {path}")
    return struct.unpack(">II", header[16:24])


class BrandingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.project = json.loads(subprocess.check_output([
            "plutil", "-convert", "json", "-o", "-", str(PROJECT / "project.pbxproj"),
        ]))

    def test_targets_and_build_configurations(self):
        objects = self.project["objects"]
        expected = {
            "C3.CodeEdit": (IDENTIFIER, "C3CodeEdit"),
            "C3.CodeEditTests": (IDENTIFIER + "Tests", "C3CodeEditTests"),
            "C3.CodeEditUITests": (IDENTIFIER + "UITests", "C3CodeEditUITests"),
            "OpenWithC3CodeEdit": (IDENTIFIER + ".OpenWithC3CodeEdit", "OpenWithC3CodeEdit"),
        }
        targets = [obj for obj in objects.values() if obj["isa"] == "PBXNativeTarget"]
        self.assertEqual({target["name"] for target in targets}, set(expected))
        for target in targets:
            configs = objects[target["buildConfigurationList"]]["buildConfigurations"]
            self.assertEqual(len(configs), 5)
            for config_id in configs:
                settings = objects[config_id]["buildSettings"]
                with self.subTest(target=target["name"], config=config_id):
                    bundle_id, module = expected[target["name"]]
                    self.assertEqual(settings["PRODUCT_BUNDLE_IDENTIFIER"], bundle_id)
                    self.assertEqual(settings["PRODUCT_MODULE_NAME"], module)
                    for key in ("INFOPLIST_FILE", "CODE_SIGN_ENTITLEMENTS", "SWIFT_OBJC_BRIDGING_HEADER"):
                        if settings.get(key):
                            self.assertTrue((ROOT / settings[key]).is_file(), settings[key])
                    if "TEST_HOST" in settings:
                        self.assertEqual(
                            settings["TEST_HOST"],
                            "$(BUILT_PRODUCTS_DIR)/C3.CodeEdit.app/Contents/MacOS/C3.CodeEdit",
                        )
        for obj in objects.values():
            if obj["isa"] == "PBXFileSystemSynchronizedRootGroup":
                self.assertTrue((ROOT / obj["path"]).is_dir(), obj["path"])

    def test_scheme_and_test_plan(self):
        for scheme in (PROJECT / "xcshareddata/xcschemes").glob("*.xcscheme"):
            for reference in ET.parse(scheme).iter("BuildableReference"):
                self.assertEqual(reference.attrib["ReferencedContainer"], "container:C3.CodeEdit.xcodeproj")
            for reference in ET.parse(scheme).iter("TestPlanReference"):
                self.assertTrue((ROOT / reference.attrib["reference"].removeprefix("container:")).is_file())
        plan = json.loads((ROOT / "C3.CodeEditTestPlan.xctestplan").read_text())
        self.assertEqual(plan["defaultOptions"]["targetForVariableExpansion"]["name"], "C3.CodeEdit")
        for test in plan["testTargets"]:
            self.assertEqual(test["target"]["containerPath"], "container:C3.CodeEdit.xcodeproj")

    def test_app_icon_sizes_and_configurations(self):
        asset = APP / "Assets.xcassets/C3AppIcon.appiconset"
        manifest = json.loads((asset / "Contents.json").read_text())
        self.assertEqual(len(manifest["images"]), 10)
        for image in manifest["images"]:
            points = int(image["size"].split("x")[0])
            scale = int(image["scale"][0])
            self.assertEqual(png_dimensions(asset / image["filename"]), (points * scale,) * 2)
        for config in (ROOT / "Configs").glob("*.xcconfig"):
            self.assertIn("CE_APPICON_NAME = C3AppIcon", config.read_text())
        self.assertEqual(png_dimensions(ROOT / "ProductIcons/C3.CodeEdit.png"), (1024, 1024))
        icns = (ROOT / "ProductIcons/C3.CodeEdit.icns").read_bytes()
        self.assertEqual(icns[:4], b"icns")
        self.assertEqual(struct.unpack(">I", icns[4:8])[0], len(icns))
        finder = ROOT / "OpenWithC3CodeEdit/Media.xcassets/icon.imageset"
        for image in json.loads((finder / "Contents.json").read_text())["images"]:
            self.assertEqual(png_dimensions(finder / image["filename"]), (16 * int(image["scale"][0]),) * 2)

    def test_runtime_and_update_isolation(self):
        with (APP / "Info.plist").open("rb") as source:
            info = plistlib.load(source)
        self.assertEqual(info["CFBundleDisplayName"], "C3.CodeEdit")
        self.assertEqual(info["CFBundleURLTypes"][0]["CFBundleURLSchemes"], ["c3codeedit"])
        self.assertFalse(info["SUEnableAutomaticChecks"])
        self.assertNotIn("SUFeedURL", info)
        self.assertNotIn("SUPublicEDKey", info)
        for path in (APP / "C3.CodeEdit.entitlements",
                     ROOT / "OpenWithC3CodeEdit/OpenWithC3CodeEdit.entitlements"):
            with path.open("rb") as source:
                self.assertIn(IDENTIFIER + ".shared", plistlib.load(source)["com.apple.security.application-groups"])
        updater = (APP / "Features/Settings/SoftwareUpdater.swift").read_text()
        self.assertIn("static let isAvailable = false", updater)
        self.assertIn("guard Self.isAvailable else { return }", updater)
        self.assertNotIn("CodeEditApp/CodeEdit", updater)
        settings = (APP / "Features/Settings/Models/Settings.swift").read_text()
        self.assertIn("Library/Application Support/C3.CodeEdit", settings)
        workspace = (APP / "Features/CEWorkspaceSettings/Models/CEWorkspaceSettings.swift").read_text()
        self.assertIn('".c3codeedit"', workspace)
        feedback = (APP / "Features/Feedback/Model/FeedbackModel.swift").read_text()
        self.assertIn('owner: "c0d3d-net"', feedback)
        self.assertIn('repository: "C3.CodeEdit"', feedback)
        keychain = (APP / "Utils/KeyChain/C3CodeEditKeychain.swift").read_text()
        self.assertIn('result[kSecAttrService as String] = "net.c0d3d.C3CodeEdit"', keychain)

    def test_vendored_watchos_minimums(self):
        dependencies = json.loads((ROOT / "Vendor/dependencies.json").read_text())
        self.assertEqual(set(dependencies), {"grdb.swift", "zipfoundation"})
        objects = self.project["objects"]
        local_paths = {
            obj["relativePath"] for obj in objects.values()
            if obj["isa"] == "XCLocalSwiftPackageReference"
        }
        pins = json.loads((PROJECT / "project.xcworkspace/xcshareddata/swiftpm/Package.resolved").read_text())
        self.assertFalse({pin["identity"] for pin in pins["pins"]} & set(dependencies))
        for dependency in dependencies.values():
            self.assertIn(dependency["path"], local_paths)
            package = ROOT / dependency["path"]
            manifest = (package / "Package.swift").read_text()
            self.assertIn(".watchOS(.v9)", manifest)
            self.assertNotIn(".watchOS(.v4)", manifest)
            self.assertTrue((package / "LICENSE").is_file())
            for source_root in dependency["runtimeSourceRoots"]:
                self.assertTrue((package / source_root).is_dir())
        for obj in objects.values():
            if obj["isa"] == "XCRemoteSwiftPackageReference":
                self.assertNotIn("groue/GRDB.swift", obj["repositoryURL"])
                self.assertNotIn("weichsel/ZIPFoundation", obj["repositoryURL"])

    def test_license_and_original_contributors(self):
        license_text = (ROOT / "LICENSE.md").read_text()
        self.assertIn("Copyright (c) 2026 C0D3D", license_text)
        self.assertIn("Copyright (c) 2022 CodeEdit", license_text)
        contributors = json.loads((ROOT / ".all-contributorsrc").read_text())
        self.assertEqual(contributors["projectName"], "C3.CodeEdit")
        self.assertEqual(contributors["projectOwner"], "c0d3d-net")
        self.assertGreater(len(contributors["contributors"]), 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
