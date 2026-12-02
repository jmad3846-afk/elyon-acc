import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// PDF generation is byte based, so it works with browser print/share APIs and
/// does not touch dart:io or platform file paths.
class PdfService {
  Future<Uint8List> invoice(
      {required int number,
      required String kind,
      required String person,
      required DateTime date,
      required String currency,
      required List<PdfInvoiceLine> lines,
      PdfCenterHeader center = const PdfCenterHeader(),
      String paymentType = 'آجل',
      String? cashBox,
      String? notes}) async {
    final doc = pw.Document();
    final fonts = await _fonts();
    final total = lines.fold<double>(0, (v, l) => v + l.quantity * l.price);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(34, 30, 34, 38),
      theme: pw.ThemeData.withFont(base: fonts.$1, bold: fonts.$2),
      textDirection: pw.TextDirection.rtl,
      footer: _footer(fonts.$1),
      build: (_) => [
        _header(center, fonts.$2),
        pw.SizedBox(height: 18),
        _titleCard('$kind رقم $number', 'التاريخ: ${_date(date)}', fonts.$2),
        pw.SizedBox(height: 12),
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: _cardDecoration(PdfColors.grey100),
          child: pw.Row(children: [
            pw.Expanded(child: _keyValue('العميل / المورد', person, fonts.$2)),
            pw.SizedBox(width: 14),
            pw.Expanded(child: _keyValue('طريقة الدفع', paymentType, fonts.$2)),
            pw.SizedBox(width: 14),
            pw.Expanded(
                child: _keyValue('الصندوق', cashBox ?? currency, fonts.$2)),
          ]),
        ),
        pw.SizedBox(height: 22),
        _sectionTitle('تفاصيل الأصناف', fonts.$2),
        pw.SizedBox(height: 8),
        pw.TableHelper.fromTextArray(
          headers: const [
            'م',
            'الصنف',
            'الوحدة',
            'الكمية',
            'السعر الإفرادي',
            'الإجمالي'
          ],
          data: [
            for (final (i, line) in lines.indexed)
              [
                '${i + 1}',
                line.name,
                line.unit,
                _num(line.quantity),
                _num(line.price),
                _num(line.quantity * line.price)
              ]
          ],
          headerPadding:
              const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          cellPadding:
              const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.teal700),
          headerAlignments: {
            0: pw.Alignment.center,
            1: pw.Alignment.centerRight,
            2: pw.Alignment.center,
            3: pw.Alignment.center,
            4: pw.Alignment.center,
            5: pw.Alignment.center,
          },
          cellAlignments: {
            0: pw.Alignment.center,
            1: pw.Alignment.centerRight,
            2: pw.Alignment.center,
            3: pw.Alignment.center,
            4: pw.Alignment.center,
            5: pw.Alignment.center,
          },
          headerStyle: pw.TextStyle(
              font: fonts.$2, color: PdfColors.white, fontSize: 10),
          cellStyle: const pw.TextStyle(fontSize: 9.5),
          border: pw.TableBorder(
            horizontalInside:
                const pw.BorderSide(color: PdfColors.grey300, width: .5),
            bottom: const pw.BorderSide(color: PdfColors.grey300, width: .5),
          ),
          oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
        ),
        pw.SizedBox(height: 16),
        pw.Align(
          alignment: pw.Alignment.centerLeft,
          child: pw.Container(
            width: 235,
            padding:
                const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: _cardDecoration(PdfColors.teal50),
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('الإجمالي النهائي',
                      style: pw.TextStyle(font: fonts.$2, fontSize: 11)),
                  pw.SizedBox(height: 5),
                  pw.Text('${_num(total)} $currency',
                      style: pw.TextStyle(
                          font: fonts.$2,
                          fontSize: 19,
                          color: PdfColors.teal800)),
                ]),
          ),
        ),
        if ((notes ?? '').isNotEmpty) ...[
          pw.SizedBox(height: 14),
          _keyValue('ملاحظات', notes!, fonts.$2),
        ],
      ],
    ));
    return doc.save();
  }

  Future<Uint8List> statement(
      {required String person,
      required DateTime from,
      required DateTime to,
      required String currency,
      required List<PdfStatementLine> movements,
      double openingBalance = 0,
      PdfCenterHeader center = const PdfCenterHeader(),
      String? phone,
      Map<String, PdfBalanceSummary> balances = const {}}) async {
    final doc = pw.Document();
    final fonts = await _fonts();
    var balance = 0.0;
    var openingAdded = false;
    var periodMovementTotal = 0.0;
    final rows = <List<String>>[];
    for (final item in movements) {
      final isOldDebt = item.description.startsWith('دين قديم') ||
          item.description.startsWith('ديون قديمة');
      if (!isOldDebt && !openingAdded) {
        balance += openingBalance;
        rows.add([
          _date(from),
          'رصيد مرحل من الحركات السابقة',
          _num(openingBalance),
          _num(balance)
        ]);
        openingAdded = true;
      }
      balance += item.amount;
      if (!isOldDebt) periodMovementTotal += item.amount;
      rows.add([
        _date(item.date),
        item.description,
        _num(item.amount),
        _num(balance)
      ]);
    }
    if (!openingAdded && openingBalance != 0) {
      balance += openingBalance;
      rows.add([
        _date(from),
        'رصيد مرحل من الحركات السابقة',
        _num(openingBalance),
        _num(balance)
      ]);
    }
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(34, 30, 34, 38),
      theme: pw.ThemeData.withFont(base: fonts.$1, bold: fonts.$2),
      textDirection: pw.TextDirection.rtl,
      footer: _footer(fonts.$1),
      build: (_) => [
        _header(center, fonts.$2),
        pw.SizedBox(height: 18),
        _titleCard('كشف حساب', person, fonts.$2),
        pw.SizedBox(height: 10),
        pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),
            decoration: _cardDecoration(PdfColors.grey100),
            child: pw.Wrap(spacing: 18, runSpacing: 8, children: [
              _keyValue(
                  'الهاتف', (phone ?? '').isEmpty ? '—' : phone!, fonts.$2),
              _keyValue(
                  'فترة الكشف', '${_date(from)} — ${_date(to)}', fonts.$2),
              _keyValue('عملة الحركات', currency, fonts.$2),
              _keyValue('تاريخ الاستخراج', _date(DateTime.now()), fonts.$2),
            ])),
        pw.SizedBox(height: 20),
        _sectionTitle('الحركات المالية', fonts.$2),
        pw.SizedBox(height: 8),
        pw.TableHelper.fromTextArray(
            headers: const ['التاريخ', 'البيان والحركة', 'المبلغ', 'الرصيد'],
            data: rows.isEmpty
                ? [
                    <String>['—', 'لا توجد حركات خلال الفترة المحددة', '—', '—']
                  ]
                : rows,
            headerStyle: pw.TextStyle(
                font: fonts.$2, color: PdfColors.white, fontSize: 10),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerPadding:
                const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 9),
            cellPadding:
                const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 8),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal700),
            headerAlignments: {
              0: pw.Alignment.center,
              1: pw.Alignment.centerRight,
              2: pw.Alignment.center,
              3: pw.Alignment.center,
            },
            cellAlignments: {
              0: pw.Alignment.center,
              1: pw.Alignment.centerRight,
              2: pw.Alignment.center,
              3: pw.Alignment.center,
            },
            border: pw.TableBorder(
              horizontalInside:
                  const pw.BorderSide(color: PdfColors.grey300, width: .5),
              bottom: const pw.BorderSide(color: PdfColors.grey300, width: .5),
            ),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100)),
        pw.SizedBox(height: 14),
        pw.Align(
          alignment: pw.Alignment.centerLeft,
          child: pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: _cardDecoration(PdfColors.teal50),
              child: pw.Text(
                  'رصيد الفترة مع الرصيد المرحل: ${_num(balance)} $currency'
                  '${periodMovementTotal == 0 ? '' : '  •  حركة الفترة: ${_num(periodMovementTotal)} $currency'}',
                  style: pw.TextStyle(
                      font: fonts.$2, fontSize: 13, color: PdfColors.teal800))),
        ),
        if (balances.isNotEmpty) ...[
          pw.SizedBox(height: 20),
          _sectionTitle('ملخص الرصيد الحالي لكل صندوق', fonts.$2),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
              headers: const ['الصندوق', 'له', 'عليه', 'الصافي'],
              data: [
                for (final entry in balances.entries)
                  [
                    _currencyName(entry.key),
                    _num(entry.value.owedToUs),
                    _num(entry.value.owedByUs),
                    _num(entry.value.net)
                  ]
              ],
              headerStyle: pw.TextStyle(
                  font: fonts.$2, color: PdfColors.white, fontSize: 10),
              cellStyle: const pw.TextStyle(fontSize: 10),
              headerPadding:
                  const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              cellPadding:
                  const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColors.teal700),
              cellAlignments: {
                0: pw.Alignment.centerRight,
                1: pw.Alignment.center,
                2: pw.Alignment.center,
                3: pw.Alignment.center,
              },
              headerAlignments: {
                0: pw.Alignment.centerRight,
                1: pw.Alignment.center,
                2: pw.Alignment.center,
                3: pw.Alignment.center,
              },
              border: pw.TableBorder(
                horizontalInside:
                    const pw.BorderSide(color: PdfColors.grey300, width: .5),
                bottom:
                    const pw.BorderSide(color: PdfColors.grey300, width: .5),
              ),
              oddRowDecoration:
                  const pw.BoxDecoration(color: PdfColors.grey100)),
        ],
      ],
    ));
    return doc.save();
  }

  Future<void> printInvoice(
      {required int number,
      required String kind,
      required String person,
      required DateTime date,
      required String currency,
      required List<PdfInvoiceLine> lines,
      PdfCenterHeader center = const PdfCenterHeader(),
      String paymentType = 'آجل',
      String? cashBox}) async {
    final bytes = await invoice(
        number: number,
        kind: kind,
        person: person,
        date: date,
        currency: currency,
        lines: lines,
        center: center,
        paymentType: paymentType,
        cashBox: cashBox);
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }

  Future<void> shareInvoice(
      {required int number,
      required String kind,
      required String person,
      required DateTime date,
      required String currency,
      required List<PdfInvoiceLine> lines,
      PdfCenterHeader center = const PdfCenterHeader(),
      String paymentType = 'آجل',
      String? cashBox}) async {
    final bytes = await invoice(
        number: number,
        kind: kind,
        person: person,
        date: date,
        currency: currency,
        lines: lines,
        center: center,
        paymentType: paymentType,
        cashBox: cashBox);
    await Printing.sharePdf(bytes: bytes, filename: 'invoice-$number.pdf');
  }

  Future<void> printStatement(
      {required String person,
      required DateTime from,
      required DateTime to,
      required String currency,
      required List<PdfStatementLine> movements,
      PdfCenterHeader center = const PdfCenterHeader(),
      String? phone,
      Map<String, PdfBalanceSummary> balances = const {}}) async {
    final bytes = await statement(
        person: person,
        from: from,
        to: to,
        currency: currency,
        movements: movements,
        center: center,
        phone: phone,
        balances: balances);
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }

  Future<void> shareStatement(
      {required String person,
      required DateTime from,
      required DateTime to,
      required String currency,
      required List<PdfStatementLine> movements,
      PdfCenterHeader center = const PdfCenterHeader(),
      String? phone,
      Map<String, PdfBalanceSummary> balances = const {}}) async {
    final bytes = await statement(
        person: person,
        from: from,
        to: to,
        currency: currency,
        movements: movements,
        center: center,
        phone: phone,
        balances: balances);
    await Printing.sharePdf(bytes: bytes, filename: 'statement.pdf');
  }

  Future<(pw.Font, pw.Font)> _fonts() async {
    final arabic =
        await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf');
    final font = pw.Font.ttf(arabic);
    return (font, font);
  }

  pw.Widget _titleCard(String title, String subtitle, pw.Font bold) =>
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: _cardDecoration(PdfColors.teal700),
        child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(title,
                  style: pw.TextStyle(
                      font: bold, fontSize: 17, color: PdfColors.white)),
              pw.Text(subtitle,
                  style:
                      const pw.TextStyle(fontSize: 10, color: PdfColors.white)),
            ]),
      );

  pw.Widget _sectionTitle(String title, pw.Font bold) => pw.Text(title,
      style: pw.TextStyle(font: bold, fontSize: 13, color: PdfColors.teal800));

  pw.Widget _keyValue(String label, String value, pw.Font bold) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label,
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
          pw.SizedBox(height: 3),
          pw.Text(value, style: pw.TextStyle(font: bold, fontSize: 10)),
        ],
      );

  pw.BoxDecoration _cardDecoration(PdfColor color) => pw.BoxDecoration(
      color: color,
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(7)));

  pw.Widget Function(pw.Context) _footer(pw.Font font) => (context) =>
      pw.Container(
        alignment: pw.Alignment.center,
        margin: const pw.EdgeInsets.only(top: 10),
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300))),
        child: pw.Text(
            'إليون للمحاسبة  •  ${context.pageNumber} / ${context.pagesCount}',
            style: pw.TextStyle(
                font: font, fontSize: 8, color: PdfColors.grey700)),
      );

  String _currencyName(String code) => switch (code) {
        'SYP' => 'الليرة السورية',
        'USD' => 'الدولار الأمريكي',
        'SHAM_CASH' => 'شام كاش',
        _ => code,
      };

  pw.Widget _header(PdfCenterHeader center, pw.Font bold) => pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: PdfColors.teal))),
        child: pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (center.logo != null)
                pw.Container(
                    width: 56,
                    height: 56,
                    margin: const pw.EdgeInsetsDirectional.only(end: 10),
                    child: pw.Image(pw.MemoryImage(center.logo!),
                        fit: pw.BoxFit.contain)),
              pw.Expanded(
                  child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                    pw.Text(center.name,
                        style: pw.TextStyle(
                            font: bold,
                            fontSize: 18,
                            color: PdfColors.teal800)),
                    if ((center.services ?? '').isNotEmpty)
                      pw.Text(center.services!),
                    pw.Text([
                      if ((center.phoneOne ?? '').isNotEmpty) center.phoneOne!,
                      if ((center.phoneTwo ?? '').isNotEmpty) center.phoneTwo!,
                      if ((center.taxNumber ?? '').isNotEmpty)
                        'الرقم الضريبي: ${center.taxNumber}'
                    ].join('  •  ')),
                  ])),
            ],
          ),
        ),
      );
  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String _num(num n) => n.toStringAsFixed(n % 1 == 0 ? 0 : 2);
}

class PdfInvoiceLine {
  const PdfInvoiceLine(
      {required this.name,
      required this.quantity,
      required this.unit,
      required this.price});
  final String name;
  final double quantity;
  final String unit;
  final double price;
}

class PdfStatementLine {
  const PdfStatementLine(
      {required this.date, required this.description, required this.amount});
  final DateTime date;
  final String description;
  final double amount;
}

class PdfBalanceSummary {
  const PdfBalanceSummary({required this.owedToUs, required this.owedByUs});
  final double owedToUs;
  final double owedByUs;
  double get net => owedToUs - owedByUs;
}

class PdfCenterHeader {
  const PdfCenterHeader(
      {this.name = 'مركز إليون',
      this.logo,
      this.phoneOne,
      this.phoneTwo,
      this.taxNumber,
      this.services});
  final String name;
  final Uint8List? logo;
  final String? phoneOne;
  final String? phoneTwo;
  final String? taxNumber;
  final String? services;
}
