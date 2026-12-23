# Development

How to build, run and install the app from this fork. `README` is upstream's
documentation. This file covers the Nix setup, which exists only in the fork.

## Environment

The setup needs x86_64 Linux, Nix with flakes enabled, and access to `/dev/kvm`
for the emulator. Everything else comes from `flake.nix`:

```fish
nix develop          # opens bash
nix develop -c fish  # opens fish
```

The shell has the JDK, the Android SDK, `adb`, the emulator, `make` and `git`.
It sets `ANDROID_HOME`, which replaces `local.properties`. The first run
downloads several GB, mostly the Android system image.

- `flake.nix` accepts the Android SDK license.
- The native library comes prebuilt from Maven. Building the library locally,
  as described in `README`, also needs the Android NDK, which the shell lacks.
- `./gradlew` downloads Gradle and the dependencies into `~/.gradle`.

The commands below run inside this shell, from the repository root.

## Choosing a device

With `ANDROID_SERIAL` unset, `make install` installs the app on every connected
device, and `adb` refuses to choose between several devices. Set the variable
to a name from the output of `adb devices`:

```fish
set -x ANDROID_SERIAL emulator-5554
```

`adb -d` selects the only USB device, and `adb -e` the only emulator.

## Emulator

```fish
run-emulator &
make run  # once Android has booted
```

`run-emulator` creates the virtual device `mupdf-api36` in `~/.android/avd` on
the first run. Its arguments are passed to `emulator`. `make run` builds and
installs a debug version of the app, and starts it.

To open a PDF, copy the file into the emulator, and select it in the app:

```fish
adb -e push file.pdf /sdcard/Download/
```

`adb push` also accepts directories, and `adb push --sync` skips the files that
are already up to date.

## Building an APK

- `make debug` builds the debug version.
- The release version is the better one for daily use. Android optimizes its
  Java code more, and `adb` has no access to its private data.

A release APK has to be signed. For personal use, sign it with the debug key,
which the first debug build creates in `~/.android/debug.keystore`:

```fish
./gradlew assembleRelease \
    -Prelease_storeFile=$HOME/.android/debug.keystore \
    -Prelease_storePassword=android \
    -Prelease_keyAlias=androiddebugkey \
    -Prelease_keyPassword=android
```

The APKs are in `app/build/outputs/apk/`, one per ABI and a universal one.

Android updates an installed app only when both versions are signed with the
same key. With the debug key, debug and release builds can replace each other.
Keep a backup of the key: with a new key, the app has to be uninstalled first,
which deletes its settings.

## Installing on a phone

Prepare the phone once:

1. In **Settings → About phone**, tap **Build number** seven times.
1. In **Settings → System → Developer options**, turn on **USB debugging**.
1. Connect the phone, unlock it, and accept **Allow USB debugging?**. If the
   prompt does not appear, reconnect the cable.

`adb devices` should now show the phone as `device`. Install the APK for its
ABI, which is `arm64-v8a` for a Pixel:

```fish
adb -d install app/build/outputs/apk/release/app-arm64-v8a-release.apk
```

## App ID and name

The fork is called "Dev MuPDF" and has a blue icon instead of the orange one.
Launchers cut off long names, so the name starts with the part that differs.

The application ID is `com.artifex.mupdf.viewer.app.dev`. Android treats the
fork as a separate app, so the official app can stay installed. The official
app keeps receiving updates from the app store, which shows when upstream has a
new release.

Java packages keep their upstream names. Commands that name an activity
therefore need the full class name:

```fish
adb shell am start \
    -n com.artifex.mupdf.viewer.app.dev/com.artifex.mupdf.viewer.app.LibraryActivity
```

## Nix package

`nix build` builds the debug APKs offline, and puts them in `result/`. Every
build is signed with a new key, so prefer the Gradle builds above for a phone.

The dependencies are locked in `gradle-deps.json`. Regenerate the file after
any dependency or plugin version changes:

```fish
nix run .#update-gradle-deps
```

## Updating from upstream

```fish
git fetch upstream
git rebase upstream/master
```

Then regenerate `gradle-deps.json`, as every MuPDF release changes the version
of the native library. Also check that the SDK, build tools and Gradle versions
in `flake.nix` still match the files named in the comments next to them.
