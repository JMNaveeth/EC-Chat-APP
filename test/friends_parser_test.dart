import 'package:flutter_test/flutter_test.dart';

import 'package:ec_chat/core/constants/app_languages.dart';
import 'package:ec_chat/features/friends/data/friends_repository.dart';

void main() {
  group('FriendsRepository.extractProfileId', () {
    test('extracts uppercase EC-XXXXXXXX IDs and QR payloads', () {
      expect(
        FriendsRepository.extractProfileId('EC-12AB34CD'),
        'EC-12AB34CD',
      );
      expect(
        FriendsRepository.extractProfileId('  ec-99zz00aa  '),
        'EC-99ZZ00AA',
      );
      expect(
        FriendsRepository.extractProfileId('ecchat://add/EC-A1B2C3D4'),
        'EC-A1B2C3D4',
      );
    });

    test('returns null for invalid profile IDs', () {
      expect(FriendsRepository.extractProfileId(''), isNull);
      expect(FriendsRepository.extractProfileId('EC-123'), isNull);
      expect(FriendsRepository.extractProfileId('INVALID-12345678'), isNull);
    });
  });

  group('kSupportedLanguages', () {
    test('contains 17+ languages including all required ones', () {
      expect(kSupportedLanguages.length, greaterThanOrEqualTo(17));
      final names = kSupportedLanguages.map((l) => l.name).toSet();
      for (final requiredLang in const [
        'Tamil',
        'Hindi',
        'Telugu',
        'Kannada',
        'Malayalam',
        'Sinhala',
        'English',
        'Arabic',
        'French',
        'Spanish',
        'Japanese',
        'Korean',
        'Chinese',
      ]) {
        expect(names.contains(requiredLang), isTrue);
      }
    });
  });
}
