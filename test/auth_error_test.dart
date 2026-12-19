import 'package:flutter_test/flutter_test.dart';

import 'package:bigpay/data/models/response/response.md.dart';
import 'package:bigpay/utils/auth_error.util.dart';

DataError _error(String message) =>
    DataError(code: '2', status: 'FAILED', message: message);

void main() {
  group('isPhoneAlreadyRegistered', () {
    for (final message in [
      'Phone number is already registered',
      'Phone Number Already Registered',
      'This phone number has already been registered',
      'User already exists',
      'An account already exists with this phone number',
      'You already have an account',
      'Phone number already in use',
      'The number you entered is registered',
    ]) {
      test('true: "$message"', () {
        expect(isPhoneAlreadyRegistered(_error(message)), isTrue);
      });
    }

    for (final message in [
      'Phone number is not registered',
      'This phone number does not exist',
      'No account found with this phone number',
      'Invalid OTP',
      'Invalid phone number',
      'You are currently offline. Please turn on mobile data or Wi-Fi and try again.',
    ]) {
      test('false: "$message"', () {
        expect(isPhoneAlreadyRegistered(_error(message)), isFalse);
      });
    }
  });
}
