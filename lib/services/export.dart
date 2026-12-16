import 'dart:convert';
import 'dart:typed_data';

import 'package:printing/printing.dart';

import '../models.dart';

/// Saves a table as a CSV file (opens in Excel or Google Sheets).
///
/// Web: the file is downloaded. Phone: the share sheet opens, so it can
/// be saved to Files/Drive or sent by email or WhatsApp.
/// Uses the "printing" package that the app already has for invoices.
class CsvExport {
  /// Writes [rows] (first row = column titles) to [fileName].csv.
  static Future<void> share(String fileName, List<List<Object?>> rows) async {
    final csv = rows.map((row) => row.map(_cell).join(',')).join('\r\n');

    // The BOM makes Excel read RM, names with accents etc. correctly.
    final bytes = Uint8List.fromList([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode(csv),
    ]);

    await Printing.sharePdf(
      bytes: bytes,
      filename: fileName.endsWith('.csv') ? fileName : '$fileName.csv',
    );
  }

  /// One cell: quoted when it has a comma, quote or new line.
  static String _cell(Object? value) {
    var text = value == null ? '' : value.toString();
    // Stops spreadsheet formulas being run from typed text
    if (text.startsWith('=') ||
        text.startsWith('+') ||
        text.startsWith('-') && double.tryParse(text) == null ||
        text.startsWith('@')) {
      text = "'$text";
    }
    if (text.contains(',') ||
        text.contains('"') ||
        text.contains('\n') ||
        text.contains('\r')) {
      text = '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  static String _date(DateTime d) {
    final local = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  /// A list of orders: one row per order.
  static Future<void> orders(String fileName, List<Order> orders) {
    return share(fileName, [
      [
        'Invoice',
        'Date',
        'Customer',
        'Phone',
        'Status',
        'Payment status',
        'Payment method',
        'Pickup / delivery',
        'Items',
        'Delivery fee (RM)',
        'Total (RM)',
        'Notes',
      ],
      for (final o in orders)
        [
          o.invoiceNo,
          _date(o.createdAt),
          o.customerName,
          o.customerPhone ?? '',
          o.status,
          o.paymentStatus,
          o.paymentMethod,
          o.fulfillment ?? '',
          o.items.map((i) => '${i.quantity} x ${i.productName}').join('; '),
          o.deliveryFee.toStringAsFixed(2),
          o.total.toStringAsFixed(2),
          o.notes ?? '',
        ],
    ]);
  }

  /// Units and revenue per product for the given (non-cancelled) orders.
  static Future<void> productSales(String fileName, List<Order> orders) {
    final units = <String, int>{};
    final revenue = <String, double>{};
    for (final o in orders) {
      if (o.status.toLowerCase() == 'cancelled') continue;
      for (final i in o.items) {
        units[i.productName] = (units[i.productName] ?? 0) + i.quantity;
        revenue[i.productName] = (revenue[i.productName] ?? 0) + i.subtotal;
      }
    }
    final names = units.keys.toList()
      ..sort((a, b) => (revenue[b] ?? 0).compareTo(revenue[a] ?? 0));

    return share(fileName, [
      ['Product', 'Units sold', 'Revenue (RM)'],
      for (final n in names)
        [n, units[n], (revenue[n] ?? 0).toStringAsFixed(2)],
    ]);
  }
}
