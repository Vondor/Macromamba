// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/theme.dart';
import '../data/store_exception.dart';
import '../domain/recipe_note.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'saving.dart';

/// The note of a recipe on a page about something else: a short one as a whole,
/// of a long one the beginning, with the way to a page of its own.
class NoteSection extends StatelessWidget {
  const NoteSection(
    this.note, {
    super.key,
    required this.title,
    this.heading,
    this.hint,
    this.onChange,
  });

  final String note;

  /// The name of the recipe.
  final String title;

  /// "Note" if there is none.
  final String? heading;

  /// What to know before reading it.
  final String? hint;
  final VoidCallback? onChange;

  /// So many lines of a long note. One that has only a few more is shown whole.
  static const _lines = 12;
  static const _most = 15;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final shown = _shown(note);
    return LayoutBuilder(
      builder: (context, place) {
        final beginning = _beginning(context, shown, place.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSizes.smallGap,
          children: [
            _Heading(heading ?? texts.note),
            if (hint case final hint?) AppNote(hint),
            NoteText(beginning ?? shown, AppTextStyle.body),
            if (beginning != null)
              AppButton(
                texts.readWholeNote,
                kind: ButtonKind.link,
                onTap: () => openPage(
                  context,
                  ReadNotePage(
                    note,
                    title: title,
                    hint: hint,
                    onChange: onChange,
                  ),
                ),
              )
            else if (onChange case final onChange?)
              AppButton(
                texts.changeNote,
                kind: ButtonKind.link,
                onTap: onChange,
              ),
          ],
        );
      },
    );
  }

  /// The first [_lines] lines of [note] as they stand on this phone, or null if
  /// it is not long.
  static String? _beginning(BuildContext context, String note, double width) {
    final style = AppTextStyle.body.style;
    final painter = TextPainter(
      text: TextSpan(text: note, style: style),
      textDirection: Directionality.of(context),
      textScaler: NoteText.scalerOf(context, note, style, width),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: _most,
    )..layout(maxWidth: width);
    try {
      if (!painter.didExceedMaxLines) return null;
      final last = painter.computeLineMetrics()[_lines - 1];
      final end = painter
          .getLineBoundary(
            painter.getPositionForOffset(Offset(0, last.baseline)),
          )
          .end;
      return '${note.substring(0, end).trimRight()} …';
    } finally {
      painter.dispose();
    }
  }
}

/// All of it, but no letter with so many accents that they cover the page: a
/// note can come from anybody.
String _shown(String note) => shortened(note, most: mostNoteLength);

/// A note as it was written. Other than in [AppText], a web address in it breaks
/// instead of making all the rest small: this is read from a distance.
///
/// Each paragraph is a text of its own, so a screen reader reads one step after
/// the other and can go back to one.
class NoteText extends StatelessWidget {
  const NoteText(this.note, this.style, {super.key});

  final String note;
  final AppTextStyle style;

  /// No recipe has more. A note of nothing but line breaks would take long to
  /// show, so its lines stand together then.
  static const _mostParts = 300;

  List<String> get _parts {
    final lines = note.split('\n');
    final together = (lines.length / _mostParts).ceil();
    return [
      for (var i = 0; i < lines.length; i += together)
        lines.skip(i).take(together).join('\n'),
    ];
  }

  /// Longer than any word of a kitchen.
  static final _noWord = RegExp(r'\S{31,}', unicode: true);

  static TextScaler scalerOf(
    BuildContext context,
    String note,
    TextStyle style,
    double width,
  ) => AppText.fitting(context, note.replaceAll(_noWord, ''), style, width);

  @override
  Widget build(BuildContext context) {
    final shown = style.style.copyWith(color: context.colors.ink);
    return LayoutBuilder(
      builder: (context, place) {
        final scaler = scalerOf(context, note, shown, place.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final part in _parts)
              Semantics(
                container: part.isNotEmpty,
                excludeSemantics: part.isEmpty,
                child: Text(part, style: shown, textScaler: scaler),
              ),
          ],
        );
      },
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    header: true,
    child: AppText(text, AppTextStyle.sectionTitle),
  );
}

/// The whole note and nothing else, to read while cooking. Opened again, it is
/// where it was left.
class ReadNotePage extends StatefulWidget {
  const ReadNotePage(
    this.note, {
    super.key,
    required this.title,
    this.hint,
    this.onChange,
  });

  final String note;

  /// The name of the recipe.
  final String title;
  final String? hint;

  /// Called when this page is closed.
  final VoidCallback? onChange;

  @override
  State<ReadNotePage> createState() => _ReadNotePageState();
}

class _ReadNotePageState extends State<ReadNotePage> {
  /// How far the last note was read, until the app is closed.
  static (String note, double offset)? _place;

  late final _scroll = ScrollController(
    initialScrollOffset: switch (_place) {
      (final note, final offset) when note == widget.note => offset,
      _ => 0,
    },
  );

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => _place = (widget.note, _scroll.offset));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: widget.title,
      onBack: () => closePage(context),
      scroll: _scroll,
      foot: [
        if (widget.onChange case final onChange?)
          AppButton(
            texts.changeNote,
            kind: ButtonKind.secondary,
            onTap: () {
              if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
              closePage(context);
              onChange();
            },
          ),
      ],
      children: [
        _Heading(texts.note),
        if (widget.hint case final hint?) AppNote(hint),
        NoteText(_shown(widget.note), AppTextStyle.lead),
      ],
    );
  }
}

/// The field for the note of the meal of [cooking]. What is typed is stored
/// while the user types, like every other change of a meal, so it is there again
/// after the app was closed.
class WriteNotePage extends StatefulWidget {
  const WriteNotePage({
    super.key,
    required this.cooking,
    required this.title,
    this.store,
    this.onDone = closePage,
    this.onLeave = closePage,
  });

  final Cooking cooking;

  /// The name of the recipe.
  final String title;

  /// What "Save" does before [onDone]. Without it the button only says "Done".
  final Future<void> Function()? store;

  /// Both get the context of this page once the note is stored. [onLeave] is for
  /// the way back.
  final void Function(BuildContext context) onDone;
  final void Function(BuildContext context) onLeave;

  @override
  State<WriteNotePage> createState() => _WriteNotePageState();
}

class _WriteNotePageState extends State<WriteNotePage>
    with Saving, WidgetsBindingObserver {
  late String? _stored = widget.cooking.meal?.note;
  late final _controller = TextEditingController(text: _stored);

  /// Whether nothing was written yet. Whoever has a note wants to see it first,
  /// without a keyboard over it.
  late final _isNew = _stored == null;
  Timer? _timer;

  /// What is being stored at the moment.
  Future<void>? _storing;

  /// By how much the last thing that was put in was too long.
  int? _over;

  /// Whether what is typed now no longer counts.
  var _isOver = false;

  /// So much can be lost if the phone dies while somebody types.
  static const _pause = Duration(milliseconds: 500);

  /// From here on the page says how much room there is.
  static const _littleRoom = 500;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    // Closed from outside, for example by a page above it.
    if (!_isOver) _storeNow().ignore();
    _controller.dispose();
    super.dispose();
  }

  /// Android can end the app at any time after this without another word.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_storeAside());
  }

  String? get _typed => tidyNote(_controller.text);

  /// Whether something typed is not stored, or something else is on its way.
  bool get _isChanged => _storing != null || _typed != _stored;

  void _onTyped(String text) {
    setState(() => _over = null);
    _timer ??= Timer(_pause, () => unawaited(_storeAside()));
  }

  void _onTooLong(int over) => setState(() => _over = over);

  /// Done when all that is typed until then is stored. One at a time: only then
  /// is it known what is stored.
  Future<void> _storeNow() =>
      _storing ??= _storeAll().whenComplete(() => _storing = null);

  Future<void> _storeAll() async {
    while (!_isOver) {
      _timer?.cancel();
      _timer = null;
      final note = _typed;
      if (note == _stored) return;
      await widget.cooking.setNote(note);
      _stored = note;
    }
  }

  /// While the user goes on typing. If it fails, the page says so, and the next
  /// letter tries again.
  Future<void> _storeAside() async {
    if (_isOver || isSaving) return;
    StoreProblem? problem;
    try {
      await _storeNow();
    } catch (error) {
      problem = asStoreException(error).problem;
    }
    if (mounted && !isSaving && problem != saveProblem) {
      setState(() => saveProblem = problem);
    }
  }

  Future<void> _finish({required bool isDone}) async {
    if (isSaving || _isOver) return;
    final store = isDone ? widget.store : null;
    if (store != null || _isChanged) {
      final isStored = await save(() async {
        await _storeNow();
        await store?.call();
      });
      if (!isStored || !mounted) return;
    }
    // Asked what to do with the changes, the user can still come back here.
    _isOver = store != null;
    isDone ? widget.onDone(context) : widget.onLeave(context);
  }

  /// If the phone is full, nobody must be held here.
  void _drop() {
    if (isSaving || isHasty) return;
    _isOver = true;
    closePage(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final room = mostNoteLength - _controller.text.length;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) unawaited(_finish(isDone: false));
      },
      child: AppPage(
        title: widget.title,
        onBack: () => unawaited(_finish(isDone: false)),
        // Otherwise it stands below ten thousand letters.
        isFootPinned: true,
        foot: [
          // Here, because the end of a long note can be out of sight.
          if (_over case final over?)
            Semantics(
              liveRegion: true,
              child: AppNote(
                texts.noteTooLong(over, mostNoteLength),
                icon: AppIcons.warning,
                isWarning: true,
              ),
            )
          else if (room <= _littleRoom)
            AppNote(texts.noteRoom(room)),
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            widget.store == null ? texts.done : texts.save,
            onTap: () {
              if (!isHasty) unawaited(_finish(isDone: true));
            },
          ),
          if (saveProblem != null)
            AppButton(texts.dontSave, kind: ButtonKind.quiet, onTap: _drop),
        ],
        children: [
          AppField(
            texts.note,
            controller: _controller,
            hint: texts.noteHint,
            lines: context.hasLargeText ? 3 : 6,
            hasFocusAtFirst: _isNew,
            // What is typed while "Save" is at work would come too late.
            isLocked: isSaving,
            inputFormatters: [_WholeOrNothing(_onTooLong)],
            onChanged: _onTyped,
          ),
        ],
      ),
    );
  }
}

/// Takes no part of a text that does not fit: half a recipe that was pasted
/// would look like a whole one.
class _WholeOrNothing extends TextInputFormatter {
  _WholeOrNothing(this.onTooLong);

  final void Function(int over) onTooLong;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final length = newValue.text.length;
    if (length <= mostNoteLength || length < oldValue.text.length) {
      return newValue;
    }
    onTooLong(length - mostNoteLength);
    return oldValue;
  }
}
