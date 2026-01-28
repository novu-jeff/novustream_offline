import 'dart:convert';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as encrypt;

class NovupayEncryptor {
  // 32-byte UTF-8 key (MUST be exactly 32 chars for AES-256)
  static const String KEY = "AaBvX14kLa6w4g2woGrrpcaQsBDNkOkk";

  // Base64 IV (MUST be 16 bytes after decode)
  // If you have an IV like "Q9AIVCT+DU0cz3uZ+/7AlQ", it is missing "=="
  static const String IV = "Q9AIVCT+DU0cz3uZ+/7AlQ==";

  static String encryptPayload(Map<String, dynamic> payload) {
    final jsonString = json.encode(payload);

    // --- KEY MUST BE EXACTLY 32 BYTES ---
    final key = encrypt.Key.fromUtf8(KEY);

    // --- IV must decode to EXACTLY 16 bytes ---
    final normalizedIV = base64.normalize(IV);
    final ivBytes = base64.decode(normalizedIV);
    final iv = encrypt.IV(ivBytes);

    final aes = encrypt.AES(
      key,
      mode: encrypt.AESMode.cbc,
      padding: 'PKCS7', // Laravel/OpenSSL compatible
    );

    final encryptor = encrypt.Encrypter(aes);

    final encrypted = encryptor.encrypt(jsonString, iv: iv);
    return encrypted.base64;
  }
}
