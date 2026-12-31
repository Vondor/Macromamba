// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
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

  /// Whether [checkLabel] finds something in the values that looks wrong.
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
    _asked.add(now);
    final client = _newClient()
      ..userAgent = _userAgent
      ..connectionTimeout = timeout
      // Not one that a variable of the system names.
      ..findProxy = (_) => 'DIRECT';
    try {
      return await _ask(client, barcode).timeout(timeout);
    } on TimeoutException {
      return const LookupFailed(LookupProblem.slow);
    } on SocketException {
      return const LookupFailed(LookupProblem.offline);
    } catch (_) {
      // Broken off, a wrong certificate, or not readable.
      return const LookupFailed(LookupProblem.unavailable);
    } finally {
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

  Future<Lookup> _ask(HttpClient client, String barcode) async {
    final request = await client.getUrl(addressOf(barcode));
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
              hasDoubts: checkLabel(values, isSurelyCalories: true).isNotEmpty,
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
  Nutrient.salt: _readGrams(its['salt']),
});

/// Pure fat has 900 kcal.
const _mostCalories = 900;

/// Values that no food has.
class _Nonsense implements Exception {
  const _Nonsense();
}

Amount _readEnergy(Map<String, Object?> its) {
  for (final name in const ['energy-kcal', 'energy-kj', 'energy']) {
    final read = _readAmount(its[name], const {
      'kcal': 1,
      'kj': 1 / kilojoulesPerCalorie,
    });
    if (_isMore(read, _mostCalories)) throw const _Nonsense();
    if (read is! UnknownAmount) return read;
  }
  return const Amount.unknown();
}

Amount _readGrams(Object? json) {
  final read = _readAmount(json, const {'g': 1, 'mg': 1e-3, 'µg': 1e-6});
  if (_isMore(read, 100)) throw const _Nonsense();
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
  // Their own calculation, for salt from sodium.
  final value = json['value'] ?? json['value_computed'];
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

/// A line of text as a page can show it: without line breaks and without signs
/// that turn the text around it. Null if there is nothing to see.
String? _readText(Object? json, {int most = 100}) {
  if (json is! String) return null;
  // Before anything is searched in it.
  final start = String.fromCharCodes(json.runes.take(most * 4));
  final line = trimmedName(start.replaceAll(_unseen, ' '));
  final text = trimmedName(String.fromCharCodes(line.runes.take(most)));
  return hasVisible(text) ? text : null;
}
