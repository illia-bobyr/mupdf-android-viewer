# Debug APKs of the viewer app: one per ABI, and a universal one.
#
# The `jni` submodule is not used: the native library comes from Maven.
{
  lib,
  stdenvNoCC,
  gradle,
  mupdf,
  androidSdk,
  buildToolsVersion,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "mupdf-android-viewer";
  version = builtins.head (
    builtins.match ".*versionName '([^']+)'.*" (builtins.readFile ./app/build.gradle)
  );

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./app/build.gradle
      ./app/src
      ./build.gradle
      ./gradle.properties
      ./lib/build.gradle
      ./lib/src
      ./settings.gradle
    ];
  };

  nativeBuildInputs = [ gradle ];

  mitmCache = gradle.fetchDeps {
    pkg = finalAttrs.finalPackage;
    data = ./gradle-deps.json;
  };

  env.ANDROID_HOME = "${androidSdk}/libexec/android-sdk";

  gradleFlags = [
    "-Pandroid.aapt2FromMavenOverride=${androidSdk}/libexec/android-sdk/build-tools/${buildToolsVersion}/aapt2"
  ];
  gradleBuildTask = "assembleDebug";
  gradleUpdateTask = finalAttrs.gradleBuildTask;

  # Holds the debug signing key, which Gradle generates.
  preBuild = ''
    export ANDROID_USER_HOME="$(mktemp -d)"
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp app/build/outputs/apk/debug/*.apk $out/
    runHook postInstall
  '';

  dontFixup = true;

  meta = {
    description = "Document viewer for Android based on MuPDF";
    inherit (mupdf.meta) homepage license;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [
      fromSource
      binaryBytecode
      binaryNativeCode
    ];
  };
})
