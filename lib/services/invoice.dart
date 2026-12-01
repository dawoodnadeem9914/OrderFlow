import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models.dart';
import '../utils.dart';

/// Builds a PDF invoice and opens the share sheet (WhatsApp, email, etc.).
Future<void> shareInvoice(Order o) async {
  final doc = pw.Document();

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'INVOICE',
                style: const pw.TextStyle(
                  fontSize: 26,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                o.invoiceNo,
                style: const pw.TextStyle(fontSize: 14),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Text('Date: ${dateFmt.format(o.createdAt)}'),
          pw.SizedBox(height: 16),
          pw.Text(
            'Bill to',
            style: const pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Text(o.customerName),
          if ((o.customerPhone ?? '').isNotEmpty) pw.Text(o.customerPhone!),
          if ((o.customerAddress ?? '').isNotEmpty) pw.Text(o.customerAddress!),
          pw.SizedBox(height: 20),
          pw.TableHelper.fromTextArray(
            headers: ['Item', 'Qty', 'Unit price', 'Subtotal'],
            data: o.items
                .map((i) => [
                      i.productName,
                      '${i.quantity}',
                      money.format(i.unitPrice),
                      money.format(i.subtotal),
                    ])
                .toList(),
            headerStyle: const pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
            ),
            cellAlignments: {
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 12),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Total: ${money.format(o.total)}',
              style: const pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Payment: ${cap(o.paymentStatus)} (${cap(o.paymentMethod)})',
          ),
          pw.Text('Order status: ${cap(o.status)}'),
          if ((o.notes ?? '').isNotEmpty) pw.Text('Notes: ${o.notes}'),
          pw.Spacer(),
          pw.Center(
            child: pw.Text('Thank you for your order!'),
          ),
        ],
      ),
    ),
  );

  await Printing.sharePdf(
    bytes: await doc.save(),
    filename: '${o.invoiceNo}.pdf',
  );
}
