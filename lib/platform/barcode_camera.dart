// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_zxing/scanner.dart' as zxing;

/// Why there is no picture from the camera.
enum CameraProblem {
  /// The user does not allow it.
  denied,

  /// There is none, another app has it, or it does not work.
  unusable,
}

/// Builds what shows the picture of the camera and reads barcodes in it. As
/// long as it is on a page the camera is on, and the first time Android asks
/// the user for it. [onCode] gets the digits as they are printed, [onProblem]
/// why nothing can be read. Tests have one without a camera.
typedef BarcodeCamera = Widget Function({
  required ValueChanged<String> onCode,
  required ValueChanged<CameraProblem> onProblem,
});

/// The camera of the phone. The pictures are read on the phone and thrown away.
Widget phoneCamera({
  required ValueChanged<String> onCode,
  required ValueChanged<CameraProblem> onProblem,
}) => _PhoneCamera(onCode: onCode, onProblem: onProblem);

class _PhoneCamera extends StatefulWidget {
  const _PhoneCamera({required this.onCode, required this.onProblem});

  final ValueChanged<String> onCode;
  final ValueChanged<CameraProblem> onProblem;

  @override
  State<_PhoneCamera> createState() => _PhoneCameraState();
}

class _PhoneCameraState extends State<_PhoneCamera> {
  /// It turns the camera off itself when the app goes to the background.
  final _camera = zxing.ScannerController(
    // What TypedBarcode knows. The short UPC-E, which only small American
    // packages have, looks like the 8 digits of another product.
    formats: const {
      zxing.BarcodeFormat.ean13,
      zxing.BarcodeFormat.ean8,
      zxing.BarcodeFormat.upcA,
    },
    // All of the picture that can be seen.
    scanWindow: const zxing.ScanWindow.full(),
  );

  @override
  void initState() {
    super.initState();
    _camera.addListener(_onState);
  }

  @override
  void dispose() {
    _camera
      ..removeListener(_onState)
      ..dispose();
    super.dispose();
  }

  void _onState() {
    final problem = switch (_camera.value.error) {
      null => null,
      zxing.CameraPermissionException() => CameraProblem.denied,
      _ => CameraProblem.unusable,
    };
    if (problem == null || !mounted) return;
    widget.onProblem(problem);
  }

  @override
  Widget build(BuildContext context) => zxing.BarcodeScanner(
    controller: _camera,
    onDetect: (capture) => widget.onCode(capture.barcode.text),
    // The page draws its own frame.
    overlayBuilder: (_, _) => const SizedBox.shrink(),
    placeholderBuilder: (_) => const SizedBox.expand(),
    errorBuilder: (_, _) => const SizedBox.expand(),
  );
}
