import 'dart:typed_data';

/// Session-only accounting store used by Chrome preview. It deliberately
/// contains no browser persistence API; its contents disappear with the app.
class MemoryAccountingStore {
  final people = <int, MemoryPerson>{};
  final products = <int, MemoryProduct>{};
  final employees = <int, MemoryEmployee>{};
  final invoices = <MemoryInvoice>[];
  final expenses = <MemoryExpense>[];
  final revenues = <MemoryMoneyMovement>[];
  final cash = <MemoryMoneyMovement>[];
  final units = <String>{'متر', 'متر مربع', 'قطعة', 'كغ', 'لتر', 'طن', 'علبة'};
  bool peopleApproved = false;
  bool productsApproved = false;
  DateTime? peopleApprovedAt;
  double openingDebt(int personId, String currency) => peopleMovements
      .where((m) =>
          m.personId == personId &&
          m.kind == 'دين قديم' &&
          m.currency == currency)
      .fold(0, (v, m) => v + m.amount);
  final peopleMovements = <MemoryPersonMovement>[];
  CenterSettingsMemory centerSettings = const CenterSettingsMemory();
  int _nextId = 1;

  int addPerson(String name,
      {String kind = 'كلاهما',
      String? phone,
      String? debtCurrency,
      double debtAmount = 0,
      bool owesUs = true}) {
    if (debtAmount > 0 && peopleApproved)
      throw StateError('أُقفل تسجيل الذمم القديمة بعد الاعتماد');
    final id = _nextId++;
    people[id] = MemoryPerson(id: id, name: name, kind: kind, phone: phone);
    if (debtAmount > 0 && debtCurrency != null)
      addOpeningDebt(id, debtCurrency, debtAmount, owesUs: owesUs);
    return id;
  }

  void addOpeningDebt(int personId, String currency, double amount,
      {required bool owesUs}) {
    if (peopleApproved)
      throw StateError('أُقفل تسجيل الذمم القديمة بعد الاعتماد');
    if (amount <= 0) throw ArgumentError('أدخل مبلغاً أكبر من صفر');
    final signed = owesUs ? amount : -amount;
    people[personId]!.balances[currency] =
        (people[personId]!.balances[currency] ?? 0) + signed;
    peopleMovements.add(MemoryPersonMovement(
        personId: personId,
        kind: 'دين قديم',
        currency: currency,
        amount: signed,
        date: DateTime.now()));
  }

  void approvePeople(
      {required double cashSyp,
      required double cashUsd,
      required double cashSham}) {
    if (peopleApproved) throw StateError('تم اعتماد الأشخاص والصناديق مسبقاً');
    peopleApprovedAt = DateTime.now();
    for (final m in peopleMovements.where((m) => m.kind == 'دين قديم')) {
      m.date = peopleApprovedAt!;
    }
    for (final (currency, amount) in [
      ('SYP', cashSyp),
      ('USD', cashUsd),
      ('SHAM_CASH', cashSham)
    ]) {
      cash.add(MemoryMoneyMovement(
          kind: 'رصيد افتتاحي',
          currency: currency,
          amount: amount,
          date: peopleApprovedAt!,
          description: 'اعتماد الصندوق'));
    }
    peopleApproved = true;
  }

  void approveProducts() {
    if (productsApproved) throw StateError('تم اعتماد المنتجات مسبقاً');
    productsApproved = true;
  }

  void addUnit(String name) => units.add(name);

  int addProduct(
      {required String name,
      required String unit,
      required String currency,
      required double cost,
      required double price,
      required double openingQuantity}) {
    if (openingQuantity < 0)
      throw ArgumentError('الكمية الافتتاحية لا يمكن أن تكون سالبة');
    final id = _nextId++;
    products[id] = MemoryProduct(
        id: id,
        name: name,
        unit: unit,
        currency: currency,
        cost: cost,
        price: price,
        quantity: productsApproved ? 0 : openingQuantity);
    return id;
  }

  void editProduct(int id,
      {required String name,
      required String unit,
      required String currency,
      required double cost,
      required double price}) {
    final p = products[id]!;
    // Quantity is intentionally absent from this API after opening approval.
    products[id] = p.copyWith(
        name: name, unit: unit, currency: currency, cost: cost, price: price);
  }

  double cashBalance(String currency) =>
      cash.where((m) => m.currency == currency).fold(0, (v, m) => v + m.amount);
  double personBalance(int id, String currency) =>
      people[id]!.balances[currency] ?? 0;
  double employeeAdvanceBalance(int id, String currency) =>
      employees[id]!.advanceBalances[currency] ?? 0;

  int invoice(
      {required int personId,
      required String kind,
      required String currency,
      required bool onCredit,
      required List<MemoryInvoiceLine> lines}) {
    if (lines.isEmpty) throw ArgumentError('أضف صنفاً واحداً على الأقل');
    if (!people.containsKey(personId)) throw StateError('اختر شخصاً موجوداً');
    var total = 0.0;
    final quantities = <int, double>{};
    for (final l in lines) {
      final p = products[l.productId];
      if (p == null || l.quantity <= 0)
        throw ArgumentError('تحقق من الصنف والكمية');
      if (l.price < 0 ||
          (kind == 'توريد' &&
              ((l.newCostPrice ?? l.price) < 0 ||
                  (l.newSalePrice ?? p.price) < 0)))
        throw ArgumentError('السعر لا يمكن أن يكون سالباً');
      quantities.update(l.productId, (v) => v + l.quantity,
          ifAbsent: () => l.quantity);
      total += l.quantity * l.price;
    }
    if (kind == 'بيع')
      for (final entry in quantities.entries) {
        final p = products[entry.key]!;
        if (p.quantity < entry.value)
          throw StateError('المخزون غير كافٍ للصنف ${p.name}');
      }
    // All validations run before any state changes, matching an atomic DB transaction.
    for (final l in lines) {
      final p = products[l.productId]!;
      products[l.productId] = p.copyWith(
          quantity: p.quantity + (kind == 'بيع' ? -l.quantity : l.quantity),
          cost: kind == 'توريد' ? (l.newCostPrice ?? l.price) : p.cost,
          price: kind == 'توريد' ? (l.newSalePrice ?? p.price) : p.price);
    }
    final invoiceId = _nextId++;
    invoices.add(MemoryInvoice(
        id: invoiceId,
        personId: personId,
        kind: kind,
        currency: currency,
        paymentType: onCredit ? 'آجل' : 'نقدي',
        total: total,
        date: DateTime.now(),
        lines: [
          for (final l in lines)
            l.copyWith(
                costPrice: kind == 'بيع'
                    ? products[l.productId]!.cost
                    : (l.newCostPrice ?? l.price))
        ]));
    if (onCredit) {
      final person = people[personId]!;
      final balanceChange = kind == 'بيع' ? total : -total;
      person.balances[currency] =
          (person.balances[currency] ?? 0) + balanceChange;
    } else {
      cash.add(MemoryMoneyMovement(
          kind: '$kind نقدي',
          currency: currency,
          amount: kind == 'بيع' ? total : -total,
          date: DateTime.now(),
          description: 'فاتورة'));
    }
    peopleMovements.add(MemoryPersonMovement(
        personId: personId,
        kind: 'فاتورة $kind',
        currency: currency,
        amount: onCredit ? (kind == 'بيع' ? total : -total) : 0,
        date: DateTime.now(),
        invoiceId: invoiceId,
        description:
            'فاتورة رقم $invoiceId${onCredit ? ' — آجل' : ' — نقدي'}'));
    return invoiceId;
  }

  void voucher(
      {required int personId,
      required String kind,
      required String paidCurrency,
      required double amount,
      String? targetCurrency,
      double? exchangeRate,
      String? description}) {
    if (amount <= 0 ||
        (targetCurrency != null && (exchangeRate == null || exchangeRate <= 0)))
      throw ArgumentError('تحقق من المبلغ وسعر الصرف');
    final person = people[personId]!;
    final accountCurrency = targetCurrency ?? paidCurrency;
    final accountAmount =
        targetCurrency == null ? amount : amount / exchangeRate!;
    person.balances[accountCurrency] = (person.balances[accountCurrency] ?? 0) +
        (kind == 'قبض' ? -accountAmount : accountAmount);
    peopleMovements.add(MemoryPersonMovement(
        personId: personId,
        kind: 'سند $kind',
        currency: accountCurrency,
        amount: kind == 'قبض' ? -accountAmount : accountAmount,
        date: DateTime.now(),
        description:
            '${description ?? 'سند $kind'}${targetCurrency == null ? '' : ' — سعر الصرف $exchangeRate'}'));
    cash.add(MemoryMoneyMovement(
        kind: 'سند $kind',
        currency: paidCurrency,
        amount: kind == 'قبض' ? amount : -amount,
        date: DateTime.now(),
        description:
            '${description ?? ''}${targetCurrency == null ? '' : ' — سعر الصرف $exchangeRate'}'));
  }

  int addEmployee(String name, String currency,
      {String? jobTitle, String? phone, double agreedWage = 0}) {
    final id = _nextId++;
    employees[id] = MemoryEmployee(
        id: id,
        name: name,
        currency: currency,
        jobTitle: jobTitle,
        phone: phone,
        agreedWage: agreedWage);
    return id;
  }

  void employeeMovement(
      {required int employeeId,
      required String kind,
      required double amount,
      required String currency}) {
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    final employee = employees[employeeId]!;
    final balance = employee.advanceBalances[currency] ?? 0;
    if (kind == 'تسديد سلفة' && amount > balance)
      throw StateError('المبلغ يتجاوز رصيد السلفة');
    if (kind == 'سلفة') employee.advanceBalances[currency] = balance + amount;
    if (kind == 'تسديد سلفة')
      employee.advanceBalances[currency] = balance - amount;
    final isCashIn = kind == 'تسديد سلفة';
    cash.add(MemoryMoneyMovement(
        kind: kind,
        currency: currency,
        amount: isCashIn ? amount : -amount,
        date: DateTime.now(),
        description: 'العامل: ${employee.name}'));
    if (kind == 'راتب')
      expenses.add(MemoryExpense(
          category: 'المصاريف التشغيلية',
          description: 'أجر العامل: ${employee.name}',
          currency: currency,
          amount: amount,
          date: DateTime.now()));
  }

  void addExpense(
      {required String category,
      required String description,
      required String currency,
      required double amount}) {
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    expenses.add(MemoryExpense(
        category: category,
        description: description,
        currency: currency,
        amount: amount,
        date: DateTime.now()));
    cash.add(MemoryMoneyMovement(
        kind: 'مصروف',
        currency: currency,
        amount: -amount,
        date: DateTime.now(),
        description: description));
  }

  void addRevenue(
      {required String description,
      required String currency,
      required double amount}) {
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    revenues.add(MemoryMoneyMovement(
        kind: 'إيراد متنوع',
        currency: currency,
        amount: amount,
        date: DateTime.now(),
        description: description));
    cash.add(revenues.last);
  }

  MemoryProfitSummary profit(
      {required String currency, DateTime? from, DateTime? to}) {
    bool included(DateTime d) =>
        (from == null || !d.isBefore(from)) && (to == null || !d.isAfter(to));
    final periodInvoices = invoices.where(
        (i) => i.currency == currency && included(i.date) && i.kind == 'بيع');
    final sales = periodInvoices.fold<double>(0, (v, i) => v + i.total);
    final cogs = periodInvoices.fold<double>(
        0,
        (v, i) =>
            v +
            i.lines.fold<double>(0, (x, l) => x + l.quantity * l.costPrice));
    final operational = expenses
        .where((e) =>
            e.currency == currency &&
            e.category == 'المصاريف التشغيلية' &&
            included(e.date))
        .fold<double>(0, (v, e) => v + e.amount);
    final otherExpense = expenses
        .where((e) =>
            e.currency == currency &&
            e.category != 'المصاريف التشغيلية' &&
            included(e.date))
        .fold<double>(0, (v, e) => v + e.amount);
    final otherRevenue = revenues
        .where((r) => r.currency == currency && included(r.date))
        .fold<double>(0, (v, r) => v + r.amount);
    return MemoryProfitSummary(
        sales: sales,
        cogs: cogs,
        grossProfit: sales - cogs,
        operationalExpenses: operational,
        otherExpenses: otherExpense,
        otherRevenue: otherRevenue,
        netProfit: sales - cogs + otherRevenue - operational - otherExpense);
  }
}

class MemoryPerson {
  MemoryPerson(
      {required this.id, required this.name, required this.kind, this.phone});
  final int id;
  final String name;
  final String kind;
  final String? phone;
  final balances = <String, double>{'SYP': 0, 'USD': 0, 'SHAM_CASH': 0};
}

class MemoryProduct {
  const MemoryProduct(
      {required this.id,
      required this.name,
      required this.unit,
      required this.currency,
      required this.cost,
      required this.price,
      required this.quantity});
  final int id;
  final String name;
  final String unit;
  final String currency;
  final double cost;
  final double price;
  final double quantity;
  MemoryProduct copyWith(
          {String? name,
          String? unit,
          String? currency,
          double? cost,
          double? price,
          double? quantity}) =>
      MemoryProduct(
          id: id,
          name: name ?? this.name,
          unit: unit ?? this.unit,
          currency: currency ?? this.currency,
          cost: cost ?? this.cost,
          price: price ?? this.price,
          quantity: quantity ?? this.quantity);
}

class MemoryInvoiceLine {
  const MemoryInvoiceLine(
      {required this.productId,
      required this.quantity,
      required this.price,
      this.costPrice = 0,
      this.newCostPrice,
      this.newSalePrice});
  final int productId;
  final double quantity;
  final double price;
  final double costPrice;
  final double? newCostPrice;
  final double? newSalePrice;
  MemoryInvoiceLine copyWith({double? costPrice}) => MemoryInvoiceLine(
      productId: productId,
      quantity: quantity,
      price: price,
      costPrice: costPrice ?? this.costPrice,
      newCostPrice: newCostPrice,
      newSalePrice: newSalePrice);
}

class MemoryInvoice {
  const MemoryInvoice(
      {required this.id,
      required this.personId,
      required this.kind,
      required this.currency,
      required this.paymentType,
      required this.total,
      required this.date,
      required this.lines});
  final int id;
  final int personId;
  final String kind;
  final String currency;
  final String paymentType;
  final double total;
  final DateTime date;
  final List<MemoryInvoiceLine> lines;
}

class MemoryEmployee {
  MemoryEmployee(
      {required this.id,
      required this.name,
      required this.currency,
      this.jobTitle,
      this.phone,
      required this.agreedWage});
  final int id;
  final String name;
  final String currency;
  final String? jobTitle;
  final String? phone;
  final double agreedWage;
  final advanceBalances = <String, double>{
    'SYP': 0,
    'USD': 0,
    'SHAM_CASH': 0,
  };
}

class MemoryMoneyMovement {
  const MemoryMoneyMovement(
      {required this.kind,
      required this.currency,
      required this.amount,
      required this.date,
      required this.description});
  final String kind;
  final String currency;
  final double amount;
  final DateTime date;
  final String description;
}

class MemoryExpense {
  const MemoryExpense(
      {required this.category,
      required this.description,
      required this.currency,
      required this.amount,
      required this.date});
  final String category;
  final String description;
  final String currency;
  final double amount;
  final DateTime date;
}

class MemoryProfitSummary {
  const MemoryProfitSummary(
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

class MemoryPersonMovement {
  MemoryPersonMovement(
      {required this.personId,
      required this.kind,
      required this.currency,
      required this.amount,
      required this.date,
      this.description,
      this.invoiceId});
  final int personId;
  final String kind;
  final String currency;
  final double amount;
  DateTime date;
  final String? description;
  final int? invoiceId;
}

class CenterSettingsMemory {
  const CenterSettingsMemory(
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
