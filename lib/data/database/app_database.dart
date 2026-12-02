import 'package:drift/drift.dart';
import 'connection.dart';

part 'app_database.g.dart';

class Persons extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get kind => text()();
  TextColumn get notes => text().nullable()();
  RealColumn get balanceSyp => real().withDefault(const Constant(0))();
  RealColumn get balanceUsd => real().withDefault(const Constant(0))();
  RealColumn get balanceShamCash => real().withDefault(const Constant(0))();
}

class PersonMovements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get personId => integer().references(Persons, #id)();
  IntColumn get invoiceId => integer().nullable().references(Invoices, #id)();
  TextColumn get kind => text()();
  TextColumn get currency => text()();
  TextColumn get description => text()();
  RealColumn get amount => real()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Units extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().unique()();
}

class Products extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get code => text().nullable()();
  IntColumn get unitId => integer().references(Units, #id)();
  TextColumn get currency => text()();
  RealColumn get costPrice => real()();
  RealColumn get salePrice => real()();
  RealColumn get quantity => real().withDefault(const Constant(0))();
}

class Invoices extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text()();
  IntColumn get personId => integer().references(Persons, #id)();
  TextColumn get currency => text()();
  TextColumn get paymentType => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  RealColumn get total => real()();
}

class InvoiceLines extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get invoiceId => integer().references(Invoices, #id)();
  IntColumn get productId => integer().references(Products, #id)();
  RealColumn get quantity => real()();
  RealColumn get unitPrice => real()();
  RealColumn get costPrice => real()();
}

class CashMovements extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text()();
  TextColumn get description => text()();
  TextColumn get currency => text()();
  RealColumn get amount => real()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Vouchers extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get personId => integer().references(Persons, #id)();
  TextColumn get kind => text()();
  TextColumn get currency => text()();
  RealColumn get amount => real()();
  RealColumn get exchangeRate => real().nullable()();
  TextColumn get accountCurrency => text().withDefault(const Constant('SYP'))();
  RealColumn get accountAmount => real().withDefault(const Constant(0))();
  TextColumn get description => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Employees extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get jobTitle => text().nullable()();
  TextColumn get phone => text().nullable()();
  RealColumn get agreedWage => real().withDefault(const Constant(0))();
  TextColumn get currency => text()();
}

class EmployeeTransactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get employeeId => integer().references(Employees, #id)();
  TextColumn get kind => text()();
  RealColumn get amount => real()();
  TextColumn get currency => text()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class ExpenseCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().unique()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
}

class Expenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get categoryId => integer().references(ExpenseCategories, #id)();
  TextColumn get description => text()();
  RealColumn get amount => real()();
  TextColumn get currency => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class OtherRevenues extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get description => text()();
  RealColumn get amount => real()();
  TextColumn get currency => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

class CenterSettings extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  TextColumn get name => text().withDefault(const Constant('مركز إليون'))();
  BlobColumn get logo => blob().nullable()();
  TextColumn get phoneOne => text().nullable()();
  TextColumn get phoneTwo => text().nullable()();
  TextColumn get taxNumber => text().nullable()();
  TextColumn get services => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [
  Persons,
  PersonMovements,
  Units,
  Products,
  Invoices,
  InvoiceLines,
  CashMovements,
  Vouchers,
  Employees,
  EmployeeTransactions,
  ExpenseCategories,
  Expenses,
  OtherRevenues,
  AppSettings,
  CenterSettings
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openConnection());
  @override
  int get schemaVersion => 3;

  Future<bool> get peopleApproved async =>
      await _setting('peopleApproved') == 'true';
  Future<bool> get productsApproved async =>
      await _setting('productsApproved') == 'true';
  Future<String?> _setting(String key) async =>
      (await (select(appSettings)..where((s) => s.key.equals(key)))
              .getSingleOrNull())
          ?.value;
  Future<void> _saveSetting(String key, String value) =>
      into(appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: key, value: value));

  Future<void> approvePeople(
          {required double cashSyp,
          required double cashUsd,
          required double cashSham}) async =>
      transaction(() async {
        if (await peopleApproved)
          throw StateError('تم اعتماد الأشخاص والصناديق مسبقاً');
        for (final (currency, amount) in [
          ('SYP', cashSyp),
          ('USD', cashUsd),
          ('SHAM_CASH', cashSham)
        ]) {
          await into(cashMovements).insert(CashMovementsCompanion.insert(
              kind: 'رصيد افتتاحي',
              description: 'اعتماد الصندوق',
              currency: currency,
              amount: amount));
        }
        await _saveSetting('peopleApproved', 'true');
        final approvedAt = DateTime.now();
        await (update(personMovements)..where((m) => m.kind.equals('دين قديم')))
            .write(PersonMovementsCompanion(createdAt: Value(approvedAt)));
        await _saveSetting('peopleApprovedAt', approvedAt.toIso8601String());
      });

  Future<void> approveProducts() async => transaction(() async {
        if (await productsApproved)
          throw StateError('تم اعتماد المنتجات مسبقاً');
        await _saveSetting('productsApproved', 'true');
        await _saveSetting(
            'productsApprovedAt', DateTime.now().toIso8601String());
      });

  Future<int> addPersonWithOpeningDebt(
          {required String name,
          required String kind,
          String? phone,
          String? address,
          String? notes,
          String? debtCurrency,
          double debtAmount = 0,
          bool owesUs = true}) async =>
      transaction(() async {
        if (debtAmount > 0 && await peopleApproved)
          throw StateError('أُقفل تسجيل الذمم القديمة بعد الاعتماد');
        final id = await into(persons).insert(PersonsCompanion.insert(
            name: name,
            kind: kind,
            phone: Value(phone),
            address: Value(address),
            notes: Value(notes)));
        if (debtAmount > 0 && debtCurrency != null)
          await _addOpeningDebt(id, debtCurrency, debtAmount, owesUs);
        return id;
      });

  Future<void> addOpeningDebt(int personId, String currency, double amount,
          {required bool owesUs}) async =>
      transaction(() async {
        if (await peopleApproved)
          throw StateError('أُقفل تسجيل الذمم القديمة بعد الاعتماد');
        if (amount <= 0) throw ArgumentError('أدخل مبلغاً أكبر من صفر');
        await _addOpeningDebt(personId, currency, amount, owesUs);
      });

  Future<void> _addOpeningDebt(
      int personId, String currency, double amount, bool owesUs) async {
    final signed = owesUs ? amount : -amount;
    final person = await (select(persons)..where((p) => p.id.equals(personId)))
        .getSingle();
    await (update(persons)..where((p) => p.id.equals(personId))).write(
        _personBalanceCompanion(
            currency, _personBalance(person, currency) + signed));
    final approvedAt = await _setting('peopleApprovedAt');
    await into(personMovements).insert(PersonMovementsCompanion.insert(
        personId: personId,
        kind: 'دين قديم',
        currency: currency,
        description: owesUs ? 'دين قديم — عليه لنا' : 'دين قديم — لنا عليه',
        amount: signed,
        createdAt:
            Value(DateTime.tryParse(approvedAt ?? '') ?? DateTime.now())));
  }

  double _personBalance(Person person, String currency) => switch (currency) {
        'SYP' => person.balanceSyp,
        'USD' => person.balanceUsd,
        'SHAM_CASH' => person.balanceShamCash,
        _ => throw ArgumentError('عملة غير معروفة: $currency'),
      };

  PersonsCompanion _personBalanceCompanion(String currency, double value) =>
      switch (currency) {
        'SYP' => PersonsCompanion(balanceSyp: Value(value)),
        'USD' => PersonsCompanion(balanceUsd: Value(value)),
        'SHAM_CASH' => PersonsCompanion(balanceShamCash: Value(value)),
        _ => throw ArgumentError('عملة غير معروفة: $currency'),
      };

  Future<CenterSettingsData> loadCenterSettings() async {
    final row = await (select(centerSettings)..where((s) => s.id.equals(1)))
        .getSingleOrNull();
    return CenterSettingsData(
        name: row?.name ?? 'مركز إليون',
        logo: row?.logo,
        phoneOne: row?.phoneOne,
        phoneTwo: row?.phoneTwo,
        taxNumber: row?.taxNumber,
        services: row?.services);
  }

  Future<void> saveCenterSettings(CenterSettingsData data) async {
    await into(centerSettings).insertOnConflictUpdate(
        CenterSettingsCompanion.insert(
            id: const Value(1),
            name: Value(data.name),
            logo: Value(data.logo),
            phoneOne: Value(data.phoneOne),
            phoneTwo: Value(data.phoneTwo),
            taxNumber: Value(data.taxNumber),
            services: Value(data.services)));
  }

  Future<int> addProduct(
      {required String name,
      required String currency,
      required double cost,
      required double price,
      required double openingQuantity,
      required int unitId,
      String? code}) async {
    return transaction(() async {
      final approved = await productsApproved;
      if (openingQuantity < 0)
        throw ArgumentError('الكمية الافتتاحية لا يمكن أن تكون سالبة');
      return into(products).insert(ProductsCompanion.insert(
          name: name,
          currency: currency,
          costPrice: cost,
          salePrice: price,
          quantity: Value(approved ? 0 : openingQuantity),
          unitId: unitId,
          code: Value(code)));
    });
  }

  Future<int> addPerson(
          {required String name,
          required String kind,
          String? phone,
          String? address,
          String? notes}) =>
      into(persons).insert(PersonsCompanion.insert(
          name: name,
          kind: kind,
          phone: Value(phone),
          address: Value(address),
          notes: Value(notes)));

  Future<int> addUnit(String name) =>
      into(units).insert(UnitsCompanion.insert(name: name));

  Future<int> addEmployee(
          {required String name,
          required String currency,
          String? jobTitle,
          String? phone,
          double agreedWage = 0}) =>
      into(employees).insert(EmployeesCompanion.insert(
          name: name,
          currency: currency,
          jobTitle: Value(jobTitle),
          phone: Value(phone),
          agreedWage: Value(agreedWage)));

  Future<void> editProduct(
          {required int id,
          required String name,
          required String currency,
          required double cost,
          required double price,
          required int unitId,
          String? code}) =>
      (update(products)..where((t) => t.id.equals(id))).write(ProductsCompanion(
          name: Value(name),
          currency: Value(currency),
          costPrice: Value(cost),
          salePrice: Value(price),
          unitId: Value(unitId),
          code: Value(code)));

  Future<int> createInvoice(
      {required String kind,
      required int personId,
      required String currency,
      required bool cash,
      required List<InvoiceLineInput> lines}) async {
    if (lines.isEmpty) throw ArgumentError('أضف صنفاً واحداً على الأقل');
    return transaction(() async {
      var total = 0.0;
      final snapshots = <(Product, InvoiceLineInput)>[];
      final quantities = <int, double>{};
      for (final line in lines) {
        final product = await (select(products)
              ..where((p) => p.id.equals(line.productId)))
            .getSingle();
        if (line.quantity <= 0 || line.price < 0)
          throw ArgumentError('تحقق من الكمية والسعر');
        if (kind == 'توريد' &&
            ((line.newCostPrice ?? line.price) < 0 ||
                (line.newSalePrice ?? product.salePrice) < 0))
          throw ArgumentError('سعر التوريد لا يمكن أن يكون سالباً');
        snapshots.add((product, line));
        quantities.update(product.id, (v) => v + line.quantity,
            ifAbsent: () => line.quantity);
        total += line.quantity * line.price;
      }
      if (kind == 'بيع')
        for (final entry in quantities.entries) {
          final product = snapshots.firstWhere((s) => s.$1.id == entry.key).$1;
          if (product.quantity < entry.value)
            throw StateError('الكمية غير كافية للصنف ${product.name}');
        }
      final id = await into(invoices).insert(InvoicesCompanion.insert(
          kind: kind,
          personId: personId,
          currency: currency,
          paymentType: cash ? 'نقدي' : 'آجل',
          total: total));
      for (final (product, line) in snapshots) {
        await into(invoiceLines).insert(InvoiceLinesCompanion.insert(
            invoiceId: id,
            productId: product.id,
            quantity: line.quantity,
            unitPrice: line.price,
            costPrice: kind == 'بيع'
                ? product.costPrice
                : (line.newCostPrice ?? line.price)));
      }
      for (final entry in quantities.entries) {
        final product = snapshots.firstWhere((s) => s.$1.id == entry.key).$1;
        final delta = kind == 'بيع' ? -entry.value : entry.value;
        final lastLine = lines.lastWhere((l) => l.productId == product.id);
        if (kind == 'توريد') {
          await (update(products)..where((p) => p.id.equals(product.id))).write(
              ProductsCompanion(
                  quantity: Value(product.quantity + delta),
                  costPrice: Value(lastLine.newCostPrice ?? lastLine.price),
                  salePrice:
                      Value(lastLine.newSalePrice ?? product.salePrice)));
        } else {
          await (update(products)..where((p) => p.id.equals(product.id))).write(
              ProductsCompanion(quantity: Value(product.quantity + delta)));
        }
      }
      if (cash) {
        final signed = kind == 'بيع' ? total : -total;
        await into(cashMovements).insert(CashMovementsCompanion.insert(
            kind: kind == 'بيع' ? 'بيع نقدي' : 'توريد نقدي',
            description: 'فاتورة رقم $id',
            currency: currency,
            amount: signed));
      } else {
        final person = await (select(persons)
              ..where((p) => p.id.equals(personId)))
            .getSingle();
        final delta = kind == 'بيع' ? total : -total;
        await (update(persons)..where((p) => p.id.equals(personId))).write(
            _personBalanceCompanion(
                currency, _personBalance(person, currency) + delta));
      }
      final ledgerAmount = cash ? 0.0 : (kind == 'بيع' ? total : -total);
      await into(personMovements).insert(PersonMovementsCompanion.insert(
          personId: personId,
          invoiceId: Value(id),
          kind: 'فاتورة $kind',
          currency: currency,
          description: 'فاتورة رقم $id${cash ? ' — نقدي' : ' — آجل'}',
          amount: ledgerAmount));
      return id;
    });
  }

  Future<void> createVoucher(
      {required int personId,
      required String kind,
      required String paidCurrency,
      required double amount,
      double? exchangeRate,
      String? accountCurrency,
      String? description}) async {
    final targetCurrency = accountCurrency ?? paidCurrency;
    final converted = targetCurrency != paidCurrency;
    if (amount <= 0 ||
        (converted && (exchangeRate == null || exchangeRate <= 0)))
      throw ArgumentError('تحقق من المبلغ وسعر الصرف');
    await transaction(() async {
      final person = await (select(persons)
            ..where((p) => p.id.equals(personId)))
          .getSingle();
      final personCurrency = targetCurrency;
      final personAmount = converted ? amount / exchangeRate! : amount;
      final delta = kind == 'قبض' ? -personAmount : personAmount;
      await into(vouchers).insert(VouchersCompanion.insert(
          personId: personId,
          kind: kind,
          currency: paidCurrency,
          amount: amount,
          exchangeRate: Value(exchangeRate),
          accountCurrency: Value(targetCurrency),
          accountAmount: Value(personAmount),
          description: Value(description)));
      await (update(persons)..where((p) => p.id.equals(personId))).write(
          _personBalanceCompanion(
              personCurrency, _personBalance(person, personCurrency) + delta));
      final accountAmount = kind == 'قبض' ? -personAmount : personAmount;
      await into(personMovements).insert(PersonMovementsCompanion.insert(
          personId: personId,
          kind: 'سند $kind',
          currency: personCurrency,
          description:
              '${description ?? 'سند $kind'}${converted ? ' — سعر الصرف $exchangeRate' : ''}',
          amount: accountAmount));
      await into(cashMovements).insert(CashMovementsCompanion.insert(
          kind: kind == 'قبض' ? 'سند قبض' : 'سند دفع',
          description:
              '${description ?? ''}${converted ? ' (إلى $targetCurrency، سعر الصرف $exchangeRate)' : ''}',
          currency: paidCurrency,
          amount: kind == 'قبض' ? amount : -amount));
    });
  }

  Future<void> employeeTransaction(
      {required int employeeId,
      required String kind,
      required double amount,
      required String currency,
      String? description}) async {
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    await transaction(() async {
      final employee = await (select(employees)
            ..where((e) => e.id.equals(employeeId)))
          .getSingle();
      if (kind == 'تسديد سلفة') {
        final prior = await (select(employeeTransactions)
              ..where((t) =>
                  t.employeeId.equals(employeeId) &
                  t.currency.equals(currency)))
            .get();
        final balance = prior.fold<double>(
            0,
            (v, t) =>
                v +
                (t.kind == 'سلفة'
                    ? t.amount
                    : t.kind == 'تسديد سلفة'
                        ? -t.amount
                        : 0));
        if (amount > balance)
          throw StateError('المبلغ يتجاوز رصيد السلفة المتبقي');
      }
      await into(employeeTransactions).insert(
          EmployeeTransactionsCompanion.insert(
              employeeId: employeeId,
              kind: kind,
              amount: amount,
              currency: currency,
              description: Value(description)));
      final isCashIn = kind == 'تسديد سلفة';
      await into(cashMovements).insert(CashMovementsCompanion.insert(
          kind: kind,
          description: 'العامل: ${employee.name}',
          currency: currency,
          amount: isCashIn ? amount : -amount));
      if (kind == 'راتب') {
        final category = await (select(expenseCategories)
              ..where((c) => c.isDefault.equals(true)))
            .getSingle();
        await into(expenses).insert(ExpensesCompanion.insert(
            categoryId: category.id,
            description: 'أجر العامل: ${employee.name}',
            amount: amount,
            currency: currency));
      }
    });
  }

  Future<void> addExpense(
          {required String category,
          required String description,
          required double amount,
          required String currency}) async =>
      transaction(() async {
        if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
        var row = await (select(expenseCategories)
              ..where((c) => c.name.equals(category)))
            .getSingleOrNull();
        row ??= await into(expenseCategories)
            .insertReturning(ExpenseCategoriesCompanion.insert(name: category));
        await into(expenses).insert(ExpensesCompanion.insert(
            categoryId: row.id,
            description: description,
            amount: amount,
            currency: currency));
        await into(cashMovements).insert(CashMovementsCompanion.insert(
            kind: 'مصروف',
            description: description,
            currency: currency,
            amount: -amount));
      });

  Future<void> addRevenue(
          {required String description,
          required double amount,
          required String currency}) async =>
      transaction(() async {
        if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
        await into(otherRevenues).insert(OtherRevenuesCompanion.insert(
            description: description, amount: amount, currency: currency));
        await into(cashMovements).insert(CashMovementsCompanion.insert(
            kind: 'إيراد متنوع',
            description: description,
            currency: currency,
            amount: amount));
      });

  Future<double> cashBalance(String currency) async {
    final moves = await (select(cashMovements)
          ..where((m) => m.currency.equals(currency)))
        .get();
    return moves.fold<double>(0, (sum, move) => sum + move.amount);
  }

  Future<PersonStatementData> personStatement(
      {required int personId,
      String? currency,
      DateTime? from,
      DateTime? to}) async {
    final person = await (select(persons)..where((p) => p.id.equals(personId)))
        .getSingle();
    final all = await (select(personMovements)
          ..where((m) => m.personId.equals(personId)))
        .get();
    final openingBalance = currency == null || from == null
        ? 0.0
        : all
            .where((m) =>
                m.currency == currency &&
                m.kind != 'دين قديم' &&
                m.createdAt.isBefore(from))
            .fold<double>(0, (sum, movement) => sum + movement.amount);
    final movements = <PersonLedgerEntry>[];
    for (final m in all.where((m) =>
        (currency == null || m.currency == currency) &&
        (m.kind == 'دين قديم' || from == null || !m.createdAt.isBefore(from)) &&
        (to == null || !m.createdAt.isAfter(to)))) {
      var details = m.description;
      if (m.invoiceId != null) {
        final lines = await (select(invoiceLines)
              ..where((l) => l.invoiceId.equals(m.invoiceId!)))
            .get();
        final parts = <String>[];
        for (final line in lines) {
          final product = await (select(products)
                ..where((p) => p.id.equals(line.productId)))
              .getSingle();
          final unit = await (select(units)
                ..where((u) => u.id.equals(product.unitId)))
              .getSingle();
          parts.add(
              '${product.name}: ${line.quantity} ${unit.name} × ${line.unitPrice}');
        }
        details = '${m.description}\n${parts.join('، ')}';
      }
      movements.add(PersonLedgerEntry(
          date: m.createdAt,
          kind: m.kind,
          currency: m.currency,
          description: details,
          amount: m.amount));
    }
    movements.sort((a, b) => a.date.compareTo(b.date));
    return PersonStatementData(
        id: person.id,
        name: person.name,
        phone: person.phone,
        balanceSyp: person.balanceSyp,
        balanceUsd: person.balanceUsd,
        balanceSham: person.balanceShamCash,
        openingBalance: openingBalance,
        movements: movements);
  }

  Future<DatabaseProfitSummary> profitSummary(
      {required String currency, DateTime? from, DateTime? to}) async {
    bool inPeriod(DateTime date) =>
        (from == null || !date.isBefore(from)) &&
        (to == null || !date.isAfter(to));
    final sales = await (select(invoices)
          ..where((i) => i.currency.equals(currency) & i.kind.equals('بيع')))
        .get();
    final periodSales = sales.where((i) => inPeriod(i.createdAt)).toList();
    final revenue =
        periodSales.fold<double>(0, (sum, invoice) => sum + invoice.total);
    var cogs = 0.0;
    for (final invoice in periodSales) {
      final lines = await (select(invoiceLines)
            ..where((l) => l.invoiceId.equals(invoice.id)))
          .get();
      cogs += lines.fold<double>(
          0, (sum, line) => sum + line.quantity * line.costPrice);
    }
    final categories = {
      for (final c in await select(expenseCategories).get()) c.id: c.name
    };
    final expenseRows = (await select(expenses).get())
        .where((e) => e.currency == currency && inPeriod(e.createdAt));
    var operational = 0.0;
    var other = 0.0;
    for (final expense in expenseRows) {
      if (categories[expense.categoryId] == 'المصاريف التشغيلية') {
        operational += expense.amount;
      } else {
        other += expense.amount;
      }
    }
    final extra = (await select(otherRevenues).get())
        .where((r) => r.currency == currency && inPeriod(r.createdAt))
        .fold<double>(0, (sum, r) => sum + r.amount);
    return DatabaseProfitSummary(
        sales: revenue,
        cogs: cogs,
        grossProfit: revenue - cogs,
        operationalExpenses: operational,
        otherExpenses: other,
        otherRevenue: extra,
        netProfit: revenue - cogs + extra - operational - other);
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await batch((b) => b.insertAll(units, [
                for (final name in [
                  'متر',
                  'متر مربع',
                  'قطعة',
                  'كغ',
                  'لتر',
                  'طن',
                  'علبة'
                ])
                  UnitsCompanion.insert(name: name)
              ]));
          await into(expenseCategories).insert(
              ExpenseCategoriesCompanion.insert(
                  name: 'المصاريف التشغيلية', isDefault: const Value(true)));
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(persons, persons.balanceShamCash);
            await m.createTable(personMovements);
            await m.createTable(appSettings);
            await m.createTable(centerSettings);
          }
          if (from < 3) {
            await m.addColumn(vouchers, vouchers.accountCurrency);
            await m.addColumn(vouchers, vouchers.accountAmount);
          }
        },
      );
}

class InvoiceLineInput {
  const InvoiceLineInput(
      {required this.productId,
      required this.quantity,
      required this.price,
      this.newCostPrice,
      this.newSalePrice});
  final int productId;
  final double quantity;
  final double price;
  final double? newCostPrice;
  final double? newSalePrice;
}

class DatabaseProfitSummary {
  const DatabaseProfitSummary(
      {required this.sales,
      required this.cogs,
      required this.grossProfit,
      required this.operationalExpenses,
      required this.otherExpenses,
      required this.otherRevenue,
      required this.netProfit});
  final double sales,
      cogs,
      grossProfit,
      operationalExpenses,
      otherExpenses,
      otherRevenue,
      netProfit;
}

class CenterSettingsData {
  const CenterSettingsData(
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

class PersonStatementData {
  const PersonStatementData(
      {required this.id,
      required this.name,
      this.phone,
      required this.balanceSyp,
      required this.balanceUsd,
      required this.balanceSham,
      this.openingBalance = 0,
      required this.movements});
  final int id;
  final String name;
  final String? phone;
  final double balanceSyp, balanceUsd, balanceSham;
  final double openingBalance;
  final List<PersonLedgerEntry> movements;
}

class PersonLedgerEntry {
  const PersonLedgerEntry(
      {required this.date,
      required this.kind,
      required this.currency,
      required this.description,
      required this.amount});
  final DateTime date;
  final String kind, currency, description;
  final double amount;
}
