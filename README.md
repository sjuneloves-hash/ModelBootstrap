# ModelBootstrap.dylib source package

This is a Theos source project, not a compiled iOS dylib.

## What it does
- Runs from a dylib constructor when dyld loads the injected library.
- Reads six model files from `AIOutfit.app/Models/`.
- Verifies each file against the SHA-256 values measured from the user's uploaded archive.
- Copies valid files to `Library/Application Support/AI换装/Models/`.
- Uses a staging file and only installs after the copied file hash matches.

## Build
Build with a macOS machine that has Theos and an iOS SDK configured:
```sh
make package
```
The generated package contains `ModelBootstrap.dylib` for arm64.

## LCSign injection requirements
- Inject into the AIOutfit main executable (not an unrelated framework or extension).
- The library must load before `AppDelegate.application(_:didFinishLaunchingWithOptions:)` creates `ModelDownloader.shared`.
- Do not use a late/in-app-only injection mode unless LCSign guarantees it loads before app startup.
- Keep the six resources at `Payload/AIOutfit.app/Models/`.

## Important limitations
- This source has not been compiled or run on an iPhone in this environment.
- It assumes the model destination is `Library/Application Support/AI换装/Models/`; confirm this against the target app's actual `ModelPaths.root()` before use.
- The original app's model loader may use a different subdirectory or filename mapping. If so, update the destination to exactly match it.
- A successful copy does not prove the model inference runtime accepts the files; verify by launching and running the app's model test.

## GitHub Actions build without a Mac you own

1. Create a new GitHub repository.
2. Upload the contents of this source project, including `.github/workflows/build.yml`.
3. Open **Actions** → **Build ModelBootstrap iOS dylib** → **Run workflow**.
4. Download the `ModelBootstrap-arm64` artifact after the run succeeds.

GitHub-hosted macOS runners provide the Mac build environment; you do not need a personal Mac.
If the workflow fails because a specific SDK version is unavailable, inspect the SDK list in the job log and adjust `TARGET` in the Makefile to an installed SDK.


## Crash fix (2026-12-27)
The original SHA256AtURL used a 1 MiB local stack buffer. On iOS the main
thread stack is approximately 1 MiB; the crash report showed the fault address
in the stack guard while SHA256AtURL was running from the dylib constructor.
The fixed source allocates a 64 KiB buffer on the heap and frees it after use.
The six SHA-256 values were checked against the six model files embedded in
the provided unsigned IPA; they match, so the hash constants were not changed.

This is a source-level correction. Rebuild with the included GitHub Actions
workflow, then sign/inject and test on-device. It has not been device-tested
yet.
