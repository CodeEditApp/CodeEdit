# Contribute to C3.CodeEdit

C3.CodeEdit is maintained by **C0D3D** as an independent fork of [CodeEdit](https://github.com/CodeEditApp/CodeEdit).
Submit fork-specific issues and pull requests to [c0d3d-net/C3.CodeEdit](https://github.com/c0d3d-net/C3.CodeEdit).
Upstream community links and wiki pages are references for the original project, not support channels for this fork.

> [!WARNING]
> Please do not submit `localization` related pull requests at this time. 
> Once we are ready to support more languages we will let you know with a guide on how to contribute here and on our [Discord Server](https://discord.gg/vChUXVf9Em).

## Fork & Clone C3.CodeEdit

Tap the **"Fork"** button on the top of the site. After forking clone the forked repository to your Mac.

## Explore Issues

Find work in this fork's [Issues tab](https://github.com/c0d3d-net/C3.CodeEdit/issues). Discuss proposed changes with C0D3D before starting substantial work.
> [!IMPORTANT]
> Please make sure to first comment under an issue or ask a maintainer to assign you to the issue before working on it. This helps prevent multiple people from working on the same
> thing, which could result in your work not being merged. Additionally, some issues might be reserved for those with more in-depth knowledge of the codebase.

## Getting Started

Please read the [Getting Started](https://github.com/CodeEditApp/CodeEdit/wiki/Getting-Started) guide in the upstream wiki, using `C3.CodeEdit.xcodeproj` and the `C3.CodeEdit` scheme for this fork.

We also have a [troubleshooting guide](https://github.com/CodeEditApp/CodeEdit/wiki/Troubleshooting) from upstream that provides common resolutions.

## Code Style

Please read our guide on [Code Style](https://github.com/CodeEditApp/CodeEdit/wiki/Code-Style) in the upstream wiki.

## Pull Request

Once you are happy with your changes, submit a `Pull Request` to `c0d3d-net/C3.CodeEdit` unless you explicitly intend to contribute to upstream.

The pull request opens with a template loaded. Fill out all fields that are relevant.

The `PR` should include following information:
* A descriptive **title** on what changed.
* A detailed **description** of changes.
* If you made changes to the UI please add a **screenshot** or **video** as well.
* If there is a related issue please add a **reference to the issue**. If not, create one beforehand and link it.
* If your PR is still in progress mark it as **Draft**.

### Checks, Tests & Documentation

Request review from **C0D3D** for changes to this fork.

Run `python3 .github/scripts/test_branding.py`, the `C3.CodeEdit` Xcode test plan, and `swiftlint lint` before submitting. Signed distribution and automatic updates require independent fork credentials; do not restore upstream feeds or signing identity.

> [!IMPORTANT]
> Please resolve all `Violation` errors in Xcode (except: _TODO:_ warnings). Otherwise the swiftlint check on GitHub will fail.

Once you submit the `PR` GitHub will run a couple of actions which run tests and `SwiftLint` (this can take a couple of minutes). Should a test fail, it cannot be merged until tests succeed.

Make sure to resolve all merge-conflicts otherwise the `PR` cannot be merged.
> [!IMPORTANT]
> Make sure your code is well documented so others can interact with your code easily!
