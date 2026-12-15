import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

final money = NumberFormat.currency(symbol: 'RM ', decimalDigits: 2);
final dateFmt = DateFormat('d MMM yyyy, h:mm a');

const orderStatuses = [
  'pending',
  'processing',
  'ready',
  'shipped',
  'completed',
];
const paymentStatuses = ['unpaid', 'partial', 'paid'];
const paymentMethods = ['cash', 'bank transfer', 'e-wallet', 'card'];
const channels = [
  'WhatsApp',
  'Instagram',
  'Facebook',
  'Walk-in',
  'Customer Portal',
  'Other',
];

String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

Color statusColor(String s) {
  switch (s) {
    case 'pending':
    case 'unpaid':
      return Colors.orange;
    case 'processing':
    case 'partial':
      return Colors.blue;
    case 'ready':
      return Colors.teal;
    case 'shipped':
      return Colors.purple;
    default:
      return Colors.green;
  }
}

void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Widget pill(String text) {
  final color = statusColor(text);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(cap(text),
        style:
            TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
  );
}
