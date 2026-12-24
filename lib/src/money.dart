/// Exact money handling.
///
/// All amounts in Sarfti are stored as integer minor units (e.g. piasters
/// for EGP). Floating point is never used for balances, budgets or totals;
/// the only place a `double` appears is chart geometry in the UI layer.
library;

class CurrencyInfo {
  const CurrencyInfo({
    required this.code,
    required this.symbolAr,
    required this.symbolEn,
    required this.nameAr,
    required this.nameEn,
    required this.decimals,
  });

  final String code;
  final String symbolAr;
  final String symbolEn;
  final String nameAr;
  final String nameEn;

  /// Number of minor-unit digits (2 for EGP/SAR/USD, 3 for KWD/OMR/BHD/JOD).
  final int decimals;

  int get minorPerMajor {
    var v = 1;
    for (var i = 0; i < decimals; i++) {
      v *= 10;
    }
    return v;
  }

  String symbol(bool arabic) => arabic ? symbolAr : symbolEn;
  String name(bool arabic) => arabic ? nameAr : nameEn;
}

const List<CurrencyInfo> kCurrencies = [
  CurrencyInfo(
    code: 'EGP',
    symbolAr: 'ج.م',
    symbolEn: 'EGP',
    nameAr: 'جنيه مصري',
    nameEn: 'Egyptian pound',
    decimals: 2,
  ),
  CurrencyInfo(
    code: 'SAR',
    symbolAr: 'ر.س',
    symbolEn: 'SAR',
    nameAr: 'ريال سعودي',
    nameEn: 'Saudi riyal',
    decimals: 2,
  ),
  CurrencyInfo(
    code: 'AED',
    symbolAr: 'د.إ',
    symbolEn: 'AED',
    nameAr: 'درهم إماراتي',
    nameEn: 'UAE dirham',
    decimals: 2,
  ),
  CurrencyInfo(
    code: 'KWD',
    symbolAr: 'د.ك',
    symbolEn: 'KWD',
    nameAr: 'دينار كويتي',
    nameEn: 'Kuwaiti dinar',
    decimals: 3,
  ),
  CurrencyInfo(
    code: 'QAR',
    symbolAr: 'ر.ق',
    symbolEn: 'QAR',
    nameAr: 'ريال قطري',
    nameEn: 'Qatari riyal',
    decimals: 2,
  ),
  CurrencyInfo(
    code: 'OMR',
    symbolAr: 'ر.ع',
    symbolEn: 'OMR',
    nameAr: 'ريال عماني',
    nameEn: 'Omani rial',
    decimals: 3,
  ),
  CurrencyInfo(
    code: 'BHD',
    symbolAr: 'د.ب',
    symbolEn: 'BHD',
    nameAr: 'دينار بحريني',
    nameEn: 'Bahraini dinar',
    decimals: 3,
  ),
  CurrencyInfo(
    code: 'JOD',
    symbolAr: 'د.أ',
    symbolEn: 'JOD',
    nameAr: 'دينار أردني',
    nameEn: 'Jordanian dinar',
    decimals: 3,
  ),
  CurrencyInfo(
    code: 'MAD',
    symbolAr: 'د.م',
    symbolEn: 'MAD',
    nameAr: 'درهم مغربي',
    nameEn: 'Moroccan dirham',
    decimals: 2,
  ),
  CurrencyInfo(
    code: 'DZD',
    symbolAr: 'د.ج',
    symbolEn: 'DZD',
    nameAr: 'دينار جزائري',
    nameEn: 'Algerian dinar',
    decimals: 2,
  ),
  CurrencyInfo(
    code: 'TND',
    symbolAr: 'د.ت',
    symbolEn: 'TND',
    nameAr: 'دينار تونسي',
    nameEn: 'Tunisian dinar',
    decimals: 3,
  ),
  CurrencyInfo(
    code: 'IQD',
    symbolAr: 'د.ع',
    symbolEn: 'IQD',
    nameAr: 'دينار عراقي',
    nameEn: 'Iraqi dinar',
    decimals: 0,
  ),
  CurrencyInfo(
    code: 'LYD',
    symbolAr: 'د.ل',
    symbolEn: 'LYD',
    nameAr: 'دينار ليبي',
    nameEn: 'Libyan dinar',
    decimals: 3,
  ),
  CurrencyInfo(
    code: 'USD',
    symbolAr: r'$',
    symbolEn: r'$',
    nameAr: 'دولار أمريكي',
    nameEn: 'US dollar',
    decimals: 2,
  ),
  CurrencyInfo(
    code: 'EUR',
    symbolAr: '€',
    symbolEn: '€',
    nameAr: 'يورو',
    nameEn: 'Euro',
    decimals: 2,
  ),
  CurrencyInfo(
    code: 'GBP',
    symbolAr: '£',
    symbolEn: '£',
    nameAr: 'جنيه إسترليني',
    nameEn: 'British pound',
    decimals: 2,
  ),
];

CurrencyInfo currencyByCode(String code) {
  for (final c in kCurrencies) {
    if (c.code == code) return c;
  }
  return kCurrencies.first;
}

/// Converts Arabic-Indic (٠١٢٣) and Extended Arabic-Indic (۰۱۲۳) digits to
/// ASCII digits, and Arabic decimal/thousands separators to '.' and ''.
String normalizeDigits(String input) {
  final buf = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buf.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buf.writeCharCode(0x30 + rune - 0x06F0);
    } else if (rune == 0x066B) {
      buf.write('.'); // Arabic decimal separator
    } else if (rune == 0x066C || rune == 0x002C || rune == 0x00A0) {
      // thousands separator: drop
    } else {
      buf.writeCharCode(rune);
    }
  }
  return buf.toString();
}

/// Parses a user-typed major-unit amount into exact minor units.
/// Returns null when the text is not a valid non-negative amount.
/// Extra fractional digits beyond the currency precision are rounded
/// half-up (e.g. "1.005" EGP -> 101 piasters).
int? parseAmountToMinor(String input, CurrencyInfo currency) {
  var s = normalizeDigits(input.trim());
  if (s.isEmpty) return null;
  var negative = false;
  if (s.startsWith('-')) {
    negative = true;
    s = s.substring(1);
  } else if (s.startsWith('+')) {
    s = s.substring(1);
  }
  if (s.isEmpty) return null;
  // Accept a single decimal comma only when there is no dot.
  if (!s.contains('.') && s.contains(',')) {
    s = s.replaceFirst(',', '.');
  }
  final parts = s.split('.');
  if (parts.length > 2) return null;
  final intPart = parts[0].isEmpty ? '0' : parts[0];
  final fracPart = parts.length == 2 ? parts[1] : '';
  if (!_isDigits(intPart) || (fracPart.isNotEmpty && !_isDigits(fracPart))) {
    return null;
  }
  final scale = currency.decimals;
  var minor = BigInt.parse(intPart) * BigInt.from(currency.minorPerMajor);
  if (scale > 0) {
    final padded = fracPart.padRight(scale + 1, '0');
    final kept = padded.substring(0, scale);
    minor += BigInt.parse(kept.isEmpty ? '0' : kept);
    // Round half-up using the first dropped digit.
    if (padded.length > scale && int.parse(padded[scale]) >= 5) {
      minor += BigInt.one;
    }
  } else if (fracPart.isNotEmpty && int.parse(fracPart[0]) >= 5) {
    minor += BigInt.one;
  }
  final value = minor.toInt();
  return negative ? -value : value;
}

bool _isDigits(String s) {
  if (s.isEmpty) return false;
  for (final unit in s.codeUnits) {
    if (unit < 0x30 || unit > 0x39) return false;
  }
  return true;
}

/// Formats minor units with thousands grouping. Latin digits are used in
/// both languages (common in Arabic finance apps and unambiguous in RTL).
/// Trailing zero decimals are trimmed when [trimZeros] is true.
String formatMinor(
  int minor,
  CurrencyInfo currency, {
  bool trimZeros = true,
  bool alwaysSign = false,
}) {
  final negative = minor < 0;
  final abs = minor.abs();
  final major = abs ~/ currency.minorPerMajor;
  final frac = abs % currency.minorPerMajor;
  final grouped = _group(major.toString());
  var out = grouped;
  if (currency.decimals > 0) {
    var fracStr = frac.toString().padLeft(currency.decimals, '0');
    if (trimZeros) {
      fracStr = fracStr.replaceAll(RegExp(r'0+$'), '');
    }
    if (fracStr.isNotEmpty) out = '$grouped.$fracStr';
  }
  if (negative) return '-$out';
  if (alwaysSign && minor > 0) return '+$out';
  return out;
}

String _group(String digits) {
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return buf.toString();
}

/// Exact rational used by the keypad calculator so 0.1 + 0.2 style
/// expressions never accumulate floating-point error.
class Fraction {
  Fraction(this.numerator, this.denominator) {
    assert(denominator != BigInt.zero);
  }

  factory Fraction.fromDecimalString(String s) {
    final normalized = normalizeDigits(s.trim());
    final negative = normalized.startsWith('-');
    final body = negative ? normalized.substring(1) : normalized;
    final parts = body.split('.');
    final intPart = parts[0].isEmpty ? '0' : parts[0];
    final fracPart = parts.length > 1 ? parts[1] : '';
    var num = BigInt.parse(intPart + fracPart);
    if (negative) num = -num;
    var den = BigInt.one;
    for (var i = 0; i < fracPart.length; i++) {
      den *= BigInt.from(10);
    }
    return Fraction(num, den).reduced();
  }

  final BigInt numerator;
  final BigInt denominator;

  Fraction reduced() {
    if (numerator == BigInt.zero) return Fraction(BigInt.zero, BigInt.one);
    final g = numerator.abs().gcd(denominator.abs());
    var n = numerator ~/ g;
    var d = denominator ~/ g;
    if (d < BigInt.zero) {
      n = -n;
      d = -d;
    }
    return Fraction(n, d);
  }

  Fraction operator +(Fraction o) => Fraction(
    numerator * o.denominator + o.numerator * denominator,
    denominator * o.denominator,
  ).reduced();
  Fraction operator -(Fraction o) => Fraction(
    numerator * o.denominator - o.numerator * denominator,
    denominator * o.denominator,
  ).reduced();
  Fraction operator *(Fraction o) =>
      Fraction(numerator * o.numerator, denominator * o.denominator).reduced();
  Fraction operator /(Fraction o) {
    if (o.numerator == BigInt.zero) {
      throw const FormatException('division by zero');
    }
    return Fraction(
      numerator * o.denominator,
      denominator * o.numerator,
    ).reduced();
  }

  /// Converts to minor units, rounding half-up (away from zero on .5).
  int toMinor(CurrencyInfo currency) {
    final scaled = numerator * BigInt.from(currency.minorPerMajor);
    final negative = scaled < BigInt.zero;
    final absScaled = scaled.abs();
    var q = absScaled ~/ denominator;
    final r = absScaled % denominator;
    if (r * BigInt.two >= denominator) q += BigInt.one;
    final v = q.toInt();
    return negative ? -v : v;
  }
}

/// Evaluates a keypad expression such as `120+35.5×2` or `(50+25)/3`
/// exactly. Supports + - × ÷ * / and parentheses. Throws
/// [FormatException] on malformed input or division by zero.
Fraction evaluateExpression(String expression) {
  final tokens = _tokenize(expression);
  if (tokens.isEmpty) throw const FormatException('empty expression');
  final parser = _ExpressionParser(tokens);
  final value = parser.parseExpression();
  if (!parser.atEnd) throw const FormatException('trailing tokens');
  return value;
}

List<String> _tokenize(String expression) {
  final s = normalizeDigits(expression).replaceAll(' ', '');
  final tokens = <String>[];
  var i = 0;
  while (i < s.length) {
    final ch = s[i];
    if ('+-×÷*/()'.contains(ch)) {
      tokens.add(ch == '×' ? '*' : (ch == '÷' ? '/' : ch));
      i++;
    } else if (_isDigits(ch) || ch == '.') {
      final start = i;
      var dots = 0;
      while (i < s.length && (_isDigits(s[i]) || s[i] == '.')) {
        if (s[i] == '.') dots++;
        i++;
      }
      if (dots > 1) throw const FormatException('bad number');
      tokens.add(s.substring(start, i));
    } else {
      throw FormatException('unexpected character: $ch');
    }
  }
  return tokens;
}

class _ExpressionParser {
  _ExpressionParser(this.tokens);
  final List<String> tokens;
  var _pos = 0;

  bool get atEnd => _pos >= tokens.length;
  String? get _peek => atEnd ? null : tokens[_pos];

  Fraction parseExpression() {
    var value = _parseTerm();
    while (_peek == '+' || _peek == '-') {
      final op = tokens[_pos++];
      final rhs = _parseTerm();
      value = op == '+' ? value + rhs : value - rhs;
    }
    return value;
  }

  Fraction _parseTerm() {
    var value = _parseFactor();
    while (_peek == '*' || _peek == '/') {
      final op = tokens[_pos++];
      final rhs = _parseFactor();
      value = op == '*' ? value * rhs : value / rhs;
    }
    return value;
  }

  Fraction _parseFactor() {
    final token = _peek;
    if (token == null) throw const FormatException('unexpected end');
    if (token == '-') {
      _pos++;
      final v = _parseFactor();
      return Fraction(-v.numerator, v.denominator);
    }
    if (token == '+') {
      _pos++;
      return _parseFactor();
    }
    if (token == '(') {
      _pos++;
      final v = parseExpression();
      if (_peek != ')') throw const FormatException('missing )');
      _pos++;
      return v;
    }
    _pos++;
    return Fraction.fromDecimalString(token);
  }
}
