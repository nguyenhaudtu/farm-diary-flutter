import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/farm_queries.dart';
import '../domain/models/money_entry.dart';
import '../domain/models/photo.dart';
import '../domain/models/shift.dart';
import '../domain/models/stock_item.dart';
import 'db_providers.dart';

final farmQueriesProvider =
    Provider((ref) => FarmQueries(ref.watch(appDatabaseProvider)));

// Stream từ Drift (tự cập nhật khi ghi / Hoàn tác).
final shiftsStreamProvider = StreamProvider<List<Shift>>(
    (ref) => ref.watch(farmQueriesProvider).watchShifts());
final stockItemsStreamProvider = StreamProvider<List<StockItem>>(
    (ref) => ref.watch(farmQueriesProvider).watchStockItems());
final laborStreamProvider = StreamProvider<List<LaborEntry>>(
    (ref) => ref.watch(farmQueriesProvider).watchLabor());
final expensesStreamProvider = StreamProvider<List<ExpenseEntry>>(
    (ref) => ref.watch(farmQueriesProvider).watchExpenses());
final photosStreamProvider = StreamProvider<List<Photo>>(
    (ref) => ref.watch(farmQueriesProvider).watchPhotos());
final paymentsStreamProvider = StreamProvider<List<PaymentEntry>>(
    (ref) => ref.watch(farmQueriesProvider).watchPayments());
final costFactsStreamProvider = StreamProvider<List<CostFact>>(
    (ref) => ref.watch(farmQueriesProvider).watchCostFacts());
final harvestStreamProvider = StreamProvider<List<HarvestBatchView>>(
    (ref) => ref.watch(farmQueriesProvider).watchHarvest());

// Danh sách đồng bộ cho UI: rỗng khi đang nạp lần đầu (cục bộ, rất nhanh),
// giữ giá trị cũ khi stream phát lại → không nhấp nháy khi chuyển tab.
final shiftsProvider = Provider<List<Shift>>(
    (ref) => ref.watch(shiftsStreamProvider).value ?? const []);
final stockItemsProvider = Provider<List<StockItem>>(
    (ref) => ref.watch(stockItemsStreamProvider).value ?? const []);
final laborProvider = Provider<List<LaborEntry>>(
    (ref) => ref.watch(laborStreamProvider).value ?? const []);
final expensesProvider = Provider<List<ExpenseEntry>>(
    (ref) => ref.watch(expensesStreamProvider).value ?? const []);
final photosProvider = Provider<List<Photo>>(
    (ref) => ref.watch(photosStreamProvider).value ?? const []);
final paymentsProvider = Provider<List<PaymentEntry>>(
    (ref) => ref.watch(paymentsStreamProvider).value ?? const []);
final costFactsProvider = Provider<List<CostFact>>(
    (ref) => ref.watch(costFactsStreamProvider).value ?? const []);
final purchaseFactsStreamProvider = StreamProvider<List<CostFact>>(
    (ref) => ref.watch(farmQueriesProvider).watchPurchaseFacts());
final purchaseFactsProvider = Provider<List<CostFact>>(
    (ref) => ref.watch(purchaseFactsStreamProvider).value ?? const []);
final harvestProvider = Provider<List<HarvestBatchView>>(
    (ref) => ref.watch(harvestStreamProvider).value ?? const []);
