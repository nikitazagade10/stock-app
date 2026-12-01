import '../models/stock.dart';
import '../services/local_storage_service.dart';

/// Device-local watchlist of NSE symbols.
class WatchlistRepository {
  WatchlistRepository(this._storage);

  final LocalStorageService _storage;

  List<Stock> load() => _storage.loadWatchlist();

  Future<List<Stock>> add(Stock stock) async {
    final List<Stock> current = _storage.loadWatchlist();
    if (current.any((Stock s) => s.ticker == stock.ticker)) return current;
    final List<Stock> updated = <Stock>[...current, stock];
    await _storage.saveWatchlist(updated);
    return updated;
  }

  Future<List<Stock>> remove(String ticker) async {
    final List<Stock> updated = _storage
        .loadWatchlist()
        .where((Stock s) => s.ticker != ticker)
        .toList();
    await _storage.saveWatchlist(updated);
    return updated;
  }

  Future<void> replaceAll(List<Stock> stocks) => _storage.saveWatchlist(stocks);
}
