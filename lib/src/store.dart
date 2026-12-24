/// Local persistence, encrypted backup and export.
///
/// Storage choice (see README package audit): a single versioned JSON
/// document in the app-private directory, written atomically
/// (temp file + rename). Personal-finance data volume is small, this
/// avoids code-generation and native SQLite plugin risk, and the whole
/// document doubles as the backup payload. The repository boundary is
/// this class, so swapping in Drift/SQLite later touches one file.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

import 'l10n.dart';
import 'models.dart';
import 'money.dart';

class DataStore {
  DataStore(this.directory);

  final Directory directory;

  File get _file => File('${directory.path}/sarfti_data.json');
  File get _tempFile => File('${directory.path}/sarfti_data.json.tmp');
  File get _backupOfPrevious => File('${directory.path}/sarfti_data.json.prev');

  Future<bool> exists() => _file.exists();

  /// Loads data, or returns null on first run. A corrupt main file falls
  /// back to the previous copy kept from the last successful write.
  Future<AppData?> load() async {
    if (!await _file.exists()) return null;
    try {
      return _decode(await _file.readAsString());
    } catch (_) {
      if (await _backupOfPrevious.exists()) {
        return _decode(await _backupOfPrevious.readAsString());
      }
      rethrow;
    }
  }

  AppData _decode(String text) {
    final decoded = jsonDecode(text);
    if (decoded is! Map) throw const FormatException('root is not a map');
    return AppData.fromJson(Map<String, dynamic>.from(decoded));
  }

  /// Atomic save: write temp, keep previous copy, rename over main.
  Future<void> save(AppData data) async {
    await directory.create(recursive: true);
    final text = jsonEncode(data.toJson());
    await _tempFile.writeAsString(text, flush: true);
    if (await _file.exists()) {
      await _file.copy(_backupOfPrevious.path);
    }
    await _tempFile.rename(_file.path);
  }
}

// ---------------------------------------------------------------------------
// Password-based encryption for backups (AES-256-CBC, encrypt-then-MAC)
// ---------------------------------------------------------------------------

const int _pbkdf2Iterations = 120000;

Uint8List _randomBytes(int length) {
  final random = Random.secure();
  return Uint8List.fromList(
    List<int>.generate(length, (_) => random.nextInt(256)),
  );
}

/// PBKDF2-HMAC-SHA256 (RFC 2898) built on package:crypto's HMAC.
Uint8List pbkdf2(
  String password,
  List<int> salt,
  int iterations,
  int keyLength,
) {
  final hmacKey = utf8.encode(password);
  final out = BytesBuilder();
  var blockIndex = 1;
  while (out.length < keyLength) {
    final block = <int>[
      ...salt,
      (blockIndex >> 24) & 0xff,
      (blockIndex >> 16) & 0xff,
      (blockIndex >> 8) & 0xff,
      blockIndex & 0xff,
    ];
    var u = Hmac(sha256, hmacKey).convert(block).bytes;
    final t = List<int>.from(u);
    for (var i = 1; i < iterations; i++) {
      u = Hmac(sha256, hmacKey).convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    out.add(t);
    blockIndex++;
  }
  return Uint8List.fromList(out.toBytes().sublist(0, keyLength));
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// Encrypts [data] into a self-describing JSON backup envelope.
/// Separate derived keys are used for encryption and MAC.
String encryptBackup(AppData data, String password) {
  final salt = _randomBytes(16);
  final iv = _randomBytes(16);
  final derived = pbkdf2(password, salt, _pbkdf2Iterations, 64);
  final encKey = enc.Key(Uint8List.fromList(derived.sublist(0, 32)));
  final macKey = derived.sublist(32, 64);
  final plain = utf8.encode(jsonEncode(data.toJson()));
  final encrypted = enc.Encrypter(
    enc.AES(encKey, mode: enc.AESMode.cbc),
  ).encryptBytes(plain, iv: enc.IV(iv));
  final macInput = <int>[...salt, ...iv, ...encrypted.bytes];
  final mac = Hmac(sha256, macKey).convert(macInput).bytes;
  return jsonEncode({
    'format': 'sarfti-backup',
    'version': 1,
    'kdf': 'pbkdf2-hmac-sha256',
    'iterations': _pbkdf2Iterations,
    'salt': base64Encode(salt),
    'iv': base64Encode(iv),
    'ciphertext': base64Encode(encrypted.bytes),
    'hmac': base64Encode(mac),
  });
}

/// Decrypts a backup envelope. Throws [FormatException] on wrong
/// password, tampering, or malformed input — restore fails closed and
/// current data is untouched by callers until this returns.
AppData decryptBackup(String envelopeText, String password) {
  final decoded = jsonDecode(envelopeText);
  if (decoded is! Map) throw const FormatException('not a backup file');
  final j = Map<String, dynamic>.from(decoded);
  if (j['format'] != 'sarfti-backup') {
    throw const FormatException('not a Sarfti backup');
  }
  final iterations = (j['iterations'] as num?)?.toInt() ?? _pbkdf2Iterations;
  if (iterations < 10000 || iterations > 2000000) {
    throw const FormatException('unreasonable kdf iterations');
  }
  final salt = base64Decode(j['salt'] as String);
  final iv = base64Decode(j['iv'] as String);
  final cipher = base64Decode(j['ciphertext'] as String);
  final expectedMac = base64Decode(j['hmac'] as String);
  final derived = pbkdf2(password, salt, iterations, 64);
  final macKey = derived.sublist(32, 64);
  final actualMac = Hmac(
    sha256,
    macKey,
  ).convert(<int>[...salt, ...iv, ...cipher]).bytes;
  if (!_constantTimeEquals(actualMac, expectedMac)) {
    throw const FormatException('wrong password or corrupted backup');
  }
  final encKey = enc.Key(Uint8List.fromList(derived.sublist(0, 32)));
  final plain = enc.Encrypter(enc.AES(encKey, mode: enc.AESMode.cbc))
      .decryptBytes(
        enc.Encrypted(Uint8List.fromList(cipher)),
        iv: enc.IV(Uint8List.fromList(iv)),
      );
  final dataJson = jsonDecode(utf8.decode(plain));
  if (dataJson is! Map) throw const FormatException('bad backup payload');
  return AppData.fromJson(Map<String, dynamic>.from(dataJson));
}

// ---------------------------------------------------------------------------
// PIN hashing
// ---------------------------------------------------------------------------

({String salt, String hash}) hashPin(String pin) {
  final salt = _randomBytes(16);
  final hash = pbkdf2(pin, salt, _pbkdf2Iterations, 32);
  return (salt: base64Encode(salt), hash: base64Encode(hash));
}

bool verifyPin(String pin, String saltB64, String hashB64) {
  final salt = base64Decode(saltB64);
  final expected = base64Decode(hashB64);
  final actual = pbkdf2(pin, salt, _pbkdf2Iterations, 32);
  return _constantTimeEquals(actual, expected);
}

// ---------------------------------------------------------------------------
// Export
// ---------------------------------------------------------------------------

String _csvCell(String value) {
  if (value.contains(',') || value.contains('"') || value.contains('\n')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

/// Plain major-unit amount with fixed decimals for spreadsheets,
/// e.g. -1234.50. Built from integers, never doubles.
String _plainAmount(int minor, CurrencyInfo currency, {bool negative = false}) {
  final abs = minor.abs();
  final major = abs ~/ currency.minorPerMajor;
  final frac = abs % currency.minorPerMajor;
  final sign = negative && minor != 0 ? '-' : '';
  if (currency.decimals == 0) return '$sign$major';
  return '$sign$major.${frac.toString().padLeft(currency.decimals, '0')}';
}

List<List<String>> _exportRows(AppData data, AppStrings s) {
  final currency = data.settings.currency;
  final rows = <List<String>>[
    [
      s.t('date'),
      s.t('nav_transactions'),
      s.t('amount'),
      currency.code,
      s.t('category'),
      s.t('account'),
      s.t('to_account'),
      s.t('note'),
    ],
  ];
  final sorted = [...data.transactions]
    ..sort((a, b) => a.date.compareTo(b.date));
  for (final tx in sorted) {
    final category = data.categoryById(tx.categoryId);
    final account = data.accountById(tx.accountId);
    final toAccount = data.accountById(tx.toAccountId);
    final typeLabel = switch (tx.type) {
      TxType.expense => s.t('expense'),
      TxType.income => s.t('income'),
      TxType.transfer => s.t('transfer'),
    };
    rows.add([
      tx.date,
      typeLabel,
      _plainAmount(
        tx.amountMinor,
        currency,
        negative: tx.type == TxType.expense,
      ),
      currency.code,
      category == null ? '' : s.displayName(category.name, category.nameKey),
      account == null ? '' : s.displayName(account.name, account.nameKey),
      toAccount == null ? '' : s.displayName(toAccount.name, toAccount.nameKey),
      tx.note,
    ]);
  }
  return rows;
}

/// UTF-8 CSV with BOM so Excel renders Arabic correctly.
String exportCsv(AppData data, AppStrings s) {
  final buf = StringBuffer('\uFEFF');
  for (final row in _exportRows(data, s)) {
    buf.writeln(row.map(_csvCell).join(','));
  }
  return buf.toString();
}

String _xmlEscape(String v) => v
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Excel SpreadsheetML (.xls) — opens natively in Excel/LibreOffice
/// without pulling in a heavy xlsx package. Amount cells are numeric.
String exportExcelXml(AppData data, AppStrings s) {
  final rows = _exportRows(data, s);
  final buf = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<?mso-application progid="Excel.Sheet"?>')
    ..writeln(
      '<Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet" '
      'xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet">',
    )
    ..writeln('<Worksheet ss:Name="Sarfti"><Table>');
  for (var r = 0; r < rows.length; r++) {
    buf.writeln('<Row>');
    for (var c = 0; c < rows[r].length; c++) {
      final value = rows[r][c];
      final isAmount = r > 0 && c == 2;
      if (isAmount) {
        buf.writeln(
          '<Cell><Data ss:Type="Number">${_xmlEscape(value)}</Data></Cell>',
        );
      } else {
        buf.writeln(
          '<Cell><Data ss:Type="String">${_xmlEscape(value)}</Data></Cell>',
        );
      }
    }
    buf.writeln('</Row>');
  }
  buf
    ..writeln('</Table></Worksheet>')
    ..writeln('</Workbook>');
  return buf.toString();
}
