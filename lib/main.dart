import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:file_picker/file_picker.dart';
import 'package:printing/printing.dart';
import 'data/database/app_database.dart';
import 'data/memory/memory_accounting_store.dart';
import 'providers/database_provider.dart';
import 'services/pdf_service.dart';

void main() => runApp(const ProviderScope(child: ElyonApp()));

class ElyonApp extends StatelessWidget {
  const ElyonApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'إليون للمحاسبة',
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff087e76)),
          fontFamily: 'Arial',
          scaffoldBackgroundColor: const Color(0xfff5f7f8),
          appBarTheme: const AppBarTheme(centerTitle: false),
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xff43c5b2), brightness: Brightness.dark),
          fontFamily: 'Arial',
        ),
        themeMode: ThemeMode.system,
        home: const Directionality(
            textDirection: TextDirection.rtl, child: Dashboard()),
      );
}

class Dashboard extends ConsumerStatefulWidget {
  const Dashboard({super.key});
  @override
  ConsumerState<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<Dashboard> {
  int selected = 0;
  DateTime? reportFrom;
  DateTime? reportTo;
  String searchText = '';
  final pages = const [
    'الرئيسية',
    'الأشخاص',
    'المنتجات',
    'الوحدات',
    'فواتير البيع',
    'فواتير التوريد',
    'سندات القبض والدفع',
    'الصندوق',
    'الموظفون',
    'المصاريف',
    'الإيرادات المتنوعة',
    'ملخص الدخل والأرباح',
    'إعدادات المركز',
  ];
  final icons = const [
    Icons.dashboard_outlined,
    Icons.people_outline,
    Icons.inventory_2_outlined,
    Icons.straighten_outlined,
    Icons.point_of_sale_outlined,
    Icons.local_shipping_outlined,
    Icons.receipt_long_outlined,
    Icons.account_balance_wallet_outlined,
    Icons.badge_outlined,
    Icons.money_off_outlined,
    Icons.add_chart_outlined,
    Icons.analytics_outlined,
    Icons.settings_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 850;
    return Scaffold(
      appBar: AppBar(title: Text(pages[selected]), actions: [
        Padding(
            padding: const EdgeInsetsDirectional.only(end: 14),
            child: Center(
                child: Text(
                    kIsWeb
                        ? 'Chrome • بيانات مؤقتة للجلسة'
                        : 'SQLite • تخزين محلي',
                    style: const TextStyle(fontSize: 12, color: Colors.grey)))),
      ]),
      drawer: wide ? null : Drawer(child: _navigation()),
      body: Row(children: [
        if (wide) SizedBox(width: 245, child: _navigation()),
        Expanded(
            child: selected == 0 ? _overview() : _modulePage(pages[selected]))
      ]),
      floatingActionButton: selected == 0
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _addDialog(context),
              icon: const Icon(Icons.add),
              label: const Text('إضافة')),
    );
  }

  Widget _navigation() => SafeArea(
        child: Column(children: [
          const Padding(
            padding: EdgeInsets.all(22),
            child: Row(children: [
              Icon(Icons.account_balance, color: Color(0xff087e76), size: 32),
              SizedBox(width: 10),
              Text('إليون للمحاسبة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            ]),
          ),
          Expanded(
              child: ListView.builder(
            itemCount: pages.length,
            itemBuilder: (_, i) => ListTile(
              leading: Icon(icons[i]),
              title: Text(pages[i]),
              selected: selected == i,
              onTap: () {
                setState(() {
                  selected = i;
                  searchText = '';
                });
                if (Navigator.canPop(context)) Navigator.pop(context);
              },
            ),
          )),
          Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                  kIsWeb
                      ? 'الويب: تخزين مؤقت داخل الجلسة'
                      : 'تخزين SQLite محلي',
                  style: const TextStyle(color: Colors.grey))),
        ]),
      );

  Widget _overview() {
    final memory = ref.read(memoryAccountingStoreProvider);
    if (kIsWeb) {
      final sales = memory.invoices
          .where((i) => i.kind == 'بيع' && i.currency == 'SYP')
          .fold<double>(0, (v, i) => v + i.total);
      return _overviewContent(
          memory.cashBalance('SYP'),
          memory.cashBalance('USD'),
          memory.cashBalance('SHAM_CASH'),
          sales,
          memory.profit(currency: 'SYP').netProfit);
    }
    return FutureBuilder<Map<String, double>>(
      future: _nativeOverviewValues(),
      builder: (context, snapshot) => snapshot.hasData
          ? _overviewContent(
              snapshot.data!['syp']!,
              snapshot.data!['usd']!,
              snapshot.data!['sham']!,
              snapshot.data!['sales']!,
              snapshot.data!['profit']!)
          : const Center(child: CircularProgressIndicator()),
    );
  }

  Future<Map<String, double>> _nativeOverviewValues() async {
    final db = ref.read(databaseProvider)!;
    final sales = await (db.select(db.invoices)
          ..where((i) => i.kind.equals('بيع') & i.currency.equals('SYP')))
        .get();
    final profit = await db.profitSummary(currency: 'SYP');
    return {
      'syp': await db.cashBalance('SYP'),
      'usd': await db.cashBalance('USD'),
      'sham': await db.cashBalance('SHAM_CASH'),
      'sales': sales.fold<double>(0, (v, i) => v + i.total),
      'profit': profit.netProfit
    };
  }

  Widget _overviewContent(double cashSyp, double cashUsd, double cashSham,
          double sales, double netProfit) =>
      ListView(padding: const EdgeInsets.all(22), children: [
        const Text('مرحباً بك',
            style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
        const SizedBox(height: 5),
        const Text('ملخص الحسابات والمستودع'),
        const SizedBox(height: 20),
        Wrap(spacing: 14, runSpacing: 14, children: [
          _card('الصندوق — ل.س', cashSyp.toStringAsFixed(2),
              Icons.payments_outlined),
          _card(
              'الصندوق — USD', cashUsd.toStringAsFixed(2), Icons.attach_money),
          _card('الصندوق — شام كاش', cashSham.toStringAsFixed(2),
              Icons.account_balance_wallet_outlined),
          _card('مبيعات الفترة — ل.س', sales.toStringAsFixed(2),
              Icons.trending_up),
          _card(
              'صافي الربح — ل.س', netProfit.toStringAsFixed(2), Icons.insights),
        ]),
        const SizedBox(height: 22),
        Card(
            child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('الوصول السريع',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 14),
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        for (final (label, pageIndex) in [
                          ('فاتورة بيع', 4),
                          ('فاتورة توريد', 5),
                          ('سند قبض / دفع', 6),
                          ('مصروف', 9),
                          ('إيراد', 10)
                        ])
                          OutlinedButton.icon(
                              onPressed: () {
                                setState(() => selected = pageIndex);
                                _addDialog(context);
                              },
                              icon: const Icon(Icons.add),
                              label: Text(label)),
                      ]),
                    ]))),
        const SizedBox(height: 18),
        const Card(
            child: Padding(
                padding: EdgeInsets.all(22),
                child: Center(
                    child: Text('تظهر هنا آخر الحركات بعد تسجيلها',
                        style: TextStyle(color: Colors.grey))))),
      ]);

  Widget _card(String title, String value, IconData icon) => SizedBox(
      width: 250,
      child: Card(
          child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: const Color(0xff087e76)),
                    const SizedBox(height: 14),
                    Text(title, style: const TextStyle(color: Colors.grey)),
                    const SizedBox(height: 6),
                    Text(value,
                        style: const TextStyle(
                            fontSize: 23, fontWeight: FontWeight.bold))
                  ]))));

  Widget _modulePage(String title) =>
      ListView(padding: const EdgeInsets.all(24), children: [
        Row(children: [
          Icon(icons[pages.indexOf(title)],
              size: 34, color: const Color(0xff087e76)),
          const SizedBox(width: 12),
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 23, fontWeight: FontWeight.bold))),
          if (title == 'الأشخاص' || title == 'المنتجات') _approvalButton(title)
        ]),
        const SizedBox(height: 18),
        Card(
            child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_description(title),
                          style: const TextStyle(fontSize: 16)),
                      const SizedBox(height: 16),
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        if (title == 'ملخص الدخل والأرباح') ...[
                          for (final period in [
                            'اليوم',
                            'هذا الأسبوع',
                            'هذا الشهر',
                            'فترة مخصصة'
                          ])
                            OutlinedButton(
                                onPressed: () => _choosePeriod(period),
                                child: Text(period)),
                        ] else if (title == 'الصندوق') ...[
                          _cashboxCards(),
                        ] else if (title == 'إعدادات المركز') ...[
                          FilledButton.icon(
                              onPressed: () => _centerSettingsDialog(),
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('تعديل بيانات المركز')),
                        ] else if (title == 'الأشخاص') ...[
                          OutlinedButton.icon(
                              onPressed: _printPersonStatement,
                              icon: const Icon(Icons.picture_as_pdf_outlined),
                              label: const Text('كشف حساب PDF')),
                        ] else
                          FilledButton.icon(
                              onPressed: () => _addDialog(context),
                              icon: const Icon(Icons.add),
                              label: Text('إضافة إلى $title')),
                      ]),
                    ]))),
        const SizedBox(height: 14),
        FutureBuilder<List<String>>(
          future: _loadRecords(title),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(
                  child: Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator()));
            final rows = (snapshot.data ?? const <String>[])
                .where((line) =>
                    searchText.isEmpty ||
                    line.toLowerCase().contains(searchText.toLowerCase()))
                .toList();
            return Column(children: [
              if (rows.isEmpty)
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(28),
                        child: Center(
                            child: Text('لا توجد سجلات مطابقة',
                                style: TextStyle(color: Colors.grey)))))
              else
                Card(
                    child: Column(children: [
                  for (final row in rows)
                    ListTile(
                        leading: Icon(
                          title == 'فواتير البيع' || title == 'فواتير التوريد'
                              ? Icons.picture_as_pdf_outlined
                              : Icons.receipt_long_outlined,
                          color: title == 'فواتير البيع' ||
                                  title == 'فواتير التوريد'
                              ? const Color(0xff087e76)
                              : null,
                        ),
                        title: Text(row),
                        dense: true,
                        onTap: title == 'فواتير البيع' ||
                                title == 'فواتير التوريد'
                            ? () {
                                final match =
                                    RegExp(r'^فاتورة (\d+)').firstMatch(row);
                                final id = int.tryParse(match?.group(1) ?? '');
                                if (id != null) _showInvoicePdf(id);
                              }
                            : null)
                ])),
              const SizedBox(height: 10),
              TextField(
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'بحث في السجلات',
                      border: OutlineInputBorder()),
                  onChanged: (v) => setState(() => searchText = v)),
            ]);
          },
        ),
      ]);

  Widget _cashboxCards() {
    final memory = ref.read(memoryAccountingStoreProvider);
    if (kIsWeb)
      return Wrap(spacing: 10, runSpacing: 10, children: [
        _card('الرصيد — ل.س', memory.cashBalance('SYP').toStringAsFixed(2),
            Icons.payments_outlined),
        _card('الرصيد — USD', memory.cashBalance('USD').toStringAsFixed(2),
            Icons.attach_money),
        _card(
            'الرصيد — شام كاش',
            memory.cashBalance('SHAM_CASH').toStringAsFixed(2),
            Icons.account_balance_wallet_outlined),
      ]);
    return FutureBuilder<List<double>>(future: () async {
      final db = ref.read(databaseProvider)!;
      return [
        await db.cashBalance('SYP'),
        await db.cashBalance('USD'),
        await db.cashBalance('SHAM_CASH')
      ];
    }(), builder: (context, snapshot) {
      if (!snapshot.hasData) return const CircularProgressIndicator();
      final v = snapshot.data!;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        _card('الرصيد — ل.س', v[0].toStringAsFixed(2), Icons.payments_outlined),
        _card('الرصيد — USD', v[1].toStringAsFixed(2), Icons.attach_money),
        _card('الرصيد — شام كاش', v[2].toStringAsFixed(2),
            Icons.account_balance_wallet_outlined)
      ]);
    });
  }

  Widget _approvalButton(String title) {
    final memory = ref.read(memoryAccountingStoreProvider);
    final future = kIsWeb
        ? Future<bool>.value(title == 'الأشخاص'
            ? memory.peopleApproved
            : memory.productsApproved)
        : (title == 'الأشخاص'
            ? ref.read(databaseProvider)!.peopleApproved
            : ref.read(databaseProvider)!.productsApproved);
    return FutureBuilder<bool>(
        future: future,
        builder: (context, snapshot) {
          final approved = snapshot.data ?? false;
          return OutlinedButton.icon(
            onPressed: approved
                ? null
                : () =>
                    title == 'الأشخاص' ? _approvePeople() : _approveProducts(),
            icon: Icon(approved ? Icons.lock_outline : Icons.verified_outlined),
            label: Text(approved ? 'معتمد' : 'اعتماد'),
          );
        });
  }

  Future<void> _approvePeople() async {
    final ctrls = List.generate(3, (_) => TextEditingController());
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('اعتماد الأشخاص والصناديق'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text(
                    'أدخل الأرصدة الفعلية الحالية. سيُقفل تسجيل الذمم القديمة بعد الاعتماد.'),
                for (final (i, label) in [
                  (0, 'رصيد صندوق الليرة السورية'),
                  (1, 'رصيد صندوق الدولار'),
                  (2, 'رصيد صندوق شام كاش')
                ])
                  Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: TextField(
                          controller: ctrls[i],
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                              labelText: label,
                              border: const OutlineInputBorder()))),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('اعتماد نهائي'))
              ],
            ));
    if (confirmed == true) {
      double n(int i) => double.tryParse(ctrls[i].text) ?? 0;
      try {
        if (kIsWeb)
          ref
              .read(memoryAccountingStoreProvider)
              .approvePeople(cashSyp: n(0), cashUsd: n(1), cashSham: n(2));
        else
          await ref
              .read(databaseProvider)!
              .approvePeople(cashSyp: n(0), cashUsd: n(1), cashSham: n(2));
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    for (final c in ctrls) {
      c.dispose();
    }
  }

  Future<void> _approveProducts() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('اعتماد كميات المستودع'),
                content: const Text(
                    'بعد الاعتماد لن يمكن تغيير الكميات يدوياً. تستمر حركة المخزون عبر الفواتير فقط.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('اعتماد نهائي'))
                ]));
    if (confirmed == true) {
      try {
        if (kIsWeb)
          ref.read(memoryAccountingStoreProvider).approveProducts();
        else
          await ref.read(databaseProvider)!.approveProducts();
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<List<String>> _loadRecords(String title) async {
    if (kIsWeb) {
      final store = ref.read(memoryAccountingStoreProvider);
      return switch (title) {
        'الأشخاص' => [
            for (final p in store.people.values)
              '${p.name}  •  ${p.kind}  •  ذمم: ${p.balances['SYP']!.toStringAsFixed(2)} ل.س / ${p.balances['USD']!.toStringAsFixed(2)} USD / ${p.balances['SHAM_CASH']!.toStringAsFixed(2)} شام كاش'
          ],
        'المنتجات' => [
            for (final p in store.products.values)
              '${p.name}  •  ${p.quantity} ${p.unit}  •  تكلفة ${p.cost} / بيع ${p.price} ${p.currency}'
          ],
        'الوحدات' => store.units.toList(),
        'فواتير البيع' || 'فواتير التوريد' => [
            for (final i in store.invoices.where(
                (i) => i.kind == (title == 'فواتير البيع' ? 'بيع' : 'توريد')))
              'فاتورة ${i.id} • ${i.total.toStringAsFixed(2)} ${i.currency} • ${i.date.toLocal()}'
          ],
        'الصندوق' => [
            for (final m in store.cash.reversed)
              '${m.kind} • ${m.amount.toStringAsFixed(2)} ${m.currency} • ${m.description}'
          ],
        'الموظفون' => [
            for (final e in store.employees.values)
              '${e.name} • ${e.jobTitle ?? 'عامل'} • سلفة: ${e.advanceBalances['SYP']} ل.س / ${e.advanceBalances['USD']} USD / ${e.advanceBalances['SHAM_CASH']} شام كاش'
          ],
        'المصاريف' => [
            for (final e in store.expenses.reversed)
              '${e.category} • ${e.description} • ${e.amount.toStringAsFixed(2)} ${e.currency}'
          ],
        'الإيرادات المتنوعة' => [
            for (final r in store.revenues.reversed)
              '${r.description} • ${r.amount.toStringAsFixed(2)} ${r.currency}'
          ],
        'ملخص الدخل والأرباح' => [
            for (final c in ['SYP', 'USD', 'SHAM_CASH'])
              _summaryLine(
                  c, store.profit(currency: c, from: reportFrom, to: reportTo))
          ],
        'إعدادات المركز' => [
            '${store.centerSettings.name} • ${store.centerSettings.phoneOne ?? ''} • ${store.centerSettings.taxNumber ?? ''}',
            store.centerSettings.services ?? 'لا توجد خدمات مسجلة'
          ],
        _ => <String>[],
      };
    }
    final db = ref.read(databaseProvider)!;
    switch (title) {
      case 'الأشخاص':
        final rows = await db.select(db.persons).get();
        return [
          for (final p in rows)
            '${p.name} • ${p.kind} • ذمم ${p.balanceSyp} ل.س / ${p.balanceUsd} USD / ${p.balanceShamCash} شام كاش'
        ];
      case 'المنتجات':
        final rows = await db.select(db.products).get();
        return [
          for (final p in rows)
            '${p.name} • ${p.quantity} • تكلفة ${p.costPrice} / بيع ${p.salePrice} ${p.currency}'
        ];
      case 'الوحدات':
        return [for (final u in await db.select(db.units).get()) u.name];
      case 'فواتير البيع':
      case 'فواتير التوريد':
        final kind = title == 'فواتير البيع' ? 'بيع' : 'توريد';
        final rows = await (db.select(db.invoices)
              ..where((i) => i.kind.equals(kind)))
            .get();
        return [
          for (final i in rows)
            'فاتورة ${i.id} • ${i.total.toStringAsFixed(2)} ${i.currency} • ${i.createdAt}'
        ];
      case 'الصندوق':
        return [
          for (final m in (await db.select(db.cashMovements).get()).reversed)
            '${m.kind} • ${m.amount.toStringAsFixed(2)} ${m.currency} • ${m.description}'
        ];
      case 'الموظفون':
        return [
          for (final e in await db.select(db.employees).get())
            '${e.name} • ${e.jobTitle ?? 'عامل'} • ${e.agreedWage} ${e.currency}'
        ];
      case 'المصاريف':
        return [
          for (final e in (await db.select(db.expenses).get()).reversed)
            '${e.description} • ${e.amount.toStringAsFixed(2)} ${e.currency}'
        ];
      case 'الإيرادات المتنوعة':
        return [
          for (final r in (await db.select(db.otherRevenues).get()).reversed)
            '${r.description} • ${r.amount.toStringAsFixed(2)} ${r.currency}'
        ];
      case 'ملخص الدخل والأرباح':
        return [
          for (final c in ['SYP', 'USD', 'SHAM_CASH'])
            _summaryLine(
                c,
                await db.profitSummary(
                    currency: c, from: reportFrom, to: reportTo))
        ];
      case 'إعدادات المركز':
        final s = await db.loadCenterSettings();
        return [
          '${s.name} • ${s.phoneOne ?? ''} / ${s.phoneTwo ?? ''} • ${s.taxNumber ?? ''}',
          s.services ?? 'لا توجد خدمات مسجلة'
        ];
      default:
        return [];
    }
  }

  String _summaryLine(String currency, dynamic s) =>
      '$currency: مبيعات ${s.sales.toStringAsFixed(2)} • تكلفة ${s.cogs.toStringAsFixed(2)} • مجمل الربح ${s.grossProfit.toStringAsFixed(2)} • تشغيلية ${s.operationalExpenses.toStringAsFixed(2)} • أخرى ${s.otherExpenses.toStringAsFixed(2)} • إيرادات ${s.otherRevenue.toStringAsFixed(2)} • صافي ${s.netProfit.toStringAsFixed(2)}';

  Future<void> _choosePeriod(String period) async {
    final now = DateTime.now();
    DateTime start;
    if (period == 'اليوم') {
      start = DateTime(now.year, now.month, now.day);
    } else if (period == 'هذا الأسبوع') {
      final today = DateTime(now.year, now.month, now.day);
      start = today.subtract(Duration(days: today.weekday - DateTime.monday));
    } else if (period == 'هذا الشهر') {
      start = DateTime(now.year, now.month);
    } else {
      final from = await showDatePicker(
          context: context,
          initialDate: reportFrom ?? DateTime(now.year, now.month, 1),
          firstDate: DateTime(2000),
          lastDate: now);
      if (from == null || !mounted) return;
      final to = await showDatePicker(
          context: context,
          initialDate: reportTo ?? now,
          firstDate: from,
          lastDate: now);
      if (to == null || !mounted) return;
      setState(() {
        reportFrom = from;
        reportTo = DateTime(to.year, to.month, to.day, 23, 59, 59);
      });
      return;
    }
    setState(() {
      reportFrom = start;
      reportTo = now;
    });
  }

  String _description(String title) => switch (title) {
        'الأشخاص' =>
          'إدارة العملاء والموردين وأرصدتهم بالليرة السورية والدولار.',
        'المنتجات' =>
          'إدارة الأسعار والمخزون. تُعتمد الكمية الافتتاحية مرة واحدة.',
        'الوحدات' => 'وحدات القياس المستخدمة في المنتجات.',
        'فواتير البيع' =>
          'تسجيل المبيعات وتحديث المخزون والصندوق أو ذمم العملاء.',
        'فواتير التوريد' =>
          'تسجيل المشتريات وتحديث المخزون والصندوق أو ذمم الموردين.',
        'سندات القبض والدفع' =>
          'تسجيل القبض والدفع مع دعم تحويل العملة في حساب الشخص.',
        'الصندوق' => 'حركة النقد ورصيد مستقل لكل عملة.',
        'الموظفون' => 'ملفات العاملين والسلف المسددة والمستحقة والأجور.',
        'المصاريف' => 'المصاريف التشغيلية والتصنيفات الأخرى.',
        'الإيرادات المتنوعة' =>
          'الإيرادات التي تدخل الصندوق خارج فواتير البيع.',
        'ملخص الدخل والأرباح' =>
          'المبيعات وتكلفة البضاعة والمصاريف والإيرادات وصافي الربح لكل عملة.',
        'إعدادات المركز' =>
          'بيانات المركز التي تظهر في ترويسة الفواتير وكشوف الحساب.',
        _ => 'لوحة ملخص الحسابات والمستودع.',
      };

  Future<void> _addDialog(BuildContext context) async {
    final title = pages[selected];
    if (title == 'إعدادات المركز') {
      await _centerSettingsDialog();
      return;
    }
    final memory = ref.read(memoryAccountingStoreProvider);
    final db = ref.read(databaseProvider);
    final controllers = List.generate(7, (_) => TextEditingController());
    final unitNamesById = <int, String>{};
    if (!kIsWeb)
      for (final u in await db!.select(db.units).get()) {
        unitNamesById[u.id] = u.name;
      }
    final units =
        kIsWeb ? memory.units.toList() : unitNamesById.values.toList();
    final peopleOptions = kIsWeb
        ? [
            for (final p in memory.people.values)
              LookupOption(id: p.id, label: p.name, kind: p.kind)
          ]
        : [
            for (final p in await db!.select(db.persons).get())
              LookupOption(id: p.id, label: p.name, kind: p.kind)
          ];
    final personChoices = title == 'فواتير البيع'
        ? peopleOptions
            .where((p) => p.kind == 'عميل' || p.kind == 'كلاهما')
            .toList()
        : title == 'فواتير التوريد'
            ? peopleOptions
                .where((p) => p.kind == 'مورد' || p.kind == 'كلاهما')
                .toList()
            : peopleOptions;
    final productOptions = kIsWeb
        ? [
            for (final p in memory.products.values)
              LookupOption(
                  id: p.id,
                  label: p.name,
                  unit: p.unit,
                  cost: p.cost,
                  price: p.price,
                  quantity: p.quantity)
          ]
        : [
            for (final p in await db!.select(db.products).get())
              LookupOption(
                  id: p.id,
                  label: p.name,
                  unit: unitNamesById[p.unitId],
                  cost: p.costPrice,
                  price: p.salePrice,
                  quantity: p.quantity)
          ];
    final employeeOptions = kIsWeb
        ? [
            for (final e in memory.employees.values)
              LookupOption(id: e.id, label: e.name)
          ]
        : [
            for (final e in await db!.select(db.employees).get())
              LookupOption(id: e.id, label: e.name)
          ];
    final peopleApproved =
        kIsWeb ? memory.peopleApproved : await db!.peopleApproved;
    final productsApproved =
        kIsWeb ? memory.productsApproved : await db!.productsApproved;
    var currency = 'SYP';
    var category = 'المصاريف التشغيلية';
    var personKind = 'عميل';
    var unit = units.isEmpty ? 'قطعة' : units.first;
    var employeeKind = 'سلفة';
    var employeeMovementMode = false;
    var voucherKind = 'قبض';
    var cashInvoice = true;
    var printAfterSave = false;
    var targetCurrency = 'USD';
    var owesUs = true;
    var oldDebtCurrency = 'SYP';
    LookupOption? selectedPerson;
    LookupOption? selectedProduct;
    LookupOption? selectedEmployee;
    final invoiceDraft = <MemoryInvoiceLine>[];
    final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) =>
            StatefulBuilder(builder: (dialogContext, refresh) {
              final fields = <Widget>[];
              Widget field(int i, String label,
                      {bool number = false,
                      void Function(String)? onChanged}) =>
                  Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextField(
                          controller: controllers[i],
                          keyboardType: number
                              ? const TextInputType.numberWithOptions(
                                  decimal: true)
                              : TextInputType.text,
                          onChanged: onChanged,
                          decoration: InputDecoration(
                              labelText: label,
                              border: const OutlineInputBorder())));
              Widget currencies({String? label}) => DropdownButtonFormField<
                      String>(
                  initialValue: currency,
                  decoration:
                      InputDecoration(labelText: label ?? 'عملة الصندوق'),
                  items: const [
                    DropdownMenuItem(value: 'SYP', child: Text('ليرة سورية')),
                    DropdownMenuItem(value: 'USD', child: Text('دولار أمريكي')),
                    DropdownMenuItem(value: 'SHAM_CASH', child: Text('شام كاش'))
                  ],
                  onChanged: (v) => refresh(() => currency = v ?? 'SYP'));
              switch (title) {
                case 'الأشخاص':
                  fields.addAll([
                    field(0, 'اسم الشخص'),
                    field(1, 'رقم الهاتف'),
                    DropdownButtonFormField<String>(
                        initialValue: personKind,
                        decoration: const InputDecoration(labelText: 'النوع'),
                        items: const [
                          DropdownMenuItem(value: 'عميل', child: Text('عميل')),
                          DropdownMenuItem(value: 'مورد', child: Text('مورد')),
                          DropdownMenuItem(
                              value: 'كلاهما', child: Text('كلاهما'))
                        ],
                        onChanged: (v) =>
                            refresh(() => personKind = v ?? 'عميل'))
                  ]);
                  if (!peopleApproved)
                    fields.addAll([
                      const Divider(),
                      const Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text('ذمة قديمة (اختيارية)',
                              style: TextStyle(fontWeight: FontWeight.bold))),
                      field(2, 'مبلغ الذمة القديمة', number: true),
                      DropdownButtonFormField<String>(
                          initialValue: oldDebtCurrency,
                          decoration:
                              const InputDecoration(labelText: 'عملة الذمة'),
                          items: const [
                            DropdownMenuItem(
                                value: 'SYP', child: Text('ليرة سورية')),
                            DropdownMenuItem(
                                value: 'USD', child: Text('دولار أمريكي')),
                            DropdownMenuItem(
                                value: 'SHAM_CASH', child: Text('شام كاش'))
                          ],
                          onChanged: (v) =>
                              refresh(() => oldDebtCurrency = v ?? 'SYP')),
                      DropdownButtonFormField<bool>(
                          initialValue: owesUs,
                          decoration:
                              const InputDecoration(labelText: 'نوع الذمة'),
                          items: const [
                            DropdownMenuItem(
                                value: true, child: Text('عليه لنا')),
                            DropdownMenuItem(
                                value: false, child: Text('لنا عليه'))
                          ],
                          onChanged: (v) => refresh(() => owesUs = v ?? true)),
                    ]);
                case 'الوحدات':
                  fields.add(field(0, 'اسم الوحدة'));
                case 'المنتجات':
                  fields.addAll([
                    field(0, 'اسم المنتج'),
                    field(1, 'الكود (اختياري)'),
                    DropdownButtonFormField<String>(
                        initialValue: unit,
                        decoration: const InputDecoration(labelText: 'الوحدة'),
                        items: [
                          for (final u in units)
                            DropdownMenuItem(value: u, child: Text(u))
                        ],
                        onChanged: (v) => refresh(() => unit = v ?? unit)),
                    currencies(label: 'عملة التسعير'),
                    field(2, 'سعر التكلفة', number: true),
                    field(3, 'سعر البيع', number: true)
                  ]);
                  if (!productsApproved)
                    fields.add(field(4, 'الكمية الافتتاحية', number: true));
                  if (productsApproved)
                    fields.add(const Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                            'تم اعتماد المخزون؛ تبدأ كمية المنتج الجديد من صفر.')));
                case 'الموظفون':
                  fields.add(DropdownButtonFormField<bool>(
                      initialValue: employeeMovementMode,
                      decoration: const InputDecoration(labelText: 'العملية'),
                      items: const [
                        DropdownMenuItem(
                            value: false, child: Text('إضافة عامل')),
                        DropdownMenuItem(
                            value: true, child: Text('تسجيل حركة مالية'))
                      ],
                      onChanged: (v) =>
                          refresh(() => employeeMovementMode = v ?? false)));
                  if (employeeMovementMode) {
                    fields.addAll([
                      SearchableSelect(
                          label: 'العامل',
                          items: employeeOptions,
                          value: selectedEmployee,
                          onChanged: (v) =>
                              refresh(() => selectedEmployee = v)),
                      DropdownButtonFormField<String>(
                          initialValue: employeeKind,
                          decoration:
                              const InputDecoration(labelText: 'الحركة'),
                          items: const [
                            DropdownMenuItem(
                                value: 'سلفة', child: Text('إعطاء سلفة')),
                            DropdownMenuItem(
                                value: 'تسديد سلفة',
                                child: Text('قبض تسديد سلفة')),
                            DropdownMenuItem(
                                value: 'راتب', child: Text('دفع أجر'))
                          ],
                          onChanged: (v) =>
                              refresh(() => employeeKind = v ?? 'سلفة')),
                      currencies(),
                      field(1, 'المبلغ', number: true)
                    ]);
                  } else {
                    fields.addAll([
                      field(0, 'اسم العامل'),
                      field(1, 'المسمى الوظيفي'),
                      field(2, 'الأجر المتفق عليه', number: true),
                      currencies()
                    ]);
                  }
                case 'المصاريف':
                  fields.addAll([
                    field(0, 'البيان'),
                    field(1, 'التصنيف'),
                    currencies(),
                    field(2, 'المبلغ', number: true)
                  ]);
                case 'الإيرادات المتنوعة':
                  fields.addAll([
                    field(0, 'البيان'),
                    currencies(),
                    field(1, 'المبلغ', number: true)
                  ]);
                case 'فواتير البيع':
                case 'فواتير التوريد':
                  final isPurchase = title == 'فواتير التوريد';
                  fields.addAll([
                    SearchableSelect(
                        label: isPurchase ? 'المورد' : 'العميل',
                        items: personChoices,
                        value: selectedPerson,
                        onChanged: (v) => refresh(() => selectedPerson = v)),
                    currencies(),
                    SearchableSelect(
                        label: 'المنتج',
                        items: productOptions,
                        value: selectedProduct,
                        onChanged: (v) => refresh(() {
                              selectedProduct = v;
                              controllers[3].text = isPurchase
                                  ? (v?.cost ?? 0).toString()
                                  : (v?.price ?? 0).toString();
                              if (isPurchase) {
                                controllers[4].text = (v?.cost ?? 0).toString();
                                controllers[5].text =
                                    (v?.price ?? 0).toString();
                              }
                            })),
                    if (selectedProduct != null)
                      Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                              'الوحدة: ${selectedProduct!.unit ?? ''} • المتوفر: ${selectedProduct!.quantity ?? 0}')),
                    field(2, 'الكمية',
                        number: true, onChanged: (_) => refresh(() {})),
                    if (isPurchase) ...[
                      field(4, 'سعر التكلفة الجديد',
                          number: true, onChanged: (_) => refresh(() {})),
                      field(5, 'سعر البيع الجديد',
                          number: true, onChanged: (_) => refresh(() {})),
                    ] else
                      field(3, 'سعر البيع',
                          number: true, onChanged: (_) => refresh(() {})),
                    Card(
                        color: Theme.of(context).colorScheme.secondaryContainer,
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                                'إجمالي البند الحالي: ${(double.tryParse(controllers[2].text) ?? 0) * (double.tryParse(controllers[isPurchase ? 4 : 3].text) ?? 0)} $currency',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)))),
                    FilledButton.tonalIcon(
                        onPressed: () {
                          if (selectedProduct == null ||
                              (double.tryParse(controllers[2].text) ?? 0) <= 0)
                            return;
                          invoiceDraft.add(MemoryInvoiceLine(
                              productId: selectedProduct!.id,
                              quantity: double.parse(controllers[2].text),
                              price: double.parse(
                                  controllers[isPurchase ? 4 : 3].text),
                              newCostPrice: isPurchase
                                  ? double.tryParse(controllers[4].text)
                                  : null,
                              newSalePrice: isPurchase
                                  ? double.tryParse(controllers[5].text)
                                  : null));
                          selectedProduct = null;
                          controllers[2].clear();
                          controllers[3].clear();
                          controllers[4].clear();
                          controllers[5].clear();
                          refresh(() {});
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('إضافة بند')),
                    for (final (index, line) in invoiceDraft.indexed)
                      ListTile(
                          dense: true,
                          title: Text(
                              '${_optionName(productOptions, line.productId)} • ${line.quantity} × ${line.price}'),
                          trailing: IconButton(
                              onPressed: () =>
                                  refresh(() => invoiceDraft.removeAt(index)),
                              icon: const Icon(Icons.delete_outline))),
                    Text(
                        'إجمالي الفاتورة: ${invoiceDraft.fold<double>(0, (v, line) => v + line.quantity * line.price).toStringAsFixed(2)} $currency',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    SwitchListTile(
                        title: const Text('نقدي (إيقافه يجعلها آجل)'),
                        value: cashInvoice,
                        onChanged: (v) => refresh(() => cashInvoice = v)),
                    SwitchListTile(
                        title: const Text('فتح معاينة PDF بعد الحفظ'),
                        value: printAfterSave,
                        onChanged: (v) => refresh(() => printAfterSave = v)),
                  ]);
                case 'سندات القبض والدفع':
                  fields.addAll([
                    SearchableSelect(
                        label: 'الشخص',
                        items: personChoices,
                        value: selectedPerson,
                        onChanged: (v) => refresh(() => selectedPerson = v)),
                    DropdownButtonFormField<String>(
                        initialValue: voucherKind,
                        decoration:
                            const InputDecoration(labelText: 'نوع السند'),
                        items: const [
                          DropdownMenuItem(value: 'قبض', child: Text('قبض')),
                          DropdownMenuItem(value: 'دفع', child: Text('دفع'))
                        ],
                        onChanged: (v) =>
                            refresh(() => voucherKind = v ?? 'قبض')),
                    currencies(),
                    field(1, 'المبلغ الفعلي في الصندوق', number: true),
                    DropdownButtonFormField<String>(
                        initialValue: targetCurrency,
                        decoration:
                            const InputDecoration(labelText: 'عملة حساب الشخص'),
                        items: const [
                          DropdownMenuItem(
                              value: 'SYP', child: Text('ليرة سورية')),
                          DropdownMenuItem(
                              value: 'USD', child: Text('دولار أمريكي')),
                          DropdownMenuItem(
                              value: 'SHAM_CASH', child: Text('شام كاش'))
                        ],
                        onChanged: (v) =>
                            refresh(() => targetCurrency = v ?? 'USD')),
                    if (targetCurrency != currency)
                      field(2, 'سعر الصرف (وحدات الصندوق لكل وحدة حساب)',
                          number: true)
                  ]);
                case 'ملخص الدخل والأرباح':
                  fields.add(const Text('يعرض التقرير الحسابات حسب العملة.'));
                default:
                  fields.add(
                      const Text('هذه الشاشة تعرض الحركات المسجلة في القسم.'));
              }
              return AlertDialog(
                  title: Text('إضافة — $title'),
                  content: SizedBox(
                      width: 440,
                      child: SingleChildScrollView(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: fields))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('حفظ'))
                  ]);
            }));
    if (accepted == true) {
      String val(int i) => controllers[i].text.trim();
      double num(int i) => double.tryParse(val(i)) ?? 0;
      try {
        switch (title) {
          case 'الأشخاص':
            if (kIsWeb) {
              memory.addPerson(val(0),
                  kind: personKind,
                  phone: val(1),
                  debtCurrency: num(2) > 0 ? oldDebtCurrency : null,
                  debtAmount: num(2),
                  owesUs: owesUs);
            } else {
              await db!.addPersonWithOpeningDebt(
                  name: val(0),
                  kind: personKind,
                  phone: val(1),
                  debtCurrency: num(2) > 0 ? oldDebtCurrency : null,
                  debtAmount: num(2),
                  owesUs: owesUs);
            }
          case 'الوحدات':
            if (kIsWeb) {
              memory.addUnit(val(0));
            } else {
              await db!.addUnit(val(0));
            }
          case 'المنتجات':
            if (kIsWeb) {
              memory.addProduct(
                  name: val(0),
                  unit: unit,
                  currency: currency,
                  cost: num(2),
                  price: num(3),
                  openingQuantity: num(4));
            } else {
              final unitRow = await (db!.select(db.units)
                    ..where((u) => u.name.equals(unit)))
                  .getSingle();
              await db.addProduct(
                  name: val(0),
                  code: val(1),
                  unitId: unitRow.id,
                  currency: currency,
                  cost: num(2),
                  price: num(3),
                  openingQuantity: num(4));
            }
          case 'الموظفون':
            if (employeeMovementMode) {
              final id = selectedEmployee?.id;
              if (id == null) throw StateError('اختر العامل من القائمة');
              if (kIsWeb) {
                memory.employeeMovement(
                    employeeId: id,
                    kind: employeeKind,
                    amount: num(1),
                    currency: currency);
              } else {
                await db!.employeeTransaction(
                    employeeId: id,
                    kind: employeeKind,
                    amount: num(1),
                    currency: currency);
              }
            } else if (kIsWeb) {
              memory.addEmployee(val(0), currency,
                  jobTitle: val(1), agreedWage: num(2));
            } else {
              await db!.addEmployee(
                  name: val(0),
                  currency: currency,
                  jobTitle: val(1),
                  agreedWage: num(2));
            }
          case 'المصاريف':
            category = val(1).isEmpty ? 'المصاريف التشغيلية' : val(1);
            if (kIsWeb) {
              memory.addExpense(
                  category: category,
                  description: val(0),
                  currency: currency,
                  amount: num(2));
            } else {
              await db!.addExpense(
                  category: category,
                  description: val(0),
                  amount: num(2),
                  currency: currency);
            }
          case 'الإيرادات المتنوعة':
            if (kIsWeb) {
              memory.addRevenue(
                  description: val(0), currency: currency, amount: num(1));
            } else {
              await db!.addRevenue(
                  description: val(0), amount: num(1), currency: currency);
            }
          case 'فواتير البيع':
          case 'فواتير التوريد':
            final id = selectedPerson?.id;
            final kind = title == 'فواتير البيع' ? 'بيع' : 'توريد';
            if (id == null || invoiceDraft.isEmpty)
              throw StateError('اختر الشخص وأضف بنداً واحداً على الأقل');
            final serial = kIsWeb
                ? memory.invoice(
                    personId: id,
                    kind: kind,
                    currency: currency,
                    onCredit: !cashInvoice,
                    lines: invoiceDraft)
                : await db!.createInvoice(
                    kind: kind,
                    personId: id,
                    currency: currency,
                    cash: cashInvoice,
                    lines: [
                        for (final l in invoiceDraft)
                          InvoiceLineInput(
                              productId: l.productId,
                              quantity: l.quantity,
                              price: l.price,
                              newCostPrice: l.newCostPrice,
                              newSalePrice: l.newSalePrice)
                      ]);
            if (printAfterSave) {
              await _showInvoicePdf(serial);
            }
          case 'سندات القبض والدفع':
            final id = selectedPerson?.id;
            if (id == null) throw StateError('اختر الشخص من القائمة');
            final target = targetCurrency == currency ? null : targetCurrency;
            if (kIsWeb) {
              memory.voucher(
                  personId: id,
                  kind: voucherKind,
                  paidCurrency: currency,
                  amount: num(1),
                  targetCurrency: target,
                  exchangeRate: num(2));
            } else {
              await db!.createVoucher(
                  personId: id,
                  kind: voucherKind,
                  paidCurrency: currency,
                  amount: num(1),
                  accountCurrency: target ?? currency,
                  exchangeRate: target == null ? null : num(2));
            }
          default:
            break;
        }
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('تم الحفظ')));
        }
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e')));
      }
    }
    for (final c in controllers) {
      c.dispose();
    }
  }

  String _optionName(List<LookupOption> options, int id) => options
      .where((o) => o.id == id)
      .map((o) => o.label)
      .firstWhere((_) => true, orElse: () => 'منتج');

  Future<void> _centerSettingsDialog() async {
    final old = kIsWeb
        ? ref.read(memoryAccountingStoreProvider).centerSettings
        : await _centerAsMemory(
            await ref.read(databaseProvider)!.loadCenterSettings());
    final name = TextEditingController(text: old.name);
    final phoneOne = TextEditingController(text: old.phoneOne ?? '');
    final phoneTwo = TextEditingController(text: old.phoneTwo ?? '');
    final tax = TextEditingController(text: old.taxNumber ?? '');
    final services = TextEditingController(text: old.services ?? '');
    Uint8List? logo = old.logo;
    final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) => AlertDialog(
                  title: const Text('إعدادات المركز'),
                  content: SizedBox(
                      width: 520,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        if (logo != null)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Image.memory(logo!,
                                  height: 96, fit: BoxFit.contain)),
                        OutlinedButton.icon(
                            onPressed: () async {
                              final result = await FilePicker.platform
                                  .pickFiles(
                                      type: FileType.image,
                                      allowMultiple: false,
                                      withData: true);
                              final bytes = result?.files.single.bytes;
                              if (bytes != null && ctx.mounted)
                                refresh(() => logo = bytes);
                            },
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('اختيار شعار')),
                        for (final (controller, label) in [
                          (name, 'اسم المركز'),
                          (phoneOne, 'رقم الاتصال الأول'),
                          (phoneTwo, 'رقم الاتصال الثاني'),
                          (tax, 'الرقم الضريبي')
                        ])
                          Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: TextField(
                                  controller: controller,
                                  decoration: InputDecoration(
                                      labelText: label,
                                      border: const OutlineInputBorder()))),
                        Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: TextField(
                                controller: services,
                                minLines: 3,
                                maxLines: 6,
                                decoration: const InputDecoration(
                                    labelText: 'الخدمات التي يقدمها المركز',
                                    border: OutlineInputBorder()))),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حفظ'))
                  ],
                )));
    if (saved == true) {
      try {
        if (kIsWeb) {
          ref.read(memoryAccountingStoreProvider).centerSettings =
              CenterSettingsMemory(
                  name: name.text.trim(),
                  logo: logo,
                  phoneOne: phoneOne.text.trim(),
                  phoneTwo: phoneTwo.text.trim(),
                  taxNumber: tax.text.trim(),
                  services: services.text.trim());
        } else {
          await ref.read(databaseProvider)!.saveCenterSettings(
              CenterSettingsData(
                  name: name.text.trim(),
                  logo: logo,
                  phoneOne: phoneOne.text.trim(),
                  phoneTwo: phoneTwo.text.trim(),
                  taxNumber: tax.text.trim(),
                  services: services.text.trim()));
        }
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('تعذر حفظ الإعدادات: $e')));
      }
    }
    for (final c in [name, phoneOne, phoneTwo, tax, services]) {
      c.dispose();
    }
  }

  Future<CenterSettingsMemory> _centerAsMemory(CenterSettingsData s) async =>
      CenterSettingsMemory(
          name: s.name,
          logo: s.logo,
          phoneOne: s.phoneOne,
          phoneTwo: s.phoneTwo,
          taxNumber: s.taxNumber,
          services: s.services);

  String _currencyLabel(String currency) => switch (currency) {
        'SYP' => 'ليرة سورية',
        'USD' => 'دولار أمريكي',
        'SHAM_CASH' => 'شام كاش',
        _ => currency,
      };

  PdfCenterHeader _pdfCenterFromMemory(CenterSettingsMemory s) =>
      PdfCenterHeader(
          name: s.name,
          logo: s.logo,
          phoneOne: s.phoneOne,
          phoneTwo: s.phoneTwo,
          taxNumber: s.taxNumber,
          services: s.services);
  PdfCenterHeader _pdfCenterFromDb(CenterSettingsData s) => PdfCenterHeader(
      name: s.name,
      logo: s.logo,
      phoneOne: s.phoneOne,
      phoneTwo: s.phoneTwo,
      taxNumber: s.taxNumber,
      services: s.services);

  Future<void> _showInvoicePdf(int invoiceId) async {
    try {
      late int number;
      late String kind;
      late String person;
      late String currency;
      late String paymentType;
      late DateTime date;
      late List<PdfInvoiceLine> lines;
      late PdfCenterHeader center;
      if (kIsWeb) {
        final store = ref.read(memoryAccountingStoreProvider);
        final invoice = store.invoices.firstWhere((i) => i.id == invoiceId);
        final relatedPerson = store.people[invoice.personId];
        number = invoice.id;
        kind = invoice.kind == 'بيع' ? 'فاتورة بيع' : 'فاتورة توريد';
        person = relatedPerson?.name ?? 'شخص غير معروف';
        currency = invoice.currency;
        paymentType = invoice.paymentType;
        date = invoice.date;
        lines = [
          for (final line in invoice.lines)
            PdfInvoiceLine(
              name: store.products[line.productId]?.name ?? 'منتج غير معروف',
              unit: store.products[line.productId]?.unit ?? '',
              quantity: line.quantity,
              price: line.price,
            ),
        ];
        center = _pdfCenterFromMemory(store.centerSettings);
      } else {
        final db = ref.read(databaseProvider)!;
        final invoice = await (db.select(db.invoices)
              ..where((i) => i.id.equals(invoiceId)))
            .getSingle();
        final relatedPerson = await (db.select(db.persons)
              ..where((p) => p.id.equals(invoice.personId)))
            .getSingle();
        final invoiceLines = await (db.select(db.invoiceLines)
              ..where((l) => l.invoiceId.equals(invoiceId)))
            .get();
        final pdfLines = <PdfInvoiceLine>[];
        for (final line in invoiceLines) {
          final product = await (db.select(db.products)
                ..where((p) => p.id.equals(line.productId)))
              .getSingle();
          final unit = await (db.select(db.units)
                ..where((u) => u.id.equals(product.unitId)))
              .getSingle();
          pdfLines.add(PdfInvoiceLine(
              name: product.name,
              unit: unit.name,
              quantity: line.quantity,
              price: line.unitPrice));
        }
        number = invoice.id;
        kind = invoice.kind == 'بيع' ? 'فاتورة بيع' : 'فاتورة توريد';
        person = relatedPerson.name;
        currency = invoice.currency;
        paymentType = invoice.paymentType;
        date = invoice.createdAt;
        lines = pdfLines;
        center = _pdfCenterFromDb(await db.loadCenterSettings());
      }
      if (!mounted) return;
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (context) => Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(title: Text('$kind رقم $number')),
            body: PdfPreview(
              pdfFileName: 'invoice_$number.pdf',
              canChangePageFormat: false,
              canChangeOrientation: false,
              build: (_) => PdfService().invoice(
                number: number,
                kind: kind,
                person: person,
                date: date,
                currency: currency,
                paymentType: paymentType,
                cashBox: _currencyLabel(currency),
                center: center,
                lines: lines,
              ),
            ),
          ),
        ),
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر فتح معاينة الفاتورة: $error')));
    }
  }

  Future<void> _printPersonStatement() async {
    final memory = ref.read(memoryAccountingStoreProvider);
    final db = ref.read(databaseProvider);
    final options = kIsWeb
        ? [
            for (final p in memory.people.values)
              LookupOption(id: p.id, label: p.name, kind: p.kind)
          ]
        : [
            for (final p in await db!.select(db.persons).get())
              LookupOption(id: p.id, label: p.name, kind: p.kind)
          ];
    LookupOption? person;
    var currency = 'SYP';
    final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) => AlertDialog(
                  title: const Text('كشف حساب الشخص'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    SearchableSelect(
                        label: 'الشخص',
                        items: options,
                        value: person,
                        onChanged: (v) => refresh(() => person = v)),
                    DropdownButtonFormField<String>(
                        initialValue: currency,
                        decoration:
                            const InputDecoration(labelText: 'عملة الكشف'),
                        items: const [
                          DropdownMenuItem(
                              value: 'SYP', child: Text('ليرة سورية')),
                          DropdownMenuItem(
                              value: 'USD', child: Text('دولار أمريكي')),
                          DropdownMenuItem(
                              value: 'SHAM_CASH', child: Text('شام كاش'))
                        ],
                        onChanged: (v) => refresh(() => currency = v ?? 'SYP')),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('اختيار الفترة'))
                  ],
                )));
    if (accepted != true || person == null || !mounted) return;
    final now = DateTime.now();
    final from = await showDatePicker(
        context: context,
        initialDate: DateTime(now.year, now.month, 1),
        firstDate: DateTime(2000),
        lastDate: now);
    if (from == null || !mounted) return;
    final to = await showDatePicker(
        context: context, initialDate: now, firstDate: from, lastDate: now);
    if (to == null) return;
    final toEnd = DateTime(to.year, to.month, to.day, 23, 59, 59);
    late String phone;
    late List<PdfStatementLine> rows;
    late Map<String, PdfBalanceSummary> balances;
    late PdfCenterHeader center;
    late double openingBalance;
    if (kIsWeb) {
      final p = memory.people[person!.id]!;
      phone = p.phone ?? '';
      final allEntries = memory.peopleMovements
          .where((m) => m.personId == p.id && m.currency == currency)
          .toList();
      openingBalance = allEntries
          .where((m) => m.kind != 'دين قديم' && m.date.isBefore(from))
          .fold<double>(0, (sum, m) => sum + m.amount);
      final entries = allEntries
          .where((m) =>
              (m.kind == 'دين قديم' || !m.date.isBefore(from)) &&
              !m.date.isAfter(toEnd))
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      rows = [
        for (final m in entries)
          PdfStatementLine(
              date: m.date,
              description: _memoryStatementDescription(memory, m),
              amount: m.amount)
      ];
      balances = {
        for (final c in ['SYP', 'USD', 'SHAM_CASH'])
          c: _balanceSummary(p.balances[c] ?? 0)
      };
      center = _pdfCenterFromMemory(memory.centerSettings);
    } else {
      final statement = await db!.personStatement(
          personId: person!.id, currency: currency, from: from, to: toEnd);
      openingBalance = statement.openingBalance;
      phone = statement.phone ?? '';
      rows = [
        for (final m in statement.movements)
          PdfStatementLine(
              date: m.date,
              description: '${m.kind} • ${m.description}',
              amount: m.amount)
      ];
      balances = {
        'SYP': _balanceSummary(statement.balanceSyp),
        'USD': _balanceSummary(statement.balanceUsd),
        'SHAM_CASH': _balanceSummary(statement.balanceSham)
      };
      center = _pdfCenterFromDb(await db.loadCenterSettings());
    }
    final selectedPersonId = person!.id;
    final selectedPersonName = person!.label;
    final selectedPhone = phone;
    final selectedCurrency = _currencyLabel(currency);
    final selectedRows = rows;
    final selectedBalances = balances;
    final selectedCenter = center;
    if (!mounted) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: Text('كشف حساب — $selectedPersonName')),
          body: PdfPreview(
            pdfFileName: 'statement_$selectedPersonId.pdf',
            canChangePageFormat: false,
            canChangeOrientation: false,
            build: (_) => PdfService().statement(
              person: selectedPersonName,
              phone: selectedPhone,
              from: from,
              to: toEnd,
              currency: selectedCurrency,
              movements: selectedRows,
              openingBalance: openingBalance,
              balances: selectedBalances,
              center: selectedCenter,
            ),
          ),
        ),
      ),
    ));
  }

  String _memoryStatementDescription(
      MemoryAccountingStore store, MemoryPersonMovement movement) {
    var description = '${movement.kind} • ${movement.description ?? ''}';
    if (movement.kind == 'دين قديم')
      description =
          'ديون قديمة • ${movement.amount >= 0 ? 'عليه لنا' : 'لنا عليه'}';
    MemoryInvoice? invoice;
    for (final entry in store.invoices) {
      if (entry.id == movement.invoiceId) {
        invoice = entry;
        break;
      }
    }
    if (invoice != null) {
      final items = [
        for (final line in invoice.lines)
          '${_optionName([
                for (final p in store.products.values)
                  LookupOption(id: p.id, label: p.name)
              ], line.productId)} × ${line.quantity}'
      ];
      description = '${description}\n${items.join('، ')}';
    }
    return description;
  }

  PdfBalanceSummary _balanceSummary(double balance) => PdfBalanceSummary(
      owedToUs: balance > 0 ? balance : 0,
      owedByUs: balance < 0 ? -balance : 0);
}

class LookupOption {
  const LookupOption(
      {required this.id,
      required this.label,
      this.unit,
      this.cost,
      this.price,
      this.quantity,
      this.kind});
  final int id;
  final String label;
  final String? unit;
  final double? cost;
  final double? price;
  final double? quantity;
  final String? kind;
  LookupOption copyWith({String? unit}) => LookupOption(
      id: id,
      label: label,
      unit: unit ?? this.unit,
      cost: cost,
      price: price,
      quantity: quantity,
      kind: kind);
}

class SearchableSelect extends StatelessWidget {
  const SearchableSelect(
      {super.key,
      required this.label,
      required this.items,
      required this.value,
      required this.onChanged});
  final String label;
  final List<LookupOption> items;
  final LookupOption? value;
  final ValueChanged<LookupOption?> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Autocomplete<LookupOption>(
        initialValue: TextEditingValue(text: value?.label ?? ''),
        displayStringForOption: (o) => o.label,
        optionsBuilder: (value) {
          final query = value.text.trim().toLowerCase();
          return items.where(
              (o) => query.isEmpty || o.label.toLowerCase().contains(query));
        },
        onSelected: onChanged,
        fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) =>
            TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: (_) => onChanged(null),
          decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
              suffixIcon: const Icon(Icons.search)),
        ),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: Alignment.topRight,
          child: Material(
            elevation: 5,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 230, minWidth: 280),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final option in options)
                    ListTile(
                        title: Text(option.label),
                        subtitle: option.unit == null
                            ? null
                            : Text(
                                '${option.unit} • متوفر ${option.quantity ?? 0}'),
                        onTap: () => onSelected(option))
                ],
              ),
            ),
          ),
        ),
      ));
}
