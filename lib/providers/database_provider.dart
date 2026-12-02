import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/database/app_database.dart';
import '../data/memory/memory_accounting_store.dart';

/// SQLite is intentionally only opened on native platforms. Chrome uses a
/// session-only repository and loses its data when the tab/process closes.
final databaseProvider = Provider<AppDatabase?>((ref) {
  if (kIsWeb) return null;
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final memoryAccountingStoreProvider =
    Provider<MemoryAccountingStore>((ref) => MemoryAccountingStore());
