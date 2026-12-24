import 'dart:convert';

import 'package:crypto/crypto.dart';

/// SHA-256 hex digest.
String sha256Hex(String input) =>
    sha256.convert(utf8.encode(input)).toString();

/// Constant-time compare for PIN hash verification.
bool secureEquals(String a, String b) {
  if (a.length != b.length) return false;
  int diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}
