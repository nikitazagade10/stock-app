import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'repositories/market_data_repository.dart';
import 'repositories/watchlist_repository.dart';
import 'services/credential_store.dart';
import 'services/deep_link_service.dart';
import 'services/fyers_auth_service.dart';
import 'services/fyers_market_data_service.dart';
import 'services/local_storage_service.dart';
import 'services/token_store.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final LocalStorageService storage = await LocalStorageService.create();

  // Credentials saved on the device override the build defines.
  final CredentialStore credentials = CredentialStore();
  await credentials.load();
  TokenStore.expectedClientId = AppConfig.fyersClientId;
  final TokenStore tokenStore = TokenStore();
  final FyersAuthService auth = FyersAuthService(tokenStore: tokenStore);
  final FyersMarketDataService api =
      FyersMarketDataService(tokenProvider: auth.storedToken);
  final MarketDataRepository marketData = MarketDataRepository(
    api: api,
    storage: storage,
    auth: auth,
  );
  final WatchlistRepository watchlist = WatchlistRepository(storage);

  final AppState state = AppState(
    storage: storage,
    auth: auth,
    repository: marketData,
    watchlist: watchlist,
    credentials: credentials,
  );
  await state.init();

  // Subscribe before runApp so a link that cold-started the app is not missed.
  // The subscription lives as long as the process.
  final StreamSubscription<Uri> authLinks =
      DeepLinkService().start().listen(state.handleDeepLink);

  runApp(SwingScannerApp(state: state, authLinks: authLinks));
}
