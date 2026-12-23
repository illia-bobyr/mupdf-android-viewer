{
  description = "MuPDF Android Viewer: APK build and development environment";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { self, nixpkgs }:
    let
      # Google ships the Linux build tools and the emulator for x86_64 only.
      system = "x86_64-linux";

      pkgs = import nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
          # Accepts https://developer.android.com/studio/terms
          android_sdk.accept_license = true;
        };
      };
      inherit (pkgs) lib;

      # `compileSdkVersion` in `app/build.gradle` and `lib/build.gradle`.
      compileSdk = "33";
      # Default of the Android Gradle plugin version set in `build.gradle`.
      buildToolsVersion = "34.0.0";
      # Android version the emulator runs: `targetSdkVersion` in
      # `app/build.gradle`.
      emulatorApi = "36";
      emulatorImageType = "google_apis";
      emulatorAbi = "x86_64";

      # What Gradle needs to build the APK.
      buildSdkArgs = {
        platformVersions = [ compileSdk ];
        buildToolsVersions = [ buildToolsVersion ];
        toolsVersion = null;
        includeCmake = false;
      };
      buildSdk = (pkgs.androidenv.composeAndroidPackages buildSdkArgs).androidsdk;

      # The same, plus the emulator.
      devSdk =
        let
          repo = lib.importJSON "${nixpkgs}/pkgs/development/mobile/androidenv/repo.json";
        in
        (pkgs.androidenv.composeAndroidPackages (
          buildSdkArgs
          // {
            platformVersions = [
              compileSdk
              emulatorApi
            ];
            includeEmulator = true;
            includeSystemImages = true;
            systemImageTypes = [ emulatorImageType ];
            abiVersions = [ emulatorAbi ];
            # System images are fetched for every platform version. Hide all
            # but the one in use, as each is a download of almost 2 GB.
            repo = repo // {
              images = lib.getAttrs [ emulatorApi ] repo.images;
            };
          }
        )).androidsdk;

      # The version used by the Gradle wrapper, see
      # `gradle/wrapper/gradle-wrapper.properties`.
      gradle =
        (pkgs.gradle-packages.mkGradle {
          version = "8.7";
          hash = "sha256-VEw11r2Emuil7QvOo5umd9xA9J330YNVYVgtogCblh0=";
          defaultJava = pkgs.jdk17;
        }).wrapped;

      viewer = pkgs.callPackage ./package.nix {
        inherit gradle buildToolsVersion;
        androidSdk = buildSdk;
      };

      runEmulator = pkgs.writeShellApplication {
        name = "run-emulator";
        text = ''
          # Starts an emulator, creating the virtual device on the first run.
          # Arguments are passed to `emulator`.
          avd=mupdf-api${emulatorApi}
          export ANDROID_HOME=${devSdk}/libexec/android-sdk

          if ! ${devSdk}/bin/avdmanager list avd --compact | grep -qxF "$avd"; then
            ${devSdk}/bin/avdmanager create avd --name "$avd" --device pixel_7 \
              --package "system-images;android-${emulatorApi};${emulatorImageType};${emulatorAbi}"
          fi
          exec "$ANDROID_HOME/emulator/emulator" -avd "$avd" "$@"
        '';
      };
    in
    {
      packages.${system}.default = viewer;

      # Run from the repository root to regenerate `gradle-deps.json`.
      apps.${system}.update-gradle-deps = {
        type = "app";
        # Ubuntu denies unprivileged user namespaces to `bwrap`. It only keeps
        # the build scripts away from the home directory, so do without it.
        program = toString (viewer.mitmCache.updateScript.override { useBwrap = false; });
        meta.description = "Regenerate gradle-deps.json";
      };

      devShells.${system}.default = pkgs.mkShellNoCC {
        packages = [
          devSdk
          gradle.jdk
          pkgs.git
          pkgs.gnumake
          runEmulator
        ];

        JAVA_HOME = gradle.jdk.home;
        ANDROID_HOME = "${devSdk}/libexec/android-sdk";
        # The `aapt2` that Gradle downloads expects the system `ld-linux`.
        GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${devSdk}/libexec/android-sdk/build-tools/${buildToolsVersion}/aapt2";
      };

      formatter.${system} = pkgs.nixfmt;
    };
}
