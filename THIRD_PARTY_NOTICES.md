# Third-party notices

The Windows bundle includes Flutter and package license notices generated at `data/flutter_assets/NOTICES.Z`. Keep that file in both installer and portable distributions. APKs and Android App Bundles also bundle Flutter and Dart package license notices at `assets/flutter_assets/NOTICES.Z` and include `assets/flutter_assets/THIRD_PARTY_NOTICES.md`, which is verified at release-preparation time by `tools/prepare-android-release.py`. Dependencies and resolved versions are recorded in `pubspec.lock`, `experiments/widget-shell-probe/widget-shell-probe.csproj`, and `android/app/build.gradle.kts` (generated SBOM artifacts in CI follow SPDX 2.3).

Android builds also include AndroidX, Google Play Services, and JetBrains/Kotlin runtime libraries (`androidx.core:core`, `com.google.android.gms:play-services-auth`, `org.jetbrains.kotlin:kotlin-stdlib`, and, in the `github` flavor only, `com.android.tools.build:apksig` under Apache-2.0) whose Gradle dependencies are governed by Apache-2.0 or Android SDK / Google APIs license terms as resolved by Gradle during APK/AAB packaging.

The self-contained native widget contains .NET 10 runtime and Windows Desktop components. Their license files and runtime third-party notices, copied from the 10.0.6 runtime packs, are bundled in `third_party/`. Review and refresh those files when updating the .NET runtime pack. `Microsoft.Data.Sqlite` is MIT licensed; `SQLitePCLRaw` is Apache-2.0 licensed, and its license and upstream notice are also in `third_party/`. SQLite itself is public domain. These notices apply to the external components and do not change the Todorbit project license.

Windows packages also deploy Microsoft's signed x64 Visual C++ runtime DLLs beside the application, following [Flutter's application-local deployment guidance](https://docs.flutter.dev/platform-integration/windows/building). Component versions and SHA-256 values are recorded in `data/windows-crt.json`; see `third_party/MSVC-REDISTRIBUTABLE-NOTICE.txt` and Microsoft's redistribution terms.

The Todorbit orbit mark in `assets/todorbit_icon.svg`, the PNG, and the Windows ICO is adapted from the [Lucide orbit icon](https://lucide.dev/icons/orbit). Its geometry is retained, with a black rounded tile and white strokes for the application icon. Lucide's ISC license applies to this icon:

Copyright (c) 2026 Lucide Icons and Contributors

Permission to use, copy, modify, and/or distribute this software for any purpose with or without fee is hereby granted, provided that the above copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.

Apple Human Interface Guidelines were used as design references; no Apple assets or reference files are included in the distribution.
