import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../models/scanner_settings.dart';
import '../services/fyers_auth_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/status_view.dart';

/// Tab 4: FYERS connection, scanner thresholds and data tools.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _rsiPeriod;
  late TextEditingController _rsiMin;
  late TextEditingController _rsiMax;
  late TextEditingController _emaShort;
  late TextEditingController _emaMedium;
  late TextEditingController _emaLong;
  late TextEditingController _rsShort;
  late TextEditingController _rsLong;
  late TextEditingController _breakout;
  late TextEditingController _breakoutTolerance;
  late TextEditingController _volumeMultiplier;
  late TextEditingController _minAtr;
  late TextEditingController _maxAtr;
  late TextEditingController _adx;
  late TextEditingController _minScore;
  late TextEditingController _minWatchlist;
  late TextEditingController _minWeak;
  late TextEditingController _minRewardRisk;
  late TextEditingController _maxStaleDays;
  late TextEditingController _minHourly;
  late TextEditingController _minTradedValueCr;
  late TextEditingController _riskPct;
  late TextEditingController _maxPositions;
  late TextEditingController _maxPortfolioRisk;
  late TextEditingController _holdingDays;
  late TextEditingController _equity;
  late TextEditingController _appId;
  late TextEditingController _secret;
  bool _obscureSecret = true;
  bool _savingCredentials = false;
  bool _marketFilter = false;
  bool _hourlyConfirmation = true;
  List<String> _errors = <String>[];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load(context.read<AppState>().settings);
    _appId = TextEditingController(text: AppConfig.fyersClientId);
    _secret = TextEditingController(text: AppConfig.personalAppSecret);
  }

  void _load(ScannerSettings settings) {
    // Dispose previously created controllers so re-calling _load (e.g. from
    // the "Restore defaults" button) does not leak or leave stale
    // TextEditingControllers in the widget tree.
    _disposeControllers();
    _rsiPeriod = TextEditingController(text: '${settings.rsiPeriod}');
    _rsiMin = TextEditingController(text: _trim(settings.rsiMin));
    _rsiMax = TextEditingController(text: _trim(settings.rsiMax));
    _emaShort = TextEditingController(text: '${settings.emaShort}');
    _emaMedium = TextEditingController(text: '${settings.emaMedium}');
    _emaLong = TextEditingController(text: '${settings.emaLong}');
    _rsShort = TextEditingController(text: '${settings.rsShortLookback}');
    _rsLong = TextEditingController(text: '${settings.rsLongLookback}');
    _breakout = TextEditingController(text: '${settings.breakoutLookback}');
    _breakoutTolerance =
        TextEditingController(text: _trim(settings.breakoutTolerancePct));
    _volumeMultiplier =
        TextEditingController(text: _trim(settings.volumeMultiplier));
    _minAtr = TextEditingController(text: _trim(settings.minAtrPct));
    _maxAtr = TextEditingController(text: _trim(settings.maxAtrPct));
    _adx = TextEditingController(text: _trim(settings.adxThreshold));
    _minScore = TextEditingController(text: '${settings.minScoreStrong}');
    _minWatchlist = TextEditingController(text: '${settings.minScoreWatchlist}');
    _minWeak = TextEditingController(text: '${settings.minScoreWeak}');
    _minRewardRisk = TextEditingController(text: _trim(settings.minRewardRisk));
    _maxStaleDays = TextEditingController(text: '${settings.maxStaleDays}');
    _minHourly = TextEditingController(text: '${settings.minHourlyScore}');
    _minTradedValueCr = TextEditingController(
        text: _trim(settings.minAverageTradedValue / 10000000));
    _riskPct = TextEditingController(text: _trim(settings.riskPerTradePct));
    _maxPositions = TextEditingController(text: '${settings.maxOpenPositions}');
    _maxPortfolioRisk =
        TextEditingController(text: _trim(settings.maxPortfolioRiskPct));
    _holdingDays = TextEditingController(text: '${settings.maxHoldingDays}');
    _equity = TextEditingController(text: _trim(settings.accountEquity));
    _marketFilter = settings.marketFilterEnabled;
    _hourlyConfirmation = settings.hourlyConfirmationEnabled;
  }

  /// Disposes every controller that has been created so far. Safe to call
  /// multiple times: controllers that have already been disposed are skipped,
  /// and controllers that have not been created yet are left alone.
  ///
  /// Each [late] field is accessed inside its own [try]/[catch] so a
  /// [LateInitializationError] from an uninitialised field does not prevent
  /// the remaining controllers from being disposed.
  void _disposeControllers() {
    try {
      _rsiPeriod.dispose();
    } catch (_) {}
    try {
      _rsiMin.dispose();
    } catch (_) {}
    try {
      _rsiMax.dispose();
    } catch (_) {}
    try {
      _emaShort.dispose();
    } catch (_) {}
    try {
      _emaMedium.dispose();
    } catch (_) {}
    try {
      _emaLong.dispose();
    } catch (_) {}
    try {
      _rsShort.dispose();
    } catch (_) {}
    try {
      _rsLong.dispose();
    } catch (_) {}
    try {
      _breakout.dispose();
    } catch (_) {}
    try {
      _breakoutTolerance.dispose();
    } catch (_) {}
    try {
      _volumeMultiplier.dispose();
    } catch (_) {}
    try {
      _minAtr.dispose();
    } catch (_) {}
    try {
      _maxAtr.dispose();
    } catch (_) {}
    try {
      _adx.dispose();
    } catch (_) {}
    try {
      _minScore.dispose();
    } catch (_) {}
    try {
      _minRewardRisk.dispose();
    } catch (_) {}
    try {
      _maxStaleDays.dispose();
    } catch (_) {}
    try {
      _minWatchlist.dispose();
    } catch (_) {}
    try {
      _minWeak.dispose();
    } catch (_) {}
    try {
      _minHourly.dispose();
    } catch (_) {}
    try {
      _minTradedValueCr.dispose();
    } catch (_) {}
    try {
      _riskPct.dispose();
    } catch (_) {}
    try {
      _maxPositions.dispose();
    } catch (_) {}
    try {
      _maxPortfolioRisk.dispose();
    } catch (_) {}
    try {
      _holdingDays.dispose();
    } catch (_) {}
    try {
      _equity.dispose();
    } catch (_) {}
  }

  static String _trim(double value) {
    final String text = value.toStringAsFixed(2);
    return text.endsWith('.00') ? text.substring(0, text.length - 3) : text;
  }

  @override
  void dispose() {
    _disposeControllers();
    try {
      _appId.dispose();
    } catch (_) {}
    try {
      _secret.dispose();
    } catch (_) {}
    super.dispose();
  }

  int? _int(TextEditingController controller) =>
      int.tryParse(controller.text.trim());

  double? _double(TextEditingController controller) =>
      double.tryParse(controller.text.trim());

  Future<void> _save() async {
    final List<String> parseErrors = <String>[];
    final int? rsiPeriod = _int(_rsiPeriod);
    if (rsiPeriod == null) {
      parseErrors.add('RSI period must be a whole number.');
    }
    final double? rsiMin = _double(_rsiMin);
    if (rsiMin == null) parseErrors.add('RSI minimum must be a number.');
    final double? rsiMax = _double(_rsiMax);
    if (rsiMax == null) parseErrors.add('RSI maximum must be a number.');
    final int? emaShort = _int(_emaShort);
    if (emaShort == null) parseErrors.add('Short EMA must be a whole number.');
    final int? emaMedium = _int(_emaMedium);
    if (emaMedium == null) {
      parseErrors.add('Medium EMA must be a whole number.');
    }
    final int? emaLong = _int(_emaLong);
    if (emaLong == null) parseErrors.add('Long EMA must be a whole number.');
    final int? rsShort = _int(_rsShort);
    if (rsShort == null) {
      parseErrors
          .add('Short relative-strength lookback must be a whole number.');
    }
    final int? rsLong = _int(_rsLong);
    if (rsLong == null) {
      parseErrors
          .add('Long relative-strength lookback must be a whole number.');
    }
    final int? breakout = _int(_breakout);
    if (breakout == null) {
      parseErrors.add('Breakout lookback must be a whole number.');
    }
    final double? breakoutTolerance = _double(_breakoutTolerance);
    if (breakoutTolerance == null) {
      parseErrors.add('Breakout tolerance must be a number.');
    }
    final double? multiplier = _double(_volumeMultiplier);
    if (multiplier == null) {
      parseErrors.add('Volume multiplier must be a number.');
    }
    final double? minAtr = _double(_minAtr);
    if (minAtr == null) {
      parseErrors.add('Minimum ATR percent must be a number.');
    }
    final double? maxAtr = _double(_maxAtr);
    if (maxAtr == null) {
      parseErrors.add('Maximum ATR percent must be a number.');
    }
    final double? adx = _double(_adx);
    if (adx == null) {
      parseErrors.add('ADX threshold must be a number.');
    }
    final int? minScore = _int(_minScore);
    if (minScore == null) {
      parseErrors.add('Minimum score must be a whole number.');
    }
    final double? minRr = _double(_minRewardRisk);
    if (minRr == null) {
      parseErrors.add('Minimum reward-to-risk must be a number.');
    }
    final int? staleDays = _int(_maxStaleDays);
    if (staleDays == null) {
      parseErrors.add('Stale-data limit must be a whole number.');
    }
    final int? minWatchlist = _int(_minWatchlist);
    if (minWatchlist == null) {
      parseErrors.add('Watchlist score must be a whole number.');
    }
    final int? minWeak = _int(_minWeak);
    if (minWeak == null) {
      parseErrors.add('Weak-candidate score must be a whole number.');
    }
    final int? minHourly = _int(_minHourly);
    if (minHourly == null) {
      parseErrors.add('Minimum 1H score must be a whole number.');
    }
    final double? minTradedValueCr = _double(_minTradedValueCr);
    if (minTradedValueCr == null) {
      parseErrors.add('Minimum traded value must be a number (₹ crore).');
    }
    final double? riskPct = _double(_riskPct);
    if (riskPct == null) parseErrors.add('Risk per trade must be a number.');
    final int? maxPositions = _int(_maxPositions);
    if (maxPositions == null) {
      parseErrors.add('Maximum open positions must be a whole number.');
    }
    final double? maxPortfolioRisk = _double(_maxPortfolioRisk);
    if (maxPortfolioRisk == null) {
      parseErrors.add('Maximum portfolio risk must be a number.');
    }
    final int? holdingDays = _int(_holdingDays);
    if (holdingDays == null) {
      parseErrors.add('Maximum holding period must be a whole number.');
    }
    final double? equity = _double(_equity);
    if (equity == null) parseErrors.add('Account equity must be a number.');

    if (parseErrors.isNotEmpty) {
      setState(() => _errors = parseErrors);
      return;
    }

    final ScannerSettings next = context.read<AppState>().settings.copyWith(
          rsiPeriod: rsiPeriod,
          rsiMin: rsiMin,
          rsiMax: rsiMax,
          emaShort: emaShort,
          emaMedium: emaMedium,
          emaLong: emaLong,
          rsShortLookback: rsShort,
          rsLongLookback: rsLong,
          breakoutLookback: breakout,
          breakoutTolerancePct: breakoutTolerance,
          volumeMultiplier: multiplier,
          minAtrPct: minAtr,
          maxAtrPct: maxAtr,
          adxThreshold: adx,
          minScore: minScore,
          minScoreWatchlist: minWatchlist,
          minScoreWeak: minWeak,
          minRewardRisk: minRr,
          maxStaleDays: staleDays,
          hourlyConfirmationEnabled: _hourlyConfirmation,
          minHourlyScore: minHourly,
          minAverageTradedValue: (minTradedValueCr ?? 0) * 10000000,
          riskPerTradePct: riskPct,
          maxOpenPositions: maxPositions,
          maxPortfolioRiskPct: maxPortfolioRisk,
          maxHoldingDays: holdingDays,
          accountEquity: equity,
          marketFilterEnabled: _marketFilter,
        );

    final List<String> validationErrors = next.validate();
    if (validationErrors.isNotEmpty) {
      setState(() => _errors = validationErrors);
      return;
    }

    setState(() {
      _saving = true;
      _errors = <String>[];
    });
    await context.read<AppState>().updateSettings(next);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Scanner settings saved.')),
    );
  }

  Future<void> _connect() async {
    final AppState state = context.read<AppState>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (!AppConfig.hasClientId) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
              'This build has no FYERS_CLIENT_ID. See the README to build with your app id.'),
        ),
      );
      return;
    }
    final String url;
    try {
      url = await state.beginLogin();
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    bool opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!mounted) return;
    if (opened) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
              'Finish the FYERS login in your browser — the app connects as soon as it is returned to.'),
          duration: Duration(seconds: 6),
        ),
      );
      return;
    }

    // No browser could be opened: fall back to manual entry.
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
            'Could not open a browser. The login URL is copied — open it anywhere, then paste the result.'),
      ),
    );
    await _showPasteDialog();
  }

  Future<void> _saveCredentials() async {
    final AppState state = context.read<AppState>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    FocusScope.of(context).unfocus();
    setState(() => _savingCredentials = true);
    final String? error = await state.saveFyersCredentials(
      clientId: _appId.text,
      secret: _secret.text,
    );
    if (!mounted) return;
    setState(() => _savingCredentials = false);
    messenger.showSnackBar(
      SnackBar(content: Text(error ?? 'Secret ID saved on this device.')),
    );
  }

  Future<void> _removeCredentials() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await context.read<AppState>().clearFyersCredentials();
    if (!mounted) return;
    setState(() {
      _secret.text = '';
      _appId.text = AppConfig.fyersClientId;
    });
    messenger.showSnackBar(
      const SnackBar(content: Text('Saved Secret ID removed.')),
    );
  }

  Future<void> _copyRedirectUrl() async {
    await Clipboard.setData(
        const ClipboardData(text: AppConfig.fyersRedirectUrl));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'Redirect URL copied. Register exactly this value in the FYERS API dashboard.'),
      ),
    );
  }

  Future<void> _showPasteDialog() async {
    final TextEditingController controller = TextEditingController();
    final bool? submitted = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Finish FYERS login'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Fallback only: if the browser cannot return you to the app, paste the '
              'full redirect URL (or just the auth_code) below.',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 3,
              minLines: 1,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                hintText: 'https://…?auth_code=…&state=…',
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
    // Dispose after the next frame so the dialog's TextField has been fully
    // removed from the tree first — disposing too early triggers a
    // "TextEditingController used after disposed" assertion in the
    // material_ui TextField's animated underline.
    if (!context.mounted) {
      controller.dispose();
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((Duration _) {
      controller.dispose();
    });
    if (submitted != true || !mounted) {
      return;
    }
    final String value = controller.text;
    final AppState appState = context.read<AppState>();
    final bool ok = await appState.completeLogin(value);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok
            ? 'Connected to FYERS.'
            : context.read<AppState>().lastError ?? 'Connection failed.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: <Widget>[
          SectionCard(
            title: 'FYERS connection',
            subtitle: switch (state.authMethod) {
              AuthMethod.backend =>
                'Auth code exchanged by your backend (recommended).',
              AuthMethod.personalDirect =>
                'Personal build: the app secret is compiled in. Do not distribute this binary.',
              AuthMethod.unavailable =>
                'No app id or exchange configured in this build.',
            },
            trailing: StatusPill(
              label: state.isConnected ? 'Connected' : 'Not connected',
              color: state.isConnected ? AppColors.bullish : AppColors.bearish,
              background: state.isConnected
                  ? AppColors.bullishSoft
                  : AppColors.bearishSoft,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  state.connectionMessage ?? '—',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                _InfoLine(
                  label: 'Client id',
                  value: AppConfig.hasClientId
                      ? AppConfig.fyersClientId
                      : 'not configured',
                ),
                _CopyLine(
                  label: 'Register in FYERS',
                  value: AppConfig.fyersRedirectUrl,
                  onCopy: _copyRedirectUrl,
                ),
                const SizedBox(height: 4),
                Text(
                  AppConfig.redirectIsDeepLink
                      ? 'This is the redirect URL to paste into the FYERS dashboard. '
                          'After login FYERS opens the app directly; no copy-paste needed.'
                      : 'This HTTPS is the redirect URL to paste into the FYERS dashboard. '
                          'After login it must forward the browser to '
                          '${AppConfig.authDeepLinkUri} for the app to finish the login.'
                          ' (see README → If FYERS only accepts an HTTPS redirect)',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
                _InfoLine(
                  label: 'Exchange',
                  value: AppConfig.usesBackendAuth
                      ? AppConfig.authBackendBaseUrl
                      : AppConfig.hasPersonalSecret
                          ? 'direct (personal build)'
                          : 'not configured',
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: state.isConnected ? null : _connect,
                        icon: const Icon(Icons.login, size: 18),
                        label: Text(
                            state.isConnected ? 'Connected' : 'Connect FYERS'),
                      ),
                    ),
                    if (state.isConnected) ...<Widget>[
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () => context.read<AppState>().signOut(),
                        child: const Text('Sign out'),
                      ),
                    ],
                  ],
                ),
                if (state.awaitingFyersReturn) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.bullishSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Waiting for FYERS to return you to the app…',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      AppColors.bullish.withValues(alpha: 0.9),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Finish the login in the browser tab. The app reopens itself '
                          'through its redirect link and stores the token.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: <Widget>[
                            OutlinedButton(
                              onPressed: _showPasteDialog,
                              child: const Text('Enter code manually'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  context.read<AppState>().cancelLogin(),
                              child: const Text('Cancel'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Access tokens expire daily at 06:30 IST. No order permission is '
                  'requested and no order endpoint exists in this app.',
                  style: TextStyle(
                      fontSize: 11, color: AppColors.muted, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Secret ID',
            subtitle: AppConfig.usesBackendAuth
                ? 'This build exchanges the auth code through your server, so nothing is entered here.'
                : 'Personal build only: save it here instead of rebuilding with --dart-define.',
            trailing: StatusPill(
              label: AppConfig.hasPersonalSecret ? 'Saved' : 'Not set',
              color: AppConfig.hasPersonalSecret
                  ? AppColors.bullish
                  : AppColors.muted,
              background: AppConfig.hasPersonalSecret
                  ? AppColors.bullishSoft
                  : AppColors.divider,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  controller: _appId,
                  enabled: !AppConfig.usesBackendAuth,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'App ID',
                    hintText: 'SP12345-100',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _secret,
                  enabled: !AppConfig.usesBackendAuth,
                  obscureText: _obscureSecret,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'Secret ID',
                    hintText: 'the long hash from the FYERS dashboard',
                    suffixIcon: IconButton(
                      tooltip: _obscureSecret ? 'Show' : 'Hide',
                      onPressed: () =>
                          setState(() => _obscureSecret = !_obscureSecret),
                      icon: Icon(
                        _obscureSecret
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 19,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _InfoLine(
                  label: 'Source',
                  value: AppConfig.secretFromSettings
                      ? 'saved in Settings (keystore)'
                      : AppConfig.hasPersonalSecret
                          ? 'build --dart-define'
                          : 'not configured',
                ),
                const SizedBox(height: 4),
                Text(
                  'FYERS dashboard → My API apps → your app → Secret ID. It is kept '
                  'in this phone\'s keystore, never inside the APK, and it is only '
                  'safe on a phone you control — do not ship a build that contains it.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton(
                        onPressed:
                            _savingCredentials || AppConfig.usesBackendAuth
                                ? null
                                : _saveCredentials,
                        child: Text(
                            _savingCredentials ? 'Saving…' : 'Save Secret ID'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: AppConfig.secretFromSettings ||
                              AppConfig.clientIdFromSettings
                          ? _removeCredentials
                          : null,
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Appearance',
            subtitle:
                'System follows the phone. Saved with the other settings.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SegmentedButton<String>(
                  segments: const <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: ScannerSettings.themeSystem,
                      label: Text('System'),
                      icon: Icon(Icons.brightness_auto_outlined),
                    ),
                    ButtonSegment<String>(
                      value: ScannerSettings.themeLight,
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode_outlined),
                    ),
                    ButtonSegment<String>(
                      value: ScannerSettings.themeDark,
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode_outlined),
                    ),
                  ],
                  selected: <String>{state.settings.themeMode},
                  onSelectionChanged: (Set<String> selection) {
                    context.read<AppState>().setThemeMode(selection.first);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Scanner thresholds',
            subtitle: 'MACD stays at 12/26/9 and ATR at 14.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _NumberField(
                    label: 'RSI period', controller: _rsiPeriod, integer: true),
                _NumberField(label: 'RSI minimum', controller: _rsiMin),
                _NumberField(label: 'RSI maximum', controller: _rsiMax),
                _NumberField(
                    label: 'Short EMA', controller: _emaShort, integer: true),
                _NumberField(
                    label: 'Medium EMA', controller: _emaMedium, integer: true),
                _NumberField(
                    label: 'Long EMA', controller: _emaLong, integer: true),
                _NumberField(
                  label: 'Relative strength short lookback (sessions)',
                  controller: _rsShort,
                  integer: true,
                ),
                _NumberField(
                  label: 'Relative strength long lookback (sessions)',
                  controller: _rsLong,
                  integer: true,
                ),
                _NumberField(
                  label: 'Breakout lookback (sessions)',
                  controller: _breakout,
                  integer: true,
                ),
                _NumberField(
                  label: 'Breakout tolerance (% of the level)',
                  controller: _breakoutTolerance,
                ),
                _NumberField(
                  label: 'Volume multiplier (x 20-day average)',
                  controller: _volumeMultiplier,
                ),
                _NumberField(
                  label: 'Minimum ATR (% of price)',
                  controller: _minAtr,
                ),
                _NumberField(
                  label: 'Maximum ATR (% of price)',
                  controller: _maxAtr,
                ),
                _NumberField(label: 'ADX threshold', controller: _adx),
                _NumberField(
                    label: 'Strong-signal score (0-100)',
                    controller: _minScore,
                    integer: true),
                _NumberField(
                    label: 'Watchlist score (0-100)',
                    controller: _minWatchlist,
                    integer: true),
                _NumberField(
                    label: 'Weak-candidate score (0-100)',
                    controller: _minWeak,
                    integer: true),
                _NumberField(
                    label: 'Minimum reward-to-risk',
                    controller: _minRewardRisk),
                _NumberField(
                  label: 'Stale-data limit (calendar days)',
                  controller: _maxStaleDays,
                  integer: true,
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.accent,
                  value: _marketFilter,
                  onChanged: (bool value) =>
                      setState(() => _marketFilter = value),
                  title: Text(
                    'Strict Nifty regime filter',
                    style: TextStyle(fontSize: 13, color: AppColors.ink),
                  ),
                  subtitle: Text(
                    'On: buys need a bullish Nifty and sells a bearish one. Off: '
                    'buys are blocked only in a strongly bearish regime and sells '
                    'only in a strongly bullish one.',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ),
                if (_errors.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.bearishSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Please fix these values',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.bearish,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ..._errors.map((String error) => Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '• $error',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.bearish,
                                  height: 1.35,
                                ),
                              ),
                            )),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton(
                        onPressed: _saving ? null : _save,
                        child: Text(_saving ? 'Saving…' : 'Save settings'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () async {
                        final AppState appState = context.read<AppState>();
                        await appState.restoreDefaultSettings();
                        if (!context.mounted) return;
                        _load(appState.settings);
                        setState(() => _errors = <String>[]);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Defaults restored.')),
                        );
                      },
                      child: const Text('Restore defaults'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Risk and signal classification',
            subtitle: 'Position size depends on this risk budget, never on the score.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _NumberField(label: 'Account equity (₹)', controller: _equity),
                _NumberField(
                    label: 'Risk per trade (% of equity)', controller: _riskPct),
                _NumberField(
                    label: 'Maximum open positions',
                    controller: _maxPositions,
                    integer: true),
                _NumberField(
                    label: 'Maximum combined open risk (%)',
                    controller: _maxPortfolioRisk),
                _NumberField(
                    label: 'Maximum holding period (sessions)',
                    controller: _holdingDays,
                    integer: true),
                _NumberField(
                    label: 'Minimum 1H confirmation score (0-20)',
                    controller: _minHourly,
                    integer: true),
                _NumberField(
                    label: 'Minimum 20-day traded value (₹ crore)',
                    controller: _minTradedValueCr),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.accent,
                  value: _hourlyConfirmation,
                  onChanged: (bool value) =>
                      setState(() => _hourlyConfirmation = value),
                  title: Text(
                    'Require 1H entry confirmation',
                    style: TextStyle(fontSize: 13, color: AppColors.ink),
                  ),
                  subtitle: Text(
                    'Strong signals need a confirmed 1H entry. Off: the daily '
                    'score alone classifies the signal.',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ),
                Text(
                  'A STRONG signal needs every mandatory filter, the daily '
                  'score floor, and — when switched on — the 1H confirmation '
                  'minimum. The score alone never qualifies a trade.',
                  style: TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Data',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _InfoLine(
                  label: 'Quotes',
                  value: state.lastScan?.quotesAgeLabel ?? 'not fetched',
                ),
                _InfoLine(
                  label: 'Last scan',
                  value: formatDateTime(state.lastScan?.finishedAt),
                ),
                _InfoLine(
                  label: 'Cache',
                  value: 'Daily candles cached up to 6 hours per symbol',
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: state.isConnected && !state.isLoadingQuotes
                            ? () => context.read<AppState>().refreshQuotes()
                            : null,
                        icon: const Icon(Icons.sync, size: 18),
                        label: const Text('Refresh quotes'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.read<AppState>().clearCaches(),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Clear cache'),
                      ),
                    ),
                  ],
                ),
                if (state.lastError != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    state.lastError!,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.bearish,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: AppColors.warningSoft,
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Strong Sell entries describe bearish / exit-watch setups for existing '
                'holdings. They are not a recommendation to short a stock. Scores rank '
                'technical alignment only.',
                style: TextStyle(
                    fontSize: 11.5, color: AppColors.warning, height: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              'Swing Scanner 1.0.0 · analysis only',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.muted.withValues(alpha: 0.8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.label,
    required this.controller,
    this.integer = false,
  });

  final String label;
  final TextEditingController controller;
  final bool integer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: AppColors.ink),
            ),
          ),
          SizedBox(
            width: 92,
            child: TextField(
              controller: controller,
              textAlign: TextAlign.end,
              keyboardType: TextInputType.numberWithOptions(
                decimal: !integer,
                signed: false,
              ),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(
                  integer ? RegExp(r'[0-9]') : RegExp(r'[0-9.]'),
                ),
              ],
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// One label/value row with a copy button, for URLs the user must paste
/// somewhere else.
class _CopyLine extends StatelessWidget {
  const _CopyLine({
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.navy,
                height: 1.35,
                fontFamily: 'monospace',
              ),
            ),
          ),
          SizedBox(
            width: 30,
            height: 26,
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: 'Copy',
              onPressed: onCopy,
              icon: Icon(Icons.copy, size: 15, color: AppColors.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.navy,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
