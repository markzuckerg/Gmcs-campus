import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart' as hash_lib;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v6.0 — Track 3b: True X25519 + AES-256-GCM E2EE Engine
/// - Generates & persists a per-device Curve25519 (X25519) keypair locally
/// - Publishes only the public key to `e2ee_keys/{uid}`
/// - Derives a shared 256-bit symmetric key via X25519 ECDH + HKDF-SHA256
/// - Encrypts/decrypts Stranger DM payloads with authenticated AES-256-GCM
/// - Computes a 12-digit verifiable Safety Number for both students to compare
/// ----------------------------------------------------------------------------
class E2eeX25519Service {
  E2eeX25519Service({FirebaseFirestore? firestore, FlutterSecureStorage? secureStorage})
      : _firestore = firestore,
        _secure = secureStorage ?? const FlutterSecureStorage();

  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  final FlutterSecureStorage _secure;
  static const String _kPrivateSeedKey = 'gmcs_v6_x25519_private_seed';

  final X25519 _x25519 = X25519();
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Hkdf _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

  SimpleKeyPair? _localKeyPair;

  /// Loads or generates the local X25519 keypair and publishes its public key.
  Future<SimplePublicKey> ensureIdentityKeyPair({String? publishForUid}) async {
    if (_localKeyPair == null) {
      final saved = await _secure.read(key: _kPrivateSeedKey);
      if (saved != null && saved.isNotEmpty) {
        final seed = base64Decode(saved);
        _localKeyPair = await _x25519.newKeyPairFromSeed(seed);
      } else {
        final kp = await _x25519.newKeyPair();
        final privBytes = await kp.extractPrivateKeyBytes();
        await _secure.write(key: _kPrivateSeedKey, value: base64Encode(privBytes));
        _localKeyPair = kp;
      }
    }
    final pub = await _localKeyPair!.extractPublicKey();
    if (publishForUid != null && publishForUid.isNotEmpty) {
      await _db.collection('e2ee_keys').doc(publishForUid).set(
        {
          'publicKeyBase64': base64Encode(pub.bytes),
          'keyVersion': 2,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    }
    return pub;
  }

  /// Derives a shared 256-bit AES-GCM key using our persisted identity keypair
  /// and the peer's published X25519 public key (symmetric on both devices).
  Future<SecretKey> deriveConversationSecret({
    String? publishForUid,
    required String peerPublicKeyBase64,
    String contextInfo = 'gmcs-campus-v6-dm-e2ee',
  }) async {
    await ensureIdentityKeyPair(publishForUid: publishForUid);
    final peerPub = SimplePublicKey(
      base64Decode(peerPublicKeyBase64),
      type: KeyPairType.x25519,
    );
    return deriveSharedSecret(
      localKeyPair: _localKeyPair!,
      remotePublicKey: peerPub,
      contextInfo: contextInfo,
    );
  }

  /// Pure helper for deterministic keypair creation in unit tests.
  Future<SimpleKeyPair> generateEphemeralKeyPair() => _x25519.newKeyPair();

  /// Derives a 256-bit shared AES-GCM key between [localKeyPair] and [remotePublicKey].
  Future<SecretKey> deriveSharedSecret({
    required SimpleKeyPair localKeyPair,
    required SimplePublicKey remotePublicKey,
    String contextInfo = 'gmcs-campus-v6-dm-e2ee',
  }) async {
    final shared = await _x25519.sharedSecretKey(
      keyPair: localKeyPair,
      remotePublicKey: remotePublicKey,
    );
    return _hkdf.deriveKey(
      secretKey: shared,
      nonce: utf8.encode('gmcs-v6-hkdf-salt'),
      info: utf8.encode(contextInfo),
    );
  }

  /// Encrypts UTF-8 plaintext into a compact `v6:<nonce>:<cipher>:<mac>` envelope.
  Future<String> encryptMessage({
    required String plaintext,
    required SecretKey sharedKey,
  }) async {
    final box = await _aesGcm.encrypt(
      utf8.encode(plaintext),
      secretKey: sharedKey,
    );
    return 'v6:${base64Encode(box.nonce)}:${base64Encode(box.cipherText)}:${base64Encode(box.mac.bytes)}';
  }

  /// Decrypts a `v6:<nonce>:<cipher>:<mac>` envelope, throwing on tampering.
  Future<String> decryptMessage({
    required String envelope,
    required SecretKey sharedKey,
  }) async {
    final parts = envelope.split(':');
    if (parts.length != 4 || parts[0] != 'v6') {
      throw const FormatException('Invalid v6 E2EE envelope format.');
    }
    final box = SecretBox(
      base64Decode(parts[2]),
      nonce: base64Decode(parts[1]),
      mac: Mac(base64Decode(parts[3])),
    );
    final clear = await _aesGcm.decrypt(box, secretKey: sharedKey);
    return utf8.decode(clear);
  }

  /// Computes a symmetric 12-digit Safety Number identical on both devices.
  static String computeSafetyNumber({
    required Uint8List publicKeyA,
    required Uint8List publicKeyB,
  }) {
    final a = base64Encode(publicKeyA);
    final b = base64Encode(publicKeyB);
    final ordered = a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';
    final digest = hash_lib.sha256.convert(utf8.encode(ordered)).bytes;
    final buf = StringBuffer();
    for (int i = 0; i < 12; i++) {
      buf.write(digest[i] % 10);
      if (i == 3 || i == 7) buf.write(' ');
    }
    return buf.toString();
  }
}
