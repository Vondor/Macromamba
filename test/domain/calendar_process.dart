// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:macromamba/domain/calendar.dart';

/// Counts the days of ten years in the time zone it is started with
/// (calendar_test.dart).
void main() {
  var day = '2024-01-01';
  for (var i = 0; i < 3653; i++) {
    final next = dayAfter(day);
    if (dayAfter(next, -1) != day ||
        daysBetween(day, next) != 1 ||
        daysBetween('2024-01-01', day) != i) {
      stdout.writeln('wrong after $day');
      return;
    }
    day = next;
  }
  stdout.writeln(day == '2034-01-01' ? 'right' : 'wrong at the end: $day');
}
