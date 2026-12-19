import 'package:bigpay/data/models/response/response.md.dart';

/// Whether a failed sign-up [error] means the phone number already belongs to
/// an account — in which case the user belongs on the sign-in screen rather
/// than staring at a dead-end error.
///
/// The backend reports this as an ordinary failed response (no dedicated
/// status code), so match its wording case-insensitively. Covers the common
/// "already registered / already exists / already have an account / already
/// in use" forms plus looser "already … regist|exist|account|phone|number"
/// phrasing, while ignoring negatives like "not registered" or "no account".
bool isPhoneAlreadyRegistered(DataError error) {
  final message = error.message.toLowerCase();

  if (RegExp(
    r'\b(not|no|doesn.t|does not|cannot find|can.t find)\b.{0,20}'
    r'\b(regist|exist|account)',
  ).hasMatch(message)) {
    return false;
  }

  if (message.contains('already') &&
      RegExp(r'regist|exist|account|in use|taken').hasMatch(message)) {
    return true;
  }

  return RegExp(
    r'\b(phone|number|account)\b.{0,30}\b(registered|exists?)\b',
  ).hasMatch(message);
}
