// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../domain/barcode.dart';
import '../l10n/generated/app_texts.dart';
import '../platform/barcode_camera.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'scan_pages.dart';

/// Shows the picture of the camera until there is a barcode in it. The camera
/// is on only while this page is in front, and Android asks for it only then.
class ScanPage extends StatefulWidget {
  const ScanPage(this.scanning, {super.key});

  final Scanning scanning;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  CameraProblem? _problem;
  var _isDone = false;
  var _isInSettings = false;
  var _hasNoSettings = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Only somebody who was in the settings is asked again: nobody shall have to
  /// say no each time the app comes back.
  void _onResume() {
    if (!_isInSettings) return;
    _isInSettings = false;
    _tryAgain();
  }

  void _tryAgain() => setState(() => _problem = null);

  void _onCode(String digits) {
    if (_isDone || !mounted) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _isDone = widget.scanning.onScanned(context, digits);
  }

  Future<void> _openSettings() async {
    if (_isInSettings) return;
    _isInSettings = true;
    final isOpen = await widget.scanning.pages.openSettings();
    if (!mounted) return;
    if (!isOpen) _isInSettings = false;
    setState(() => _hasNoSettings = !isOpen);
  }

  void _type() => openPage(context, TypeBarcodePage(widget.scanning));

  @override
  Widget build(BuildContext context) => switch (_problem) {
    null => Theme(
      // As dark as the picture's surroundings always are, in both looks.
      data: appTheme(AppColors.dark),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars(AppColors.dark),
        child: Builder(builder: _camera),
      ),
    ),
    final problem => _withoutCamera(AppTexts.of(context), problem),
  };

  Widget _camera(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.scanPackage,
      onBack: () => closePage(this.context),
      foot: [
        AppButton(
          texts.typeNumberInstead,
          kind: ButtonKind.secondary,
          onTap: _type,
        ),
      ],
      children: [
        // Above the picture: with large text it would be out of sight below it,
        // and the camera may read a package at once.
        AppText(
          texts.whatScanSends,
          AppTextStyle.note,
          color: context.colors.muted,
        ),
        ExcludeSemantics(
          child: CustomPaint(
            foregroundPainter: _Frame(context.colors.accent),
            child: Padding(
              padding: const EdgeInsets.all(_Frame.width),
              child: ClipRRect(
                borderRadius: const BorderRadius.all(AppSizes.fieldRadius),
                child: ColoredBox(
                  color: context.colors.soft,
                  child: SizedBox(
                    height: (MediaQuery.sizeOf(context).height * 0.4).clamp(
                      200,
                      360,
                    ),
                    width: double.infinity,
                    child: ModalRoute.isCurrentOf(context) ?? true
                        ? widget.scanning.pages.camera(
                            onCode: _onCode,
                            onProblem: (problem) {
                              if (mounted) setState(() => _problem = problem);
                            },
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        AppText(
          texts.holdBarcode,
          AppTextStyle.sectionTitle,
          align: TextAlign.center,
        ),
      ],
    );
  }

  Widget _withoutCamera(AppTexts texts, CameraProblem problem) {
    final isDenied = problem == CameraProblem.denied;
    return AppPage(
      title: texts.scanPackage,
      onBack: () => closePage(context),
      isCentered: true,
      foot: [
        if (isDenied)
          AppButton(
            texts.openPhoneSettings,
            onTap: () => unawaited(_openSettings()),
          ),
        AppButton(
          texts.typeNumberInstead,
          kind: isDenied ? ButtonKind.secondary : ButtonKind.primary,
          onTap: _type,
        ),
        if (!isDenied)
          AppButton(
            texts.tryAgain,
            kind: ButtonKind.secondary,
            onTap: _tryAgain,
          ),
        AppButton(
          texts.searchFoodList,
          kind: ButtonKind.quiet,
          onTap: () => widget.scanning.search(context),
        ),
      ],
      children: [
        ScanStatement(
          icon: AppIcons.barcode,
          isWarning: true,
          title: isDenied ? texts.cameraDenied : texts.cameraFails,
          text: isDenied ? texts.cameraDeniedText : texts.cameraFailsText,
        ),
        if (_hasNoSettings)
          Semantics(
            liveRegion: true,
            child: AppNote(
              texts.settingsNotOpened,
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
      ],
    );
  }
}

/// The corners around the picture.
class _Frame extends CustomPainter {
  const _Frame(this.color);

  final Color color;

  static const width = 6.0;
  static const _length = 40.0;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    final frame = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(width / 2),
      AppSizes.fieldRadius,
    );
    for (final corner in [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ]) {
      canvas
        ..save()
        ..clipRect(
          Rect.fromCenter(
            center: corner,
            width: 2 * _length,
            height: 2 * _length,
          ),
        )
        ..drawRRect(frame, line)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Frame old) => old.color != color;
}

/// Asks for the number below the barcode.
class TypeBarcodePage extends StatefulWidget {
  const TypeBarcodePage(this.scanning, {super.key});

  final Scanning scanning;

  @override
  State<TypeBarcodePage> createState() => _TypeBarcodePageState();
}

class _TypeBarcodePageState extends State<TypeBarcodePage> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  /// Nobody is told that something is missing while still typing it.
  var _isChecked = false;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _lookUp() {
    final typed = TypedBarcode.read(_controller.text);
    if (typed is RightBarcode) return widget.scanning.onTyped(context, typed);
    setState(() => _isChecked = true);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.typeNumber,
      onBack: () => closePage(context),
      foot: [AppButton(texts.lookItUp, onTap: _lookUp)],
      children: [
        // Somebody without a camera has not seen it on the page before, and
        // the keyboard would cover it below the field.
        AppText(
          texts.whatScanSends,
          AppTextStyle.note,
          color: context.colors.muted,
        ),
        AppField(
          texts.numberUnderLines,
          controller: _controller,
          focus: _focus,
          hasFocusAtFirst: true,
          keyboard: TextInputType.number,
          action: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(40)],
          error: !_isChecked
              ? null
              : switch (TypedBarcode.read(_controller.text)) {
                  RightBarcode() => null,
                  NoBarcode() => texts.numberMissing,
                  NotOnlyDigits() => texts.numberOnlyDigits,
                  OtherLength(:final length) => texts.numberLength(length),
                  WrongCheckDigit() => texts.numberWrong,
                },
          onChanged: (_) => setState(() {}),
          onDone: _lookUp,
        ),
        AppText(
          texts.usualDigits,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
      ],
    );
  }
}

/// What happened, in the middle of a page.
class ScanStatement extends StatelessWidget {
  const ScanStatement({
    super.key,
    required this.icon,
    this.isWarning = false,
    required this.title,
    required this.text,
  });

  final AppIcons icon;
  final bool isWarning;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSizes.gap,
    children: [
      AppIcon(
        icon,
        size: AppSizes.bigIcon,
        color: isWarning ? context.colors.warning : context.colors.accent,
      ),
      AppHeading(title, isLive: true),
      AppText(text, AppTextStyle.lead),
    ],
  );
}
