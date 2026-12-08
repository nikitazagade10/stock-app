import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/buy_sell_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/watchlist_screen.dart';
import 'state/app_state.dart';
import 'state/market_stream.dart';
import 'theme/app_theme.dart';

class SwingScannerApp extends StatelessWidget {
  const SwingScannerApp({super.key, required this.state, this.authLinks});

  final AppState state;

  /// The FYERS callback subscription created in `main`.
  final StreamSubscription<Uri>? authLinks;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppState>.value(
      value: state,
      child: ChangeNotifierProvider<MarketStream>.value(
        value: state.marketStream,
        // Only the theme choice rebuilds the app; live ticks go to the widgets
        // that show a price, never to MaterialApp.
        child: Selector<AppState, ThemeMode>(
          selector: (BuildContext _, AppState appState) => appState.themeMode,
          builder: (BuildContext context, ThemeMode themeMode, Widget? _) =>
              MaterialApp(
            title: 'Swing Scanner',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: themeMode,
            // Point the AppColors palette at the brightness actually on screen.
            builder: (BuildContext context, Widget? child) {
              AppColors.useDark(
                  Theme.of(context).brightness == Brightness.dark);
              return child ?? const SizedBox.shrink();
            },
            home: const _LoginNoticeListener(child: RootShell()),
          ),
        ),
      ),
    );
  }
}

/// Surfaces deep-link login results (success or failure) as a snack bar.
class _LoginNoticeListener extends StatefulWidget {
  const _LoginNoticeListener({required this.child});

  final Widget child;

  @override
  State<_LoginNoticeListener> createState() => _LoginNoticeListenerState();
}

class _LoginNoticeListenerState extends State<_LoginNoticeListener> {
  AppState? _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final AppState state = context.read<AppState>();
    if (!identical(state, _state)) {
      _state?.removeListener(_handleChange);
      _state = state;
      state.addListener(_handleChange);
    }
  }

  void _handleChange() {
    final AppState? state = _state;
    final String? notice = state?.loginNotice;
    if (state == null || notice == null) return;
    state.consumeLoginNotice();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(notice)),
      );
    });
  }

  @override
  void dispose() {
    _state?.removeListener(_handleChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Four-tab shell: Dashboard, Buy & Sell List, Watch List, Settings.
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;

  static const List<Widget> _tabs = <Widget>[
    DashboardScreen(),
    BuySellScreen(),
    WatchlistScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int value) {
          // A deep link may have completed the login while another tab was open.
          setState(() => _index = value);
        },
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.swap_vert_outlined),
            selectedIcon: Icon(Icons.swap_vert),
            label: 'Buy & Sell',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_border),
            selectedIcon: Icon(Icons.bookmark),
            label: 'Watch List',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
