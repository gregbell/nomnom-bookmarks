{
  description = "NomNom Bookmarks: toolchain and dependencies";

  # nixos-unstable, because Flutter 3.50.2 or newer is needed (3.50.0 and 3.50.1
  # generate localization code that uses deprecated delegates) and 26.11 has 3.50.1.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;

      # Linux builds the Linux and Android apps. Macs build the Mac and iPhone apps.
      # Windows has no Nix, so CI installs the version in .flutter-version there.
      systems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];

      eachSystem =
        f:
        lib.genAttrs systems (
          system:
          f (
            import nixpkgs {
              inherit system;
              config = {
                allowUnfree = true; # the Android SDK
                android_sdk.accept_license = true;
              };
            }
          )
        );

      # Windows CI reads .flutter-version, so it has to say what Nix provides.
      flutterFor =
        pkgs:
        let
          wanted = lib.fileContents ./.flutter-version;
        in
        assert lib.assertMsg (
          pkgs.flutter.version == wanted
        ) ".flutter-version says ${wanted}, but nixpkgs has Flutter ${pkgs.flutter.version}";
        pkgs.flutter;

      # Must match what Flutter's Gradle plugin asks for (FlutterExtension.kt).
      androidSdk =
        pkgs:
        (pkgs.androidenv.composeAndroidPackages {
          platformVersions = [
            "35" # path_provider, through its jni package
            "36"
          ];
          buildToolsVersions = [ "36.0.0" ];
          includeNDK = true;
          ndkVersions = [ "28.2.13676358" ];
          cmakeVersions = [ "3.22.1" ];
          includeEmulator = false;
          includeSystemImages = false;
        }).androidsdk;
    in
    {
      devShells = eachSystem (
        pkgs:
        if pkgs.stdenv.hostPlatform.isLinux then
          let
            sdk = androidSdk pkgs;
            sdkRoot = "${sdk}/libexec/android-sdk";
          in
          {
            default = pkgs.mkShell {
              packages = [
                (flutterFor pkgs)
                pkgs.jdk21_headless
                sdk
                # Linux desktop build and plugins
                pkgs.pkg-config
                pkgs.libsecret
                # tool/make-icons.sh
                pkgs.librsvg
                pkgs.imagemagick
                # tool/pack-extension.sh and tool/test-extension.mjs
                pkgs.zip
                pkgs.nodejs-slim
              ];
              FLUTTER_SUPPRESS_ANALYTICS = "true";
              ANDROID_HOME = sdkRoot;
              ANDROID_SDK_ROOT = sdkRoot;
              JAVA_HOME = pkgs.jdk21_headless.home;
              # Without these GTK ends the app when its file dialog opens.
              shellHook = ''
                export XDG_DATA_DIRS=${
                  lib.concatMapStringsSep ":" (p: "${p}/share/gsettings-schemas/${p.name}") [
                    pkgs.gtk3
                    pkgs.gsettings-desktop-schemas
                  ]
                }:$XDG_DATA_DIRS
              '';
              # Google's aapt2 binary does not run on NixOS. Use the patched one.
              GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${sdkRoot}/build-tools/36.0.0/aapt2";
            };
          }
        else
          {
            # No Nix compiler here: Xcode, which only Apple ships, does the building.
            default = pkgs.mkShellNoCC {
              FLUTTER_SUPPRESS_ANALYTICS = "true";
              packages = [
                (flutterFor pkgs)
                (pkgs.ruby.withPackages (r: [ r.xcodeproj ]))
                pkgs.nodejs-slim
              ];
            };
          }
      );

      # The Linux app. `nix run` opens it.
      packages = lib.genAttrs [ "x86_64-linux" ] (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          id = "io.github.gregbell.nomnom";
          secret =
            let
              value = builtins.getEnv "GITHUB_CLIENT_SECRET";
            in
            lib.optionalString (value != "") "GITHUB_CLIENT_SECRET=${value}";
        in
        rec {
          default = (flutterFor pkgs).buildFlutterApplication {
            pname = "nomnom";
            version = "0.1.0";
            src = lib.fileset.toSource {
              root = ./.;
              fileset = lib.fileset.unions [
                ./assets
                ./lib
                ./linux
                ./packages/core/bin
                ./packages/core/lib
                ./packages/core/pubspec.yaml
                ./pubspec.yaml
                ./pubspec.lock
              ];
            };
            autoPubspecLock = ./pubspec.lock;
            # Only a release build has it, with --impure. Without it people sign in with
            # a code. See docs/GITHUB.md.
            flutterBuildFlags = lib.optional (secret != "") "--dart-define=${secret}";
            postBuild = ''
              dart compile exe --packages=.dart_tool/package_config.json \
                ${lib.optionalString (secret != "") "--define=${secret}"} \
                packages/core/bin/nomnom.dart -o build/nomnom
            '';
            postInstall = ''
              install -Dm555 build/nomnom $out/bin/nomnom
              install -Dm444 linux/packaging/${id}.desktop -t $out/share/applications
              install -Dm444 linux/packaging/${id}.svg -t $out/share/icons/hicolor/scalable/apps
            '';
            meta = {
              description = "Bookmarks with tags, kept in a GitHub repo that you own";
              license = lib.licenses.mit;
              mainProgram = "nomnom";
              platforms = lib.platforms.linux;
            };
          };

          # One file for other distributions: the same programs, but with the
          # system's own GTK instead of the one from Nix. See docs/notes/milestone-6.md.
          appimage =
            pkgs.runCommand "NomNom-x86_64.AppImage"
              {
                nativeBuildInputs = [
                  pkgs.patchelf
                  pkgs.squashfsTools
                ];
                runtime = pkgs.fetchurl {
                  url = "https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64";
                  hash = "sha256-L8qLRDySUQ8Ug6iD9gBhrQm0a5eLJjHIB82HOkfsJg0=";
                };
              }
              ''
                cp -r --no-preserve=ownership ${default}/app AppDir
                chmod -R u+w AppDir
                cp ${default}/bin/.nomnom-wrapped AppDir/nomnom/nomnom
                cp ${./linux/packaging}/{AppRun,${id}.desktop,${id}.svg} AppDir/
                ln -s nomnom/data/flutter_assets/assets/icon/icon-rounded-1024.png AppDir/.DirIcon

                loader=/lib64/ld-linux-x86-64.so.2
                patchelf --set-interpreter $loader --set-rpath '$ORIGIN/lib' AppDir/nomnom/nomnom-app
                patchelf --set-rpath '$ORIGIN' AppDir/nomnom/lib/*.so
                # patchelf would move the compiled Dart code at the end of this one.
                # Writing over the longer path keeps everything where it is.
                chmod u+w AppDir/nomnom/nomnom
                LOADER=$loader ${pkgs.perl}/bin/perl -0777 -pi -e '
                  s{(/nix/store/[^\0]+/ld-linux-x86-64\.so\.2)}
                   {$ENV{LOADER} . "\0" x (length($1) - length($ENV{LOADER}))}e or die
                ' AppDir/nomnom/nomnom

                mksquashfs AppDir files -root-owned -noappend -comp zstd -quiet
                cat $runtime files >$out
                chmod +x $out
              '';
        }
      );

      formatter = eachSystem (pkgs: pkgs.nixfmt);
    };
}
