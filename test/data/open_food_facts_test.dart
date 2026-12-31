// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_food_facts.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/rounding.dart';

import 'product_answers.dart';

/// Stands in for Open Food Facts on this computer. It sees the bytes as they
/// go out, before anything is encrypted.
class _Server {
  _Server._(this._socket);

  static Future<_Server> start(
    FutureOr<void> Function(Socket socket) answer,
  ) async {
    final server = _Server._(
      await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server._socket.close);
    server._socket.listen((socket) {
      final seen = StringBuffer();
      server.requests.add(seen);
      socket.done.ignore();
      var isAnswered = false;
      socket.listen((bytes) async {
        seen.write(latin1.decode(bytes));
        if (isAnswered || !'$seen'.contains('\r\n\r\n')) return;
        isAnswered = true;
        await answer(socket);
      }, onError: (_) {});
    });
    return server;
  }

  final ServerSocket _socket;
  final requests = <StringBuffer>[];

  /// Where the app wanted to connect to.
  final wanted = <Uri>[];

  HttpClient client() =>
      HttpClient()
        ..connectionFactory = (uri, proxyHost, proxyPort) {
          wanted.add(uri);
          expect(proxyHost, isNull);
          return Socket.startConnect(_socket.address, _socket.port);
        };
}

void _reply(
  Socket socket,
  String body, {
  String status = '200 OK',
  String more = '',
}) {
  final bytes = utf8.encode(body);
  socket
    ..write(
      'HTTP/1.1 $status\r\ncontent-type: application/json\r\n'
      '${more}content-length: ${bytes.length}\r\n\r\n',
    )
    ..add(bytes);
}

void main() {
  Future<LookupProblem> problemOf(Future<Lookup> lookup) async =>
      ((await lookup) as LookupFailed).problem;

  group('the request', () {
    test(
      'has the barcode, the app and our address in it, and that is all',
      () async {
        final server = await _Server.start((it) => _reply(it, found()));
        final answer = await OpenFoodFacts(
          version: '0.261231.4',
          client: server.client,
        ).lookUp(oatBarcode);
        expect((answer as ProductFound).product.name, 'Oat biscuits');
        expect('${server.requests.single}'.split('\r\n')..sort(), [
          '',
          '',
          'GET /api/v3.6/product/2900000000018'
              '?fields=code%2Cproduct_name%2Cquantity%2Cnutrition HTTP/1.1',
          'accept-encoding: gzip',
          'connection: close',
          'host: world.openfoodfacts.org',
          'user-agent: Macromamba/0.261231.4 (dev@serpentsoftware.de)',
        ]);
        final wanted = server.wanted.single;
        expect(wanted.scheme, 'https');
        expect(wanted.host, 'world.openfoodfacts.org');
        expect(wanted.port, 443);
      },
    );

    test('is not encrypted by the stand-in, but by the real app', () {
      // The real client builds a connection with TLS for this scheme.
      expect(OpenFoodFacts.addressOf(oatBarcode).scheme, 'https');
    });

    test('does not follow to another address', () async {
      final server = await _Server.start(
        (it) => _reply(
          it,
          '',
          status: '302 Found',
          more: 'location: https://made-up.example/$oatBarcode\r\n',
        ),
      );
      final list = OpenFoodFacts(version: '1', client: server.client);
      expect(
        await problemOf(list.lookUp(oatBarcode)),
        LookupProblem.unavailable,
      );
      expect(server.wanted, hasLength(1));
    });

    test('goes out at most 15 times a minute', () async {
      final server = await _Server.start((it) => _reply(it, notFound()));
      var now = Duration.zero;
      final list = OpenFoodFacts(
        version: '1',
        client: server.client,
        clock: () => now,
      );
      for (var i = 0; i < 15; i++) {
        expect(await list.lookUp(oatBarcode), isA<ProductMissing>());
        now += const Duration(seconds: 1);
      }
      expect(await problemOf(list.lookUp(oatBarcode)), LookupProblem.tooMany);
      expect(server.wanted, hasLength(15));
      now = const Duration(seconds: 60);
      expect(await list.lookUp(oatBarcode), isA<ProductMissing>());
      expect(await problemOf(list.lookUp(oatBarcode)), LookupProblem.tooMany);
      expect(server.wanted, hasLength(16));
    });
  });

  group('the way there', () {
    test('no connection', () async {
      final list = OpenFoodFacts(
        version: '1',
        client: () =>
            HttpClient()
              ..connectionFactory = (_, _, _) =>
                  throw const SocketException('Failed host lookup'),
      );
      expect(await problemOf(list.lookUp(oatBarcode)), LookupProblem.offline);
    });

    test('tries without a connection don\'t count as asked', () async {
      final server = await _Server.start((it) => _reply(it, notFound()));
      var isOnline = false;
      final list = OpenFoodFacts(
        version: '1',
        client: () => isOnline
            ? server.client()
            : (HttpClient()
                ..connectionFactory = (_, _, _) =>
                    throw const SocketException('Failed host lookup')),
        clock: () => Duration.zero,
      );
      for (var i = 0; i < 20; i++) {
        expect(await problemOf(list.lookUp(oatBarcode)), LookupProblem.offline);
      }
      isOnline = true;
      for (var i = 0; i < 15; i++) {
        expect(await list.lookUp(oatBarcode), isA<ProductMissing>());
      }
      expect(await problemOf(list.lookUp(oatBarcode)), LookupProblem.tooMany);
    });

    test('no answer in time, also if it comes in drops', () async {
      for (final isSlow in [true, false]) {
        final server = await _Server.start((it) async {
          if (isSlow) return;
          it.write('HTTP/1.1 200 OK\r\ncontent-length: 9999\r\n\r\n');
          for (var i = 0; i < 100; i++) {
            it.write(' ');
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        });
        final list = OpenFoodFacts(
          version: '1',
          client: server.client,
          timeout: const Duration(milliseconds: 300),
        );
        expect(await problemOf(list.lookUp(oatBarcode)), LookupProblem.slow);
      }
      expect(OpenFoodFacts(version: '1').timeout, const Duration(seconds: 10));
    });

    for (final (name, status, problem) in [
      ('they find it too much', '429 Too Many Requests', LookupProblem.tooMany),
      ('they have trouble', '503 Unavailable', LookupProblem.unavailable),
      ('they refuse', '403 Forbidden', LookupProblem.unavailable),
    ]) {
      test(name, () async {
        final server = await _Server.start(
          (it) => _reply(it, '<html></html>', status: status),
        );
        final list = OpenFoodFacts(version: '1', client: server.client);
        expect(await problemOf(list.lookUp(oatBarcode)), problem);
      });
    }

    test('an answer that is too long is not read to its end', () async {
      final server = await _Server.start(
        (it) => _reply(it, found(name: 'x' * 600000)),
      );
      final list = OpenFoodFacts(version: '1', client: server.client);
      expect(
        await problemOf(list.lookUp(oatBarcode)),
        LookupProblem.unavailable,
      );
    });

    test('an answer that breaks off, or is no answer of theirs', () async {
      for (final body in [
        found().substring(0, 200),
        '<html>Please log in to this network</html>',
        '',
        '[]',
        '{}',
        '{"status":"success","result":{"id":"product_found"}}',
        // Of another product.
        found(code: '2900000000025'),
      ]) {
        final server = await _Server.start((it) => _reply(it, body));
        final list = OpenFoodFacts(version: '1', client: server.client);
        expect(
          await problemOf(list.lookUp(oatBarcode)),
          LookupProblem.unavailable,
          reason: body,
        );
      }
    });

    test('unknown to them, with their status 404', () async {
      final server = await _Server.start(
        (it) => _reply(it, notFound(), status: '404 Not Found'),
      );
      final list = OpenFoodFacts(version: '1', client: server.client);
      expect(await list.lookUp(oatBarcode), isA<ProductMissing>());
    });
  });

  group('the answer', () {
    ListedProduct product(String answer) =>
        (readAnswer(answer, oatBarcode) as ProductFound).product;
    ListedProduct withSets(List<Object?> sets) => product(found(sets: sets));
    ListedProduct withValues(Map<String, Object?> its) =>
        withSets([inputSet(its)]);

    test('of a biscuit: kilojoules become calories, and a missing salt '
        'stays missing', () {
      final it = product(found());
      expect(it.name, 'Oat biscuits');
      expect(it.quantity, '300 g');
      expect(it.barcode, oatBarcode);
      expect(it.isPer100Millilitres, isFalse);
      expect(it.hasDoubts, isFalse);
      expect(
        roundForDisplay(
          it.per100Grams[Nutrient.calories],
          Nutrient.calories,
          ShownFor.per100Grams,
        ),
        isA<ShownNumber>().having((it) => it.value, 'number', 452),
      );
      expect(it.per100Grams[Nutrient.fat], Amount.known(18));
      expect(it.per100Grams[Nutrient.saturatedFat], Amount.known(2.4));
      expect(it.per100Grams[Nutrient.carbohydrates], Amount.known(62));
      expect(it.per100Grams[Nutrient.sugar], Amount.known(21));
      expect(it.per100Grams[Nutrient.fibre], Amount.known(6.5));
      expect(it.per100Grams[Nutrient.protein], Amount.known(8));
      expect(it.per100Grams[Nutrient.salt], const Amount.unknown());
      expect(it.per100Grams[Nutrient.iron], const Amount.unknown());
    });

    test('kilocalories as printed come before kilojoules', () {
      final it = withValues(nutrients({'energy-kj': 1891, 'energy-kcal': 450}));
      expect(it.per100Grams[Nutrient.calories], Amount.known(450));
    });

    test('a real zero is a zero', () {
      final it = withValues(nutrients({'energy-kcal': 0, 'fat': 0}));
      expect(it.per100Grams[Nutrient.fat], Amount.known(0));
      expect(it.per100Grams[Nutrient.protein], const Amount.unknown());
    });

    test('an empty value, a unit in milligrams, more and less than', () {
      final it = withValues({
        'fat': {'value': null, 'unit': 'g'},
        'salt': {'value': 250, 'unit': 'mg'},
        'sugars': {'value': 0.5, 'unit': 'g', 'modifier': '<'},
        'fiber': {'value': 3, 'unit': 'g', 'modifier': '>'},
        'proteins': {'value_computed': 7, 'unit': 'g'},
      });
      expect(it.per100Grams[Nutrient.fat], const Amount.unknown());
      expect(it.per100Grams[Nutrient.salt], Amount.known(0.25));
      expect(it.per100Grams[Nutrient.sugar], const Amount.unknown());
      expect(it.per100Grams[Nutrient.fibre], Amount.atLeast(3));
      expect(it.per100Grams[Nutrient.protein], const Amount.unknown());
    });

    test('what the list has worked out is not on the package, only salt from '
        'sodium is', () {
      const computed = {'unit': 'kcal', 'value_computed': 442};
      final parts = nutrients({'fat': 18, 'carbohydrates': 62, 'proteins': 8});
      final it = withValues({
        ...parts,
        'energy-kj': {'value': 1500, 'unit': 'kJ', 'value_computed': 1850},
        'energy-kcal': computed,
      });
      expect(
        (it.per100Grams[Nutrient.calories] as KnownAmount).value,
        closeTo(358.5, 0.1),
      );
      expect(
        withValues({...parts, 'energy-kcal': computed})
            .per100Grams[Nutrient.calories],
        const Amount.unknown(),
      );
      // Nor is there a product if nothing else is known.
      expect(
        readAnswer(
          found(
            sets: [
              inputSet({'energy-kcal': computed}),
            ],
          ),
          oatBarcode,
        ),
        isA<ProductWithoutValues>(),
      );
      Amount salt([Object? modifier]) => withValues({
        ...parts,
        'sodium': {'value': 0.4, 'unit': 'g', 'modifier': ?modifier},
        'salt': {'value_computed': 1, 'unit': 'g'},
      }).per100Grams[Nutrient.salt];
      expect(salt(), Amount.known(1));
      expect(salt('<'), const Amount.unknown());
    });

    test('kcal and kJ, or salt and sodium, that contradict are doubted', () {
      for (final (its, isDoubted) in [
        ({'energy-kcal': 400, 'energy-kj': 400}, true),
        ({'energy-kcal': 400, 'energy': 400}, true),
        ({'energy-kcal': 452, 'energy-kj': 1891}, false),
        // Pure fat, and sugar: other factors, both right.
        ({'energy-kcal': 900, 'energy-kj': 3700}, false),
        ({'energy-kcal': 400, 'energy-kj': 1700}, false),
        // Rounded.
        ({'energy-kcal': 1, 'energy-kj': 2}, false),
        ({'salt': 1.2, 'sodium': 1.2}, true),
        ({'salt': 1.2, 'sodium': 0.48}, false),
        ({'salt': 0.1, 'sodium': 0.02}, false),
        ({'salt': 1.2}, false),
      ]) {
        expect(withValues(nutrients(its)).hasDoubts, isDoubted, reason: '$its');
      }
    });

    test('values for a portion or for the cooked food do not count', () {
      final its = nutrients(oatValues);
      for (final set in [
        inputSet(its, per: 'serving'),
        inputSet(its, preparation: 'prepared'),
        inputSet(its, source: 'estimate'),
        inputSet({}),
        {'made': 'up'},
        null,
      ]) {
        expect(
          readAnswer(found(sets: [set]), oatBarcode),
          isA<ProductWithoutValues>(),
          reason: '$set',
        );
      }
      // Not even if they come first.
      final it = withSets([
        inputSet(nutrients({'fat': 5}), per: 'serving'),
        inputSet(its),
      ]);
      expect(it.per100Grams[Nutrient.fat], Amount.known(18));
    });

    test('their own mixture with estimates is not used', () {
      final answer = found(
        nutrition: {
          'aggregated_set': inputSet(nutrients(oatValues)),
          'input_sets': <Object?>[],
        },
      );
      expect(readAnswer(answer, oatBarcode), isA<ProductWithoutValues>());
      expect(
        readAnswer(found(nutrition: <String, Object?>{}), oatBarcode),
        isA<ProductWithoutValues>(),
      );
    });

    test('a drink has values for 100 ml', () {
      final it = withSets([
        inputSet(nutrients({'energy-kcal': 42}), per: '100ml'),
      ]);
      expect(it.isPer100Millilitres, isTrue);
    });

    test('nonsense is refused', () {
      for (final its in [
        nutrients({'fat': 900}),
        nutrients({'fat': -1}),
        nutrients({'energy-kcal': 5000}),
        nutrients({'energy-kj': 9000}),
        {
          'fat': {'value': '18', 'unit': 'g'},
        },
        {
          'fat': {'value': 18, 'unit': 'spoons'},
        },
        {
          'fat': {'value': 18},
        },
        {'fat': 18},
      ]) {
        final answer = readAnswer(found(sets: [inputSet(its)]), oatBarcode);
        expect(
          (answer as LookupFailed).problem,
          LookupProblem.nonsense,
          reason: '$its',
        );
      }
      expect(
        withValues(nutrients({'fat': 60, 'proteins': 60})).hasDoubts,
        isTrue,
      );
    });

    test('names are cleaned, and a product may have none', () {
      expect(product(found(name: null)).name, isNull);
      expect(product(found(name: 7)).name, isNull);
      expect(product(found(name: ' \u200b\n ')).name, isNull);
      expect(
        product(found(name: ' Oat\n\u202ebiscuits ')).name,
        'Oat biscuits',
      );
      expect(product(found(name: '🍪' * 5000)).name!.runes, hasLength(100));
      expect(product(found(quantity: 300)).quantity, isNull);
    });

    test('signs written as on web pages are shown, and halves of a sign are '
        'removed', () {
      for (final (written, name) in [
        ('&quot;Oat&quot; &amp; honey', '"Oat" & honey'),
        ('Kim&#39;s &#x26; Jo&apos;s &lt;3', "Kim's & Jo's <3"),
        // Once only, and what is none stays.
        ('A &amp;quot; B', 'A &quot; B'),
        (
          'Salt & pepper; &made; &#9999999;',
          'Salt & pepper; &made; &#9999999;',
        ),
        // Not a way to bring in what is removed otherwise.
        ('Oat&#8238; bis&#xd83c;cuits', 'Oat biscuits'),
        ('Oat \ud83cbiscuits\udf6a', 'Oat biscuits'),
        ('Oat 🍪', 'Oat 🍪'),
      ]) {
        expect(product(found(name: written)).name, name, reason: written);
      }
      expect(product(found(name: '\ud83c')).name, isNull);
    });

    test('zeros at the front make no other product', () {
      const stored = '0200000000004';
      final answer = readAnswer(found(code: '200000000004'), stored);
      expect((answer as ProductFound).product.barcode, stored);
    });

    test('what is no food is not known either', () {
      expect(
        readAnswer(
          notFound(id: 'product_found_with_a_different_product_type'),
          oatBarcode,
        ),
        isA<ProductMissing>(),
      );
    });
  });
}
