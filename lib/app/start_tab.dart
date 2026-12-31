// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// The tab the app opens with. The names are what is stored
/// (docs/DATA_FORMAT.md), so they stay.
enum StartTab {
  cook,
  recipes,
  day;

  static const standard = cook;
}
