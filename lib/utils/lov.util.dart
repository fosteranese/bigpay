import 'package:bigpay/data/models/collection/lov.dart';

/// The options a verified `formData` entry carries, or `null` when [value] is
/// not an option list.
///
/// Some forms defer a dependent select to the confirmation screen: the field
/// ships with no `lov` in its definition, and `verifyForm` returns its options
/// as the field's own value — e.g. MTN Data returns `BundleType` as
/// `[{LovTitle, LovValue, lovType}, …]` once the product is known.
///
/// Only a list of `{lovTitle, lovValue}` maps counts as options. Anything else
/// — a scalar value, or a list of scalars — is a value, not a set of choices,
/// and is left to the caller. That check matters: the reference apps cast
/// blindly (`fieldData as List<dynamic>`), which throws as soon as the backend
/// echoes a scalar for a select field.
List<Lov>? verifiedLov(Object? value) {
  if (value is! List || value.isEmpty) return null;

  final options = <Lov>[];
  for (final entry in value) {
    if (entry is! Map) return null;
    if (!entry.containsKey('lovTitle') && !entry.containsKey('LovTitle')) {
      return null;
    }
    options.add(Lov.fromMap(Map<String, dynamic>.from(entry)));
  }
  return options;
}
