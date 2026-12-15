import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models.dart';
import '../utils.dart';

/// Builds a professional PDF invoice and opens the system share/print sheet.
Future<void> shareInvoice(Order order) async {
  final document = pw.Document(
    title: 'Invoice ${order.invoiceNo}',
    author: 'OrderFlow',
    subject: 'Order invoice for ${order.customerName}',
  );

  const navy = PdfColor.fromInt(0xFF172B4D);
  const teal = PdfColor.fromInt(0xFF0F9D8A);
  const muted = PdfColor.fromInt(0xFF788397);
  const pale = PdfColor.fromInt(0xFFF3F6FA);
  const border = PdfColor.fromInt(0xFFE5EAF0);

  final totalQuantity = order.items.fold<int>(
    0,
    (sum, item) => sum + item.quantity,
  );

  // The invoice always fits on ONE page: if an order has many items,
  // everything is scaled down automatically instead of adding page 2.
  const pageFormat = PdfPageFormat.a4;
  const margin = pw.EdgeInsets.fromLTRB(38, 38, 38, 34);
  final contentWidth = pageFormat.width - margin.left - margin.right;

  document.addPage(
    pw.Page(
      pageFormat: pageFormat,
      margin: margin,
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      ),
      build: (context) => pw.Column(
        children: [
          pw.Expanded(
            child: pw.FittedBox(
              fit: pw.BoxFit.scaleDown,
              alignment: pw.Alignment.topCenter,
              child: pw.SizedBox(
                width: contentWidth,
                child: pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.all(20),
                      decoration: pw.BoxDecoration(
                        color: navy,
                        borderRadius: pw.BorderRadius.circular(12),
                      ),
                      child: pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                'ORDERFLOW',
                                style: const pw.TextStyle(
                                  color: PdfColors.white,
                                  fontSize: 11,
                                  fontWeight: pw.FontWeight.bold,
                                  letterSpacing: 2,
                                ),
                              ),
                              pw.SizedBox(height: 9),
                              pw.Text(
                                'INVOICE',
                                style: const pw.TextStyle(
                                  color: PdfColors.white,
                                  fontSize: 27,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              pw.SizedBox(height: 4),
                              pw.Text(
                                'Order and payment record',
                                style: const pw.TextStyle(
                                  color: PdfColor.fromInt(0xFFD6DFEA),
                                  fontSize: 9,
                                ),
                              ),
                            ],
                          ),
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            decoration: pw.BoxDecoration(
                              color: teal,
                              borderRadius: pw.BorderRadius.circular(7),
                            ),
                            child: pw.Text(
                              order.invoiceNo,
                              style: const pw.TextStyle(
                                color: PdfColors.white,
                                fontSize: 10,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    pw.SizedBox(height: 22),
                    pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Expanded(
                          child: _detailBlock(
                            'INVOICE DATE',
                            dateFmt.format(order.createdAt),
                            navy,
                            muted,
                          ),
                        ),
                        pw.Expanded(
                          child: _detailBlock(
                              'ORDER STATUS', cap(order.status), navy, muted),
                        ),
                        pw.Expanded(
                          child: _detailBlock(
                            'PAYMENT STATUS',
                            cap(order.paymentStatus),
                            navy,
                            muted,
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 22),
                    pw.Container(
                      width: double.infinity,
                      padding: const pw.EdgeInsets.all(15),
                      decoration: pw.BoxDecoration(
                        color: pale,
                        borderRadius: pw.BorderRadius.circular(9),
                        border: pw.Border.all(color: border),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'BILL TO',
                            style: const pw.TextStyle(
                              color: teal,
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 1.2,
                            ),
                          ),
                          pw.SizedBox(height: 7),
                          pw.Text(
                            order.customerName,
                            style: const pw.TextStyle(
                              color: navy,
                              fontSize: 13,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          if ((order.customerPhone ?? '')
                              .trim()
                              .isNotEmpty) ...[
                            pw.SizedBox(height: 4),
                            pw.Text(
                              order.customerPhone!.trim(),
                              style:
                                  const pw.TextStyle(color: muted, fontSize: 9),
                            ),
                          ],
                          if ((order.customerAddress ?? '')
                              .trim()
                              .isNotEmpty) ...[
                            pw.SizedBox(height: 4),
                            pw.Text(
                              order.customerAddress!.trim(),
                              style:
                                  const pw.TextStyle(color: muted, fontSize: 9),
                            ),
                          ],
                        ],
                      ),
                    ),
                    pw.SizedBox(height: 22),
                    pw.Text(
                      'ORDER SUMMARY',
                      style: const pw.TextStyle(
                        color: navy,
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    pw.SizedBox(height: 9),
                    if (order.items.isEmpty)
                      pw.Container(
                        width: double.infinity,
                        padding: const pw.EdgeInsets.all(16),
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(color: border),
                          borderRadius: pw.BorderRadius.circular(7),
                        ),
                        child: pw.Text(
                          'No order items were recorded.',
                          style: const pw.TextStyle(color: muted, fontSize: 9),
                        ),
                      )
                    else
                      pw.TableHelper.fromTextArray(
                        headers: ['ITEM', 'QTY', 'UNIT PRICE', 'SUBTOTAL'],
                        data: order.items
                            .map((item) => [
                                  item.productName,
                                  '${item.quantity}',
                                  money.format(item.unitPrice),
                                  money.format(item.subtotal),
                                ])
                            .toList(),
                        headerDecoration: const pw.BoxDecoration(color: navy),
                        headerHeight: 30,
                        cellHeight: 31,
                        headerStyle: const pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                        ),
                        cellStyle:
                            const pw.TextStyle(color: navy, fontSize: 8.5),
                        oddRowDecoration: const pw.BoxDecoration(color: pale),
                        border: const pw.TableBorder(
                          horizontalInside:
                              pw.BorderSide(color: border, width: 0.6),
                          bottom: pw.BorderSide(color: border, width: 0.8),
                        ),
                        cellAlignments: {
                          1: pw.Alignment.center,
                          2: pw.Alignment.centerRight,
                          3: pw.Alignment.centerRight,
                        },
                        columnWidths: {
                          0: const pw.FlexColumnWidth(4),
                          1: const pw.FlexColumnWidth(1),
                          2: const pw.FlexColumnWidth(2),
                          3: const pw.FlexColumnWidth(2),
                        },
                      ),
                    pw.SizedBox(height: 12),
                    pw.Align(
                      alignment: pw.Alignment.centerRight,
                      child: pw.Container(
                        width: 235,
                        padding: const pw.EdgeInsets.all(14),
                        decoration: pw.BoxDecoration(
                          color: pale,
                          borderRadius: pw.BorderRadius.circular(9),
                          border: pw.Border.all(color: border),
                        ),
                        child: pw.Column(
                          children: [
                            _summaryRow(
                                'Total quantity', '$totalQuantity', muted),
                            if (order.fulfillment != null) ...[
                              pw.SizedBox(height: 6),
                              _summaryRow(
                                'Fulfilment',
                                order.isDelivery ? 'Delivery' : 'Pickup',
                                muted,
                              ),
                            ],
                            if (order.deliveryFee > 0) ...[
                              pw.SizedBox(height: 6),
                              _summaryRow(
                                'Items subtotal',
                                money.format(order.total - order.deliveryFee),
                                muted,
                              ),
                              pw.SizedBox(height: 6),
                              _summaryRow(
                                'Delivery fee',
                                money.format(order.deliveryFee),
                                muted,
                              ),
                            ],
                            if (order.isDelivery &&
                                (order.deliveryAddress ?? '').isNotEmpty) ...[
                              pw.SizedBox(height: 6),
                              _summaryRow(
                                'Deliver to',
                                order.deliveryAddress!,
                                muted,
                              ),
                            ],
                            pw.SizedBox(height: 9),
                            pw.Container(height: 0.7, color: border),
                            pw.SizedBox(height: 9),
                            pw.Row(
                              mainAxisAlignment:
                                  pw.MainAxisAlignment.spaceBetween,
                              children: [
                                pw.Text(
                                  'TOTAL',
                                  style: const pw.TextStyle(
                                    color: navy,
                                    fontSize: 10,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                                pw.Text(
                                  money.format(order.total),
                                  style: const pw.TextStyle(
                                    color: teal,
                                    fontSize: 15,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    pw.SizedBox(height: 20),
                    pw.Text(
                      'PAYMENT INFORMATION',
                      style: const pw.TextStyle(
                        color: navy,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(12),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: border),
                        borderRadius: pw.BorderRadius.circular(8),
                      ),
                      child: pw.Row(
                        children: [
                          pw.Expanded(
                            child: _detailBlock(
                              'PAYMENT METHOD',
                              cap(order.paymentMethod),
                              navy,
                              muted,
                            ),
                          ),
                          pw.Expanded(
                            child: _detailBlock(
                              'PAYMENT STATUS',
                              cap(order.paymentStatus),
                              navy,
                              muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if ((order.notes ?? '').trim().isNotEmpty) ...[
                      pw.SizedBox(height: 18),
                      pw.Text(
                        'ORDER NOTES',
                        style: const pw.TextStyle(
                          color: navy,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                      pw.SizedBox(height: 7),
                      pw.Container(
                        width: double.infinity,
                        padding: const pw.EdgeInsets.all(12),
                        decoration: pw.BoxDecoration(
                          color: pale,
                          borderRadius: pw.BorderRadius.circular(8),
                        ),
                        child: pw.Text(
                          order.notes!.trim(),
                          style: const pw.TextStyle(color: muted, fontSize: 9),
                        ),
                      ),
                    ],
                    pw.SizedBox(height: 25),
                    pw.Center(
                      child: pw.Column(
                        children: [
                          pw.Text(
                            'Thank you for your business!',
                            style: const pw.TextStyle(
                              color: navy,
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            'We appreciate your trust in us.',
                            style:
                                const pw.TextStyle(color: muted, fontSize: 8),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.only(top: 10),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: border, width: 0.8),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Generated by OrderFlow',
                  style: const pw.TextStyle(color: muted, fontSize: 8),
                ),
                pw.Text(
                  order.invoiceNo,
                  style: const pw.TextStyle(color: muted, fontSize: 8),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  await Printing.sharePdf(
    bytes: await document.save(),
    filename: '${order.invoiceNo}.pdf',
  );
}

pw.Widget _detailBlock(
  String label,
  String value,
  PdfColor valueColor,
  PdfColor labelColor,
) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        label,
        style: pw.TextStyle(
          color: labelColor,
          fontSize: 7,
          fontWeight: pw.FontWeight.bold,
          letterSpacing: 0.7,
        ),
      ),
      pw.SizedBox(height: 5),
      pw.Text(
        value,
        style: pw.TextStyle(
          color: valueColor,
          fontSize: 9,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    ],
  );
}

pw.Widget _summaryRow(String label, String value, PdfColor color) {
  return pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text(label, style: pw.TextStyle(color: color, fontSize: 8)),
      pw.Text(
        value,
        style: pw.TextStyle(
          color: color,
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    ],
  );
}
