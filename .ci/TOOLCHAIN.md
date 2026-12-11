# Release toolchain review

The workflow runs our own scripts. It uses no marketplace GitHub Actions.
The hosted Windows runner supplies Git, GitHub CLI, Java 17, Python, PowerShell,
OpenSSL and the Android SDK. No third-party bootstrap scripts are piped to a shell.

Pinned first-party Godot downloads:
- https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip
- https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz

SHA-256 values from the official release API are fixed in bootstrap.py and checked
before extraction/execution, also against ~/third-party-blocklist.txt when present.
These compiled editor/template binaries import project resources and produce game
packages in the runner workspace; source project scripts are under our control.

Godot's bundled Android Gradle build and wrapper were inspected. They compile/package
prebuilt Godot libraries, our Java installer bridge and game assets. The wrapper
fetches https://services.gradle.org/distributions/gradle-8.11.1-bin.zip using a pinned
SHA-256. Gradle resolves fixed-version Android/Kotlin dependencies from google(),
mavenCentral(), gradlePluginPortal()/plugins.gradle.org and the template's configured
central.sonatype.com snapshots repository (no snapshot dependency is added by us).
Google repositories may redirect to dl.google.com. GitHub release downloads redirect
to release-assets.githubusercontent.com. All are build tool distribution destinations.

Our release scripts read the checked-out game, public signing certificates and only
the named Actions secrets. They write temporary signing inputs inside .ci/work,
SDK editor settings inside the disposable runner's APPDATA/Godot, Gradle caches,
build output and the requested GitHub Release. Private keys never enter game packages,
source archives or release assets. Signing input cleanup runs even when a build fails.

Encrypted build-assets.zip.enc contains only the allowlisted runtime models/audio
listed with plaintext hashes in build-assets.json. It is decrypted only for game builds;
archives of raw third-party sources are not published. Keep BUILD_ASSETS_PASSWORD
and key backups private. Code-signing/update keys remain stable between versions.
