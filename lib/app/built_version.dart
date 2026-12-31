// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// The number of this build, put in by tools/build-apk.sh. Empty in a build made
/// without it; tools/check-apk.sh refuses such an APK.
const builtVersion = String.fromEnvironment('MACROMAMBA_VERSION');
