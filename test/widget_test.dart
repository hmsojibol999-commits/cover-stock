import 'dart:io';
import 'package:cover_stock/store.dart';
import 'package:flutter_test/flutter_test.dart' hide find;

void main() {
  final groups = decode(File('assets/data.json').readAsStringSync());

  test('owner data has three flat glass groups', () {
    expect(groups.map((g) => g.type), ['flat', 'flat', 'flat']);
  });

  test('search ignores case and spaces and keeps groups apart', () {
    expect(find(groups, 'y 20').length, 1);
    expect(find(groups, 'vivo y29').length, 2);
    expect(find(groups, 'C3').length, 1);
    expect(find(groups, 'zzz'), isEmpty);
  });

  test('short brand names work', () {
    expect(find(groups, 'RM A1'), find(groups, 'Redmi A1'));
    expect(find(groups, 'R-ME C55').length, 1);
    expect(canonicalBrand(groups, '1+'), 'OnePlus');
  });

  test('partial text only suggests', () {
    expect(find(groups, 'Y2'), isEmpty);
    expect(suggest(groups, 'Y2'), isNotEmpty);
    expect(suggest(groups, 'y'), isEmpty);
  });

  test('duplicates are refused and data survives a round trip', () {
    expect(groups.first.add('vivo', 'y-20'), isFalse);
    expect(encode(decode(encode(groups))), encode(groups));
  });
}
