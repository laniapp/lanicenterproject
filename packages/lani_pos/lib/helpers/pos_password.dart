import 'package:bcrypt/bcrypt.dart';

/// Detect bcrypt hashes ($2a$ / $2b$ / $2y$).
bool isBcryptHash(String value) =>
    RegExp(r'^\$2[aby]\$\d{2}\$').hasMatch(value);

String hashPosPassword(String plain) => BCrypt.hashpw(plain, BCrypt.gensalt());

bool verifyPosPassword(String plain, String stored) {
  if (stored.isEmpty) return false;
  if (isBcryptHash(stored)) {
    try {
      return BCrypt.checkpw(plain, stored);
    } catch (_) {
      return false;
    }
  }
  // Legacy plain-text row
  return plain == stored;
}
