// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../domain/label_check.dart';
import '../domain/label_number.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/recipe_names.dart';
import 'food.dart';
import 'product_store.dart';

/// Where the app gets the values of packaged products, as its pages name it.
const openFoodFactsName = 'Open Food Facts';
const openFoodFactsAddress = 'https://world.openfoodfacts.org';

/// The licence of the list, and that of what is in it (docs/THIRD_PARTY.md).
const openFoodFactsLicence = 'Open Database License (ODbL) 1.0';
const openFoodFactsLicenceLink =
    'https://opendatacommons.org/licenses/odbl/1.0/';
const openFoodFactsContents = 'Database Contents License (DbCL) 1.0';
const openFoodFactsContentsLink =
    'https://opendatacommons.org/licenses/dbcl/1.0/';

const _host = 'world.openfoodfacts.org';

/// They want to know who asks. Approved by the maintainer (D-039).
const _contact = 'dev@serpentsoftware.de';

/// A product as Open Food Facts has it. Volunteers fill the list, so nothing in
/// it counts before the user has compared it with the package.
final class ListedProduct implements Food {
  const ListedProduct({
    required this.barcode,
    required this.name,
    required this.quantity,
    required this.per100Grams,
    this.isPer100Millilitres = false,
    this.hasDoubts = false,
  });

  /// As it is stored.
  final String barcode;

  @override
  String get source => Product.sourceName;

  @override
  String get key => Product.keyOf(barcode);

  @override
  String get code => foodCode(source, key);

  /// Null if the list has none.
  final String? name;

  /// How much is in the package, as the list writes it, such as "300 g".
  final String? quantity;

  @override
  final Nutrients per100Grams;

  /// Then [per100Grams] are the values for 100 ml.
  final bool isPer100Millilitres;

  /// Whether [checkLabel] finds something in the values that looks wrong, or
  /// the package has the same thing twice with numbers that contradict.
  final bool hasDoubts;
}

/// What became of a lookup.
sealed class Lookup {
  const Lookup();
}

final class ProductFound extends Lookup {
  const ProductFound(this.product);

  final ListedProduct product;
}

/// The list does not have it, or not as a food.
final class ProductMissing extends Lookup {
  const ProductMissing();
}

/// The list has it, but no value per 100 g that the package has on it: none at
/// all, or only one for a portion or for the cooked food.
final class ProductWithoutValues extends Lookup {
  const ProductWithoutValues();
}

final class LookupFailed extends Lookup {
  const LookupFailed(this.problem);

  final LookupProblem problem;
}

enum LookupProblem {
  /// No connection.
  offline,

  /// No answer within ten seconds.
  slow,

  /// More than the list allows in a minute.
  tooMany,

  /// They answered, but not with what was asked for.
  unavailable,

  /// The values can't be right.
  nonsense,
}

/// Looks up products at Open Food Facts, one at a time and only when the user
/// asks for it. This is the only place where the app uses the internet. It
/// sends the barcode, the app's name and version and our address, and nothing
/// about the user (docs/privacy.md).
class OpenFoodFacts {
  OpenFoodFacts({
    required String version,
    HttpClient Function()? client,
    this.timeout = const Duration(seconds: 10),
    Duration Function()? clock,
  }) : _userAgent = 'Macromamba/${version.isEmpty ? '0' : version} ($_contact)',
       _newClient = client ?? HttpClient.new,
       _now = clock ?? _elapsed;

  final String _userAgent;
  final HttpClient Function() _newClient;
  final Duration timeout;
  final Duration Function() _now;

  /// Goes on also when somebody sets the phone's clock.
  static final _watch = Stopwatch()..start();
  static Duration _elapsed() => _watch.elapsed;

  /// When the last ones were sent.
  final _asked = <Duration>[];

  /// What Open Food Facts allows from one internet address.
  static const _mostInAMinute = 15;
  static const _minute = Duration(minutes: 1);

  /// An answer has a few thousand characters.
  static const _mostBytes = 512 * 1024;

  /// [barcode] as it is stored. Never throws.
  Future<Lookup> lookUp(String barcode) async {
    final now = _now();
    _asked.removeWhere((it) => now - it >= _minute);
    if (_asked.length >= _mostInAMinute) {
      return const LookupFailed(LookupProblem.tooMany);
    }
    // Counted at once, or several at the same time would be too many.
    _asked.add(now);
    var isSent = false;
    final client = _newClient()
      ..userAgent = _userAgent
      ..connectionTimeout = timeout
      // Not one that a variable of the system names.
      ..findProxy = (_) => 'DIRECT';
    try {
      return await _ask(
        client,
        barcode,
        onSent: () => isSent = true,
      ).timeout(timeout);
    } on TimeoutException {
      return const LookupFailed(LookupProblem.slow);
    } on SocketException {
      return const LookupFailed(LookupProblem.offline);
    } catch (_) {
      // Broken off, a wrong certificate, or not readable.
      return const LookupFailed(LookupProblem.unavailable);
    } finally {
      // Without a connection they have not seen it.
      if (!isSent) _asked.remove(now);
      client.close(force: true);
    }
  }

  /// The version of the interface is fixed: a later one may name its fields
  /// differently.
  static Uri addressOf(String barcode) => Uri.https(
    _host,
    '/api/v3.6/product/$barcode',
    {'fields': 'code,product_name,quantity,nutrition'},
  );

  Future<Lookup> _ask(
    HttpClient client,
    String barcode, {
    required void Function() onSent,
  }) async {
    final request = await client.getUrl(addressOf(barcode));
    onSent();
    request
      // One to another address would send the barcode there.
      ..followRedirects = false
      ..persistentConnection = false;
    final response = await request.close();
    switch (response.statusCode) {
      case HttpStatus.ok || HttpStatus.notFound:
        break;
      case HttpStatus.tooManyRequests:
        return const LookupFailed(LookupProblem.tooMany);
      default:
        return const LookupFailed(LookupProblem.unavailable);
    }
    final bytes = BytesBuilder(copy: false);
    await for (final part in response) {
      bytes.add(part);
      if (bytes.length > _mostBytes) {
        return const LookupFailed(LookupProblem.unavailable);
      }
    }
    return readAnswer(utf8.decode(bytes.takeBytes()), barcode);
  }
}

/// Reads what Open Food Facts answered about [barcode]. Anybody can write into
/// that list, so nothing is taken for granted. Throws a [FormatException] if it
/// is not an answer of theirs.
Lookup readAnswer(String text, String barcode) {
  final answer = jsonDecode(text);
  if (answer is! Map<String, Object?>) throw const FormatException();
  final status = answer['status'];
  final result = answer['result'];
  if (status is! String || result is! Map) throw const FormatException();
  switch (result['id']) {
    case 'product_not_found' || 'product_found_with_a_different_product_type':
      return const ProductMissing();
    case 'product_found' when status.startsWith('success'):
      break;
    default:
      throw const FormatException();
  }
  final product = answer['product'];
  if (product is! Map<String, Object?> ||
      !_isSame(product['code'] ?? answer['code'], barcode)) {
    throw const FormatException();
  }
  try {
    return _readProduct(product, barcode);
  } on _Nonsense {
    return const LookupFailed(LookupProblem.nonsense);
  }
}

/// Zeros at the front make no other product.
bool _isSame(Object? code, String barcode) {
  String bare(String it) => it.replaceFirst(RegExp('^0+'), '');
  return code is String && bare(code) == bare(barcode);
}

Lookup _readProduct(Map<String, Object?> product, String barcode) {
  final sets = switch (product['nutrition']) {
    {'input_sets': final List<Object?> sets} => sets,
    _ => const <Object?>[],
  };
  // What is printed on the package, for 100 g of what is in it. Not the
  // "aggregated_set" beside them: that one also has estimates, values worked
  // out from those for a portion, and those for the cooked food.
  for (final source in const ['manufacturer', 'packaging', 'usda']) {
    for (final per in const ['100g', '100ml']) {
      for (final it in sets) {
        if (it
            case {
              'preparation': 'as_sold',
              'source': final itsSource,
              'per': final itsPer,
              'nutrients': final Map<String, Object?> nutrients,
            }
            when itsSource == source && itsPer == per) {
          final values = _readNutrients(nutrients);
          if (values.nutrients.every((n) => values[n] is UnknownAmount)) {
            continue;
          }
          return ProductFound(
            ListedProduct(
              barcode: barcode,
              name: _readText(product['product_name']),
              quantity: _readText(product['quantity'], most: 40),
              per100Grams: values,
              isPer100Millilitres: per == '100ml',
              hasDoubts:
                  checkLabel(values, isSurelyCalories: true).isNotEmpty ||
                  _contradicts(nutrients),
            ),
          );
        }
      }
    }
  }
  return const ProductWithoutValues();
}

/// The values of a label in the EU, and fibre. All others are left out: only a
/// few products have them, and in many units.
Nutrients _readNutrients(Map<String, Object?> its) => Nutrients({
  Nutrient.calories: _readEnergy(its),
  Nutrient.fat: _readGrams(its['fat']),
  Nutrient.saturatedFat: _readGrams(its['saturated-fat']),
  // Without fibre, as on labels in the EU.
  Nutrient.carbohydrates: _readGrams(its['carbohydrates']),
  Nutrient.sugar: _readGrams(its['sugars']),
  Nutrient.fibre: _readGrams(its['fiber']),
  Nutrient.protein: _readGrams(its['proteins']),
  Nutrient.salt: _readSalt(its),
});

/// Many packages have only sodium, and the list works out the salt. That is the
/// one calculation of theirs that counts: they also work out calories from fat,
/// carbohydrates and protein, which the package may not say.
Amount _readSalt(Map<String, Object?> its) {
  final salt = its['salt'];
  if (salt is! Map<String, Object?> || salt['value'] != null) {
    return _readGrams(salt);
  }
  // "Less than" stands beside the number on the package.
  final sodium = its['sodium'];
  final modifier = [
    salt['modifier'],
    if (sodium is Map) sodium['modifier'],
  ].where((it) => it != null && it != '').firstOrNull;
  return _readGrams({
    'value': salt['value_computed'],
    'unit': salt['unit'],
    'modifier': modifier,
  });
}

/// Pure fat has 900 kcal.
const mostCalories = 900;

/// Of anything that is weighed in grams, in 100 g.
const mostGrams = 100;

/// Values that no food has.
class _Nonsense implements Exception {
  const _Nonsense();
}

const _energies = ['energy-kcal', 'energy-kj', 'energy'];
const _energyUnits = {'kcal': 1.0, 'kj': 1 / kilojoulesPerCalorie};

Amount _readEnergy(Map<String, Object?> its) {
  for (final name in _energies) {
    final read = _readAmount(its[name], _energyUnits);
    if (_isMore(read, mostCalories)) throw const _Nonsense();
    if (read is! UnknownAmount) return read;
  }
  return const Amount.unknown();
}

/// Whether kcal and kJ, or salt and sodium, are both there and one of them must
/// be wrong. The factors for labels in the EU make 4.0 to 4.3 kJ of one kcal,
/// and 2.5 g of salt of 1 g of sodium; both numbers are rounded.
bool _contradicts(Map<String, Object?> its) {
  bool differ(Iterable<double?> amounts, double room) {
    final known = amounts.nonNulls;
    if (known.isEmpty) return false;
    final most = known.reduce(math.max);
    return most - known.reduce(math.min) > math.max(room, 0.1 * most) + 1e-9;
  }

  double? read(String name, Map<String, double> units) {
    try {
      return switch (_readAmount(its[name], units)) {
        KnownAmount(:final value) => value,
        _ => null,
      };
    } on _Nonsense {
      // It is not used, or the whole answer was refused already.
      return null;
    }
  }

  final sodium = read('sodium', _gramUnits);
  return differ([for (final it in _energies) read(it, _energyUnits)], 5) ||
      differ([read('salt', _gramUnits), if (sodium != null) sodium * 2.5], 0.1);
}

const _gramUnits = {'g': 1.0, 'mg': 1e-3, 'µg': 1e-6};

Amount _readGrams(Object? json) {
  final read = _readAmount(json, _gramUnits);
  if (_isMore(read, mostGrams)) throw const _Nonsense();
  return read;
}

bool _isMore(Amount amount, num most) => switch (amount) {
  KnownAmount(:final value) || AtLeastAmount(:final value) => value > most,
  _ => false,
};

/// What there is of something, with the factor for its unit in [units].
Amount _readAmount(Object? json, Map<String, double> units) {
  if (json == null) return const Amount.unknown();
  if (json is! Map<String, Object?>) throw const _Nonsense();
  final value = json['value'];
  if (value == null) return const Amount.unknown();
  final factor = switch (json['unit']) {
    final String unit => units[unit.toLowerCase().replaceAll('μ', 'µ')],
    _ => null,
  };
  if (value is! num || !value.isFinite || value < 0 || factor == null) {
    throw const _Nonsense();
  }
  final amount = value * factor;
  return switch (json['modifier']) {
    null || '' || '=' || '~' => Amount.known(amount),
    '>' || '>=' || '≥' => Amount.atLeast(amount),
    // Less than that can be nothing at all.
    _ => const Amount.unknown(),
  };
}

final _unseen = RegExp(r'[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\s]+', unicode: true);

/// Their old entries have these instead of the signs, as web pages do.
final _entity = RegExp('&(?:#([0-9]{1,7})|#[xX]([0-9a-fA-F]{1,6})|([a-z]+));');
const _named = {
  'quot': '"',
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'apos': "'",
  'nbsp': ' ',
};

String _withoutEntities(String text) => text.replaceAllMapped(_entity, (it) {
  if (it[3] case final name?) return _named[name] ?? it[0]!;
  final code = it[1] == null ? int.parse(it[2]!, radix: 16) : int.parse(it[1]!);
  return code > 0x10ffff ? it[0]! : String.fromCharCode(code);
});

/// Half of a sign, which nothing can show.
bool _isHalf(int rune) => rune >= 0xd800 && rune <= 0xdfff;

/// A line of text as a page can show it: without line breaks and without signs
/// that turn the text around it. Null if there is nothing to see.
String? _readText(Object? json, {int most = 100}) {
  if (json is! String) return null;
  // Before anything is searched in it.
  final start = String.fromCharCodes(
    _withoutEntities(String.fromCharCodes(json.runes.take(most * 4))).runes
        .where((it) => !_isHalf(it)),
  );
  final line = trimmedName(start.replaceAll(_unseen, ' '));
  final text = trimmedName(String.fromCharCodes(line.runes.take(most)));
  return hasVisible(text) ? text : null;
}
