// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// What the user can switch on for syncing, each on its own (M6.2). A device
/// knows another one's changes per area, because it may get only one of them.
enum SyncArea { kitchen, days, body }

/// The kinds of things that own devices share. A recipe has its ingredients
/// with it. Not here, because they stay on their device: the settings, the
/// unfinished meal and the copy in which a recipe is being changed.
enum SyncKind {
  device(SyncArea.kitchen),
  folder(SyncArea.kitchen),
  recipe(SyncArea.kitchen),
  food(SyncArea.kitchen),
  product(SyncArea.kitchen),
  unitWeight(SyncArea.kitchen),
  pot(SyncArea.days),
  potChange(SyncArea.days),
  dayEntry(SyncArea.days),
  target(SyncArea.body),

  /// One thing, always with the id [bodyId], so that a later answer replaces an
  /// earlier one whatever the clocks say.
  bodyData(SyncArea.body);

  const SyncKind(this.area);

  final SyncArea area;
}

/// The id of the only [SyncKind.bodyData].
const bodyId = '00000000000000000000000000000000';

/// Which thing: its kind and its id as it is stored.
typedef ThingKey = (SyncKind, String);

/// What the user has written, by the names of the columns in
/// docs/DATA_FORMAT.md, without those that say who wrote it and when. The rules
/// look at few of them, so whatever a later version stores comes along
/// untouched. The folder of a recipe is not in it: that is a move.
final class Content {
  const Content(this.values, {this.parts = const []});

  final Map<String, Object?> values;

  /// The ingredients of a recipe, in their order.
  final List<Map<String, Object?>> parts;

  Object? operator [](String column) => values[column];

  /// Whether the user would call it the same. The name and values of an own
  /// food in a recipe are only copies: what counts is what the food says now.
  bool isSameAs(Content other) =>
      sameMap(values, other.values) &&
      parts.length == other.parts.length &&
      parts.indexed.every(
        (it) => sameMap(_withoutCopy(it.$2), _withoutCopy(other.parts[it.$1])),
      );

  static Map<String, Object?> _withoutCopy(Map<String, Object?> part) =>
      part['food_source'] == 'own'
      ? ({...part}
          ..remove('food_name')
          ..remove('nutrients'))
      : part;

  /// The same version on two devices, which can differ in one point: when the
  /// user corrects a package, its ingredients become ones of the new own food,
  /// and that is no edit of the recipe. The own food goes before the package. Once
  /// that food is erased, the package can have its values on one device and those
  /// from before on another: then the order of the texts decides, as both must
  /// take the same.
  Content joinedWith(Content other) {
    if (identical(this, other) || parts.length != other.parts.length) {
      return this;
    }
    return Content(
      values,
      parts: [
        for (final (i, it) in parts.indexed)
          _isInPlaceOf(other.parts[i], it) ? other.parts[i] : it,
      ],
    );
  }

  static bool _isInPlaceOf(Map<String, Object?> one, Map<String, Object?> it) {
    final isOwn = one['food_source'] == 'own';
    if (isOwn != (it['food_source'] == 'own')) return isOwn;
    final byKey = '${one['food_key']}'.compareTo('${it['food_key']}');
    // The copies of an own food don't count.
    return byKey != 0
        ? byKey > 0
        : !isOwn && _copyOf(one).compareTo(_copyOf(it)) > 0;
  }

  static String _copyOf(Map<String, Object?> part) =>
      '${part['nutrients']} ${part['food_name']}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Content &&
          sameMap(values, other.values) &&
          parts.length == other.parts.length &&
          parts.indexed.every((it) => sameMap(it.$2, other.parts[it.$1]));

  @override
  int get hashCode =>
      Object.hash(Object.hashAllUnordered(values.values), parts.length);
}

bool sameMap<K, V>(Map<K, V> one, Map<K, V> other) =>
    identical(one, other) ||
    one.length == other.length &&
        one.entries.every(
          (it) => other.containsKey(it.key) && other[it.key] == it.value,
        );
