import 'package:flutter_test/flutter_test.dart';
import 'package:pecule/core/search.dart';

void main() {
  test('a search finds a text whatever the case and the accents', () {
    expect(matchesSearch('Épargne', 'epar'), isTrue);
    expect(matchesSearch('Epargne', 'ÉPAR'), isTrue);
    expect(matchesSearch('E\u0301pargne', 'épar'), isTrue);
    expect(matchesSearch('Cœur & santé', 'coeur & sante'), isTrue);
    expect(matchesSearch('Frais d’école', "d'ecole"), isTrue);
    expect(matchesSearch('Épargne', 'loyer'), isFalse);
  });

  test('a search ignores the spaces around it, and empty finds all', () {
    expect(matchesSearch('Courses', ' cour '), isTrue);
    expect(matchesSearch('Courses', '  '), isTrue);
  });

  test('two texts are the same but for case and accents', () {
    expect(sameText('PEAGE ', 'Péage'), isTrue);
    expect(sameText('Péage', 'Péages'), isFalse);
  });
}
