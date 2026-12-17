import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Scrambles a PIN so the phone never keeps the real 6 digits
/// (SPEC section 2: "stored as a hash").
///
/// How: PBKDF2 with HMAC-SHA256. A random "salt" is mixed in, and the
/// scrambling is repeated many times, so guessing all 1,000,000 PINs
/// from a copied hash takes a long time.
class PinHasher {
  const PinHasher({this.rounds = 20000});

  final int rounds;

  static const _keyLength = 32;

  /// A new random salt, as text.
  String newSalt() {
    final random = Random.secure();
    final bytes = Uint8List.fromList(
      List.generate(16, (_) => random.nextInt(256)),
    );
    return base64.encode(bytes);
  }

  /// The scrambled PIN, as text.
  String hash(String pin, String salt) => base64.encode(
    pbkdf2(utf8.encode(pin), base64.decode(salt), rounds, _keyLength),
  );

  /// True when [pin] gives the saved [hash]. Compares every character,
  /// so the time taken does not hint at how close a guess was.
  bool matches(String pin, String salt, String savedHash) {
    final a = hash(pin, salt);
    if (a.length != savedHash.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ savedHash.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// PBKDF2-HMAC-SHA256 (RFC 8018).
  static Uint8List pbkdf2(
    List<int> password,
    List<int> salt,
    int rounds,
    int length,
  ) {
    final hmac = Hmac(sha256, password);
    final out = BytesBuilder();
    for (var block = 1; out.length < length; block++) {
      final blockBytes = [
        block >> 24 & 0xff,
        block >> 16 & 0xff,
        block >> 8 & 0xff,
        block & 0xff,
      ];
      var u = hmac.convert([...salt, ...blockBytes]).bytes;
      final t = Uint8List.fromList(u);
      for (var r = 1; r < rounds; r++) {
        u = hmac.convert(u).bytes;
        for (var i = 0; i < t.length; i++) {
          t[i] ^= u[i];
        }
      }
      out.add(t);
    }
    return Uint8List.sublistView(out.takeBytes(), 0, length);
  }
}
