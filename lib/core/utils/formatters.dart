import 'package:intl/intl.dart';

class AppFormatters {
  AppFormatters._();

  static final NumberFormat _currency = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final NumberFormat _plainAmount = NumberFormat('#,##,##0.00', 'en_IN');

  static final DateFormat _date = DateFormat('dd MMM yyyy');
  static final DateFormat _longDate = DateFormat('d MMMM yyyy');
  static final DateFormat _dateTime = DateFormat('dd MMM yyyy, hh:mm a');

  static String currency(num amount) => _currency.format(amount);
  static String plainAmount(num amount) => _plainAmount.format(amount);
  static String date(DateTime dt) => _date.format(dt);
  static String longDate(DateTime dt) => _longDate.format(dt);
  static String dateTime(DateTime dt) => _dateTime.format(dt);

  /// Converts a positive INR amount to Indian English words, e.g.
  /// `8000` -> `Rupees Eight Thousand Only.`
  static String amountInWords(num amount) {
    final whole = amount.round();
    if (whole <= 0) return 'Rupees Zero Only.';

    const ones = [
      '',
      'One',
      'Two',
      'Three',
      'Four',
      'Five',
      'Six',
      'Seven',
      'Eight',
      'Nine',
      'Ten',
      'Eleven',
      'Twelve',
      'Thirteen',
      'Fourteen',
      'Fifteen',
      'Sixteen',
      'Seventeen',
      'Eighteen',
      'Nineteen',
    ];
    const tens = [
      '',
      '',
      'Twenty',
      'Thirty',
      'Forty',
      'Fifty',
      'Sixty',
      'Seventy',
      'Eighty',
      'Ninety',
    ];

    String twoDigits(int n) {
      if (n == 0) return '';
      if (n < 20) return ones[n];
      final t = tens[n ~/ 10];
      final o = ones[n % 10];
      return o.isEmpty ? t : '$t $o';
    }

    String threeDigits(int n) {
      if (n == 0) return '';
      final h = n ~/ 100;
      final rem = n % 100;
      if (h == 0) return twoDigits(rem);
      if (rem == 0) return '${ones[h]} Hundred';
      return '${ones[h]} Hundred ${twoDigits(rem)}';
    }

    final parts = <String>[];
    var n = whole;

    final crore = n ~/ 10000000;
    n %= 10000000;
    if (crore > 0) parts.add('${twoDigits(crore)} Crore');

    final lakh = n ~/ 100000;
    n %= 100000;
    if (lakh > 0) parts.add('${twoDigits(lakh)} Lakh');

    final thousand = n ~/ 1000;
    n %= 1000;
    if (thousand > 0) parts.add('${twoDigits(thousand)} Thousand');

    if (n > 0) parts.add(threeDigits(n));

    return 'Rupees ${parts.join(' ')} Only.';
  }
}
