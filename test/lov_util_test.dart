import 'package:flutter_test/flutter_test.dart';

import 'package:bigpay/data/models/collection/lov.dart';
import 'package:bigpay/utils/lov.util.dart';

void main() {
  group('Lov.fromMap', () {
    test('reads the form definition casing', () {
      final lov = Lov.fromMap({'lovTitle': 'Video', 'lovValue': 'Video'});

      expect(lov.lovTitle, 'Video');
      expect(lov.lovValue, 'Video');
    });

    test('reads the casing verification builds options with', () {
      final lov = Lov.fromMap({
        'LovTitle': 'FixData - 17.79MB (GHS 0.50)',
        'LovValue': '{"amount":"0.50","lovValue":"MTNDB1"}',
        'lovType': 0,
      });

      expect(lov.lovTitle, 'FixData - 17.79MB (GHS 0.50)');
      expect(lov.lovValue, '{"amount":"0.50","lovValue":"MTNDB1"}');
    });

    test('coerces a numeric value instead of throwing', () {
      expect(Lov.fromMap({'lovTitle': 1, 'lovValue': 2}).lovValue, '2');
    });
  });

  group('verifiedLov', () {
    /// The shape MTN Data returns for `BundleType` after `verifyForm`.
    final bundleType = [
      {
        'LovTitle': 'FixData - 17.79MB (GHS 0.50)',
        'LovValue': '{"amount":"0.50","lovValue":"MTNDB1","lovId":"MTNDB1"}',
        'lovType': 0,
      },
      {
        'LovTitle': 'FixData - 349.24MB (GHS 3.00)',
        'LovValue': '{"amount":"3.00","lovValue":"MTNDB3","lovId":"MTNDB3"}',
        'lovType': 0,
      },
    ];

    test('turns a verified option list into options', () {
      final options = verifiedLov(bundleType);

      expect(options, isNotNull);
      expect(options, hasLength(2));
      expect(options!.first.lovTitle, 'FixData - 17.79MB (GHS 0.50)');
      expect(options.last.lovTitle, 'FixData - 349.24MB (GHS 3.00)');
      expect(options.first.lovValue, contains('MTNDB1'));
    });

    test('accepts the lowercase casing too', () {
      final options = verifiedLov([
        {'lovTitle': 'Video', 'lovValue': 'Video'},
      ]);

      expect(options, hasLength(1));
      expect(options!.single.lovValue, 'Video');
    });

    test('treats a scalar as a value, not options', () {
      expect(verifiedLov('MTNDB'), isNull);
      expect(verifiedLov(42), isNull);
      expect(verifiedLov(null), isNull);
      expect(verifiedLov(const <dynamic>[]), isNull);
    });

    test('treats a list of scalars as a value, not options', () {
      expect(verifiedLov(['Video', 'SocialMedia']), isNull);
    });

    test('treats a list of unrelated maps as a value', () {
      expect(verifiedLov([{'amount': '0.50'}]), isNull);
    });
  });
}
