import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../features/common/models/models.dart';
import 'formatters.dart';

/// The built-in PDF font only knows Latin letters, so emoji and other symbols are dropped.
String _clean(String s) => String.fromCharCodes(s.runes.where((r) => r < 0x250)).trim();

String _money(num v) => 'Rs. ${v.toStringAsFixed(0)}';

/// Builds a small order slip (A5) and opens the Android print / save-as-PDF / share dialog.
Future<void> printOrderSlip(Order o, {required String kitchenName}) async {
  final doc = pw.Document(title: 'HomeCrave order ${o.number}');

  pw.Widget line(String a, String b, {bool bold = false, double size = 10}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Expanded(child: pw.Text(a, style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal))),
          pw.Text(b, style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
        ]),
      );

  final address = _clean(o.addressText);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('HomeCrave', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.Text(_clean(kitchenName), style: const pw.TextStyle(fontSize: 12)),
        pw.Divider(),
        line('Order #${o.number}', dayAndTime(o.createdAt), bold: true, size: 12),
        line(o.isDelivery ? 'Delivery${o.zoneName.isEmpty ? '' : ' (${_clean(o.zoneName)})'}' : 'Pickup', o.status.label),
        if (o.scheduledFor != null) line('Scheduled for', dayAndTime(o.scheduledFor!), bold: true),
        pw.SizedBox(height: 6),
        pw.Text('Customer', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
        pw.Text(_clean(o.customerName), style: const pw.TextStyle(fontSize: 11)),
        pw.Text(o.customerPhone, style: const pw.TextStyle(fontSize: 11)),
        if (o.isDelivery && address.isNotEmpty) pw.Text(address, style: const pw.TextStyle(fontSize: 10)),
        pw.Divider(),
        for (final i in o.items) line('${i.quantity} x ${_clean(i.name)}', _money(i.lineTotal)),
        pw.Divider(),
        line('Food subtotal', _money(o.subtotal)),
        if (o.discount > 0) line('Promo ${o.promoCode ?? ''}', '- ${_money(o.discount)}'),
        line(o.isDelivery ? 'Delivery fee' : 'Pickup', o.isDelivery ? _money(o.deliveryFee) : 'Free'),
        pw.Divider(),
        line(o.paymentStatus == 'paid' ? 'Paid in cash' : 'Total to collect (cash)', _money(o.total), bold: true, size: 13),
        if (o.notes.trim().isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Text('Notes: ${_clean(o.notes)}', style: const pw.TextStyle(fontSize: 10)),
        ],
        pw.Spacer(),
        pw.Center(child: pw.Text('Thank you for ordering with HomeCrave - Pir Mahal', style: const pw.TextStyle(fontSize: 9))),
      ]),
    ),
  );

  await Printing.layoutPdf(name: 'HomeCrave-order-${o.number}', onLayout: (_) async => doc.save());
}
