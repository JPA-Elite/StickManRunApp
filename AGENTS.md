# Agent instructions

## Release AAB builds

When the user requests an AAB build, always run:

```sh
flutter build appbundle --release --obfuscate --split-debug-info=build/debug-info
```

- Do not use plain `flutter build appbundle --release` for release builds.
- The AAB output is `build/app/outputs/bundle/release/app-release.aab`.
- The debug symbols go to `build/debug-info`. Keep them to read stack traces from the obfuscated build.
