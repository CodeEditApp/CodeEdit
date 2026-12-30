#!/usr/bin/env python3
"""Check hosted macOS CI configuration without building or using credentials."""

import json
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
WORKFLOWS = ROOT / ".github/workflows"
SETUP = ".github/actions/setup-macos/action.yml"


class HostedWorkflowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        paths = sorted(WORKFLOWS.glob("*.yml")) + [ROOT / SETUP]
        # Ruby/Psych is provided by the macOS runner; no PyYAML installation is needed.
        output = subprocess.check_output([
            "ruby", "-ryaml", "-rjson", "-e",
            "puts JSON.generate(ARGV.to_h { |path| [path, YAML.load_file(path)] })",
            *map(str, paths),
        ], text=True)
        cls.documents = json.loads(output)

    def job(self, filename, name):
        return self.documents[str(WORKFLOWS / filename)]["jobs"][name]

    def test_all_macos_jobs_use_standard_hosted_image(self):
        expected = [
            ("lint.yml", "SwiftLint"),
            ("tests.yml", "test"),
            ("pre-release.yml", "pre-release"),
            ("CI-bump-build-number.yml", "upadate-build-number"),
        ]
        for filename, name in expected:
            with self.subTest(workflow=filename):
                self.assertEqual(self.job(filename, name)["runs-on"], "macos-26")
        for path, document in self.documents.items():
            if "/workflows/" in path:
                self.assertNotIn("self-hosted", json.dumps(document))

    def test_tool_setup_follows_checkout(self):
        for filename, name in [
            ("lint.yml", "SwiftLint"), ("tests.yml", "test"), ("pre-release.yml", "pre-release"),
        ]:
            steps = self.job(filename, name)["steps"]
            checkout = next(i for i, step in enumerate(steps)
                            if step.get("uses", "").startswith("actions/checkout@"))
            setup = next(i for i, step in enumerate(steps)
                         if step.get("uses") == "./.github/actions/setup-macos")
            self.assertLess(checkout, setup)
        action = self.documents[str(ROOT / SETUP)]
        self.assertEqual(action["runs"]["using"], "composite")
        install = action["runs"]["steps"][0]
        self.assertEqual(install["shell"], "bash")
        self.assertIn("tools=(swiftlint xcbeautify)", install["run"])
        self.assertIn("brew install", install["run"])
        self.assertEqual(install["env"]["HOMEBREW_NO_AUTO_UPDATE"], "1")

    def test_tests_are_unsigned_and_use_native_architecture(self):
        steps = self.job("tests.yml", "test")["steps"]
        test = next(step for step in steps if step.get("name") == "Testing App")
        self.assertEqual(test["env"]["CODE_SIGNING_ALLOWED"], "NO")
        self.assertEqual(test["run"], "exec ./.github/scripts/test_app.sh")

    def test_release_is_gated_and_headless(self):
        job = self.job("pre-release.yml", "pre-release")
        self.assertEqual(job["if"], "${{ vars.C3_RELEASES_ENABLED == 'true' }}")
        setup = next(step for step in job["steps"]
                     if step.get("uses") == "./.github/actions/setup-macos")
        self.assertEqual(setup["with"]["release-tools"], "true")
        source = json.dumps(job)
        for forbidden in ["RUNNER_PW", "/Users/administrator", "TCC.db", "sudo -S", "xcpretty"]:
            self.assertNotIn(forbidden, source)
        for required in ["--skip-jenkins", "notarytool submit", "stapler staple", "set-key-partition-list"]:
            self.assertIn(required, source)
        cleanup = job["steps"][-1]
        self.assertEqual(cleanup["if"], "${{ always() }}")
        self.assertIn("$RUNNER_TEMP", cleanup["run"])

    def test_embedded_shell_syntax(self):
        checked = 0
        for path, document in self.documents.items():
            if path == str(ROOT / SETUP):
                jobs = [{"steps": document["runs"]["steps"]}]
            else:
                jobs = document.get("jobs", {}).values()
            for job in jobs:
                for step in job.get("steps", []):
                    if "run" not in step:
                        continue
                    script = re.sub(r"\$\{\{.*?\}\}", "CI_VALUE", step["run"])
                    result = subprocess.run(["/bin/bash", "-n"], input=script, text=True, capture_output=True)
                    self.assertEqual(result.returncode, 0, f"{path}: {result.stderr}")
                    checked += 1
        self.assertGreater(checked, 10)


class TestLauncherTests(unittest.TestCase):
    def launch(self, architecture, argument=None, signing="NO", build_status=0):
        with tempfile.TemporaryDirectory(prefix="c3-ci-test-") as directory:
            directory = Path(directory)
            capture = directory / "arguments"
            stubs = {
                "uname": '#!/bin/sh\nprintf "%s\\n" "$MOCK_ARCH"\n',
                "xcodebuild": '#!/bin/sh\nprintf "%s\\n" "Mock Xcode"\n',
                "swiftlint": '#!/bin/sh\nprintf "%s\\n" "Mock SwiftLint"\n',
                "xcbeautify": "#!/bin/sh\n/bin/cat\n",
                "arch": '#!/bin/sh\nprintf "%s\\n" "$@" > "$CAPTURE_ARGS"\nexit "$MOCK_BUILD_STATUS"\n',
            }
            for name, contents in stubs.items():
                tool = directory / name
                tool.write_text(contents)
                tool.chmod(0o755)
            environment = {
                "PATH": f"{directory}:/usr/bin:/bin",
                "HOME": str(directory),
                "MOCK_ARCH": architecture,
                "MOCK_BUILD_STATUS": str(build_status),
                "CAPTURE_ARGS": str(capture),
            }
            if signing is not None:
                environment["CODE_SIGNING_ALLOWED"] = signing
            command = ["/bin/bash", str(ROOT / ".github/scripts/test_app.sh")]
            if argument is not None:
                command.append(argument)
            result = subprocess.run(command, cwd=ROOT, env=environment, text=True, capture_output=True)
            arguments = capture.read_text().splitlines() if capture.exists() else []
        return result, arguments

    def test_native_arm64(self):
        result, arguments = self.launch("arm64")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(arguments[:2], ["-arm64", "xcodebuild"])
        self.assertIn("platform=macOS,arch=arm64", arguments)
        self.assertIn("C3.CodeEdit.xcodeproj", arguments)
        self.assertIn("CODE_SIGNING_ALLOWED=NO", arguments)

    def test_native_intel(self):
        result, arguments = self.launch("x86_64")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(arguments[0], "-x86_64")
        self.assertIn("platform=macOS,arch=x86_64", arguments)

    def test_explicit_arm_alias(self):
        result, arguments = self.launch("x86_64", argument="arm")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(arguments[0], "-arm64")

    def test_local_signing_default_is_preserved(self):
        result, arguments = self.launch("arm64", signing=None)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("CODE_SIGNING_ALLOWED=YES", arguments)

    def test_unsupported_architecture_is_rejected(self):
        result, arguments = self.launch("arm64", argument="unsupported")
        self.assertEqual(result.returncode, 2)
        self.assertEqual(arguments, [])

    def test_failed_build_is_not_hidden_by_formatter(self):
        result, _ = self.launch("arm64", build_status=23)
        self.assertEqual(result.returncode, 23)


if __name__ == "__main__":
    unittest.main(verbosity=2)
