# Swing Scanner — NSE swing-trade detection (Flutter)

An **analysis-only** Flutter app that scans liquid NSE cash-market stocks with daily candles,
confirms entries on the 1-hour chart and explains every result with a transparent 100-point score.

**It cannot trade.** There is no order endpoint, no auto-buy and no auto-sell anywhere in the
code. A score is a ranking of how well a stock matches the configured rules — not a probability
or a promise of profit.

```
lib/
  main.dart           dependency wiring
  app.dart            four-tab shell
  config/             compile-time configuration (--dart-define)
  models/             Stock, Candle, ScanResult, ScannerSettings, sector members
  services/           FYERS auth, FYERS market data, data socket, secure stores
  repositories/       market data, universe ranking, 1H fetch, caching, scan orchestration
  scanner/            indicators, V4 score, mandatory filters, 1H confirmation, context
  risk/               position sizing and transaction costs
  backtest/           walk-forward strategies A/B/C and reporting
  screens/            Dashboard, Buy & Sell, Watch List, Settings, stock detail
  widgets/            stock card, score breakdown, status views, chart
  state/              AppState (ChangeNotifier) shared by the four tabs
test/                 indicators, V4 scoring, filters, 1H, sizing, costs, backtest
tool/backtest.dart    command-line backtest
```

## 1. Run it

Requirements: Flutter 3.50+ (Dart 3.14), Android SDK for an APK, an NSE symbol list.

```bash
flutter pub get
flutter run --dart-define=FYERS_CLIENT_ID=YOUR_APP_ID \
            --dart-define=AUTH_BACKEND_BASE_URL=https://your-backend.example.com
```

Without `--dart-define` values the app still runs and every screen works, but it reports that
FYERS is not configured and refuses to scan (it never substitutes fake prices or scores).

Build an installable APK:

```bash
flutter build apk --debug --dart-define=FYERS_CLIENT_ID=...
# -> build/app/outputs/flutter-apk/app-debug.apk
```

### Configuration values

| Define | Purpose |
| --- | --- |
| `FYERS_CLIENT_ID` | FYERS app id, e.g. `SP12345-100`. Required. |
| `FYERS_REDIRECT_URL` | Exact redirect URL registered in the FYERS dashboard. Default `https://trade.fyers.in/api-login/redirect-uri/index.html`. |
| `AUTH_BACKEND_BASE_URL` | **Recommended.** Your server that exchanges an auth code for an access token. |
| `FYERS_APP_SECRET` | Personal single-user builds only. Compiled into the binary — never distribute such a build. |

`.env.example` lists the same names as placeholders. **No real credential belongs in this
repository or in any distributed binary.**

## 2. FYERS setup

1. Create an **individual** API app in the FYERS API dashboard and note the app id and secret.
2. Enable the **Market Data** permission template (quotes, history, market status). **Do not**
   enable order placement — this app never requests it.
3. Register one redirect URL and use exactly that value in `FYERS_REDIRECT_URL`.
4. Keep `app_id:app_secret` on a server. FYERS requires `appIdHash = sha256("app_id:app_secret")`
   to exchange an auth code, so the secret cannot safely live in a phone app.

### Access-token exchange contract (backend mode)

```
POST {AUTH_BACKEND_BASE_URL}/fyers/exchange
Content-Type: application/json

{ "auth_code": "eyJ0eXAi..." }

200 → { "access_token": "eyJ0eXAi..." }
```

The server should hash the secret, call
`POST https://api-t1.fyers.in/api/v3/validate-authcode` with
`{"grant_type":"authorization_code","appIdHash":"<sha256>","code":"<auth_code>"}`,
return the `access_token`, and never log the code or token. Restrict the endpoint to your own
clients.

### Redirect URL and deep link

Register this **exact** value as the Redirect URL of your FYERS app:

```
https://trade.fyers.in/api-login/redirect-uri/index.html
```

The app shows the same value in **Settings → FYERS connection → Register in FYERS**. FYERS sends
the browser there with a short-lived `auth_code` and `state`; that page must forward the browser
to the app's own link:

```
swingscanner://fyers-callback?auth_code=…&state=…
```

Platform wiring is already in place:

* **Android** — `android/app/src/main/AndroidManifest.xml` declares the `VIEW`/`BROWSABLE`
  intent-filter for scheme `swingscanner` / host `fyers-callback`, keeps `launchMode="singleTop"`, and sets
  `flutter_deeplinking_enabled=false` so `app_links` receives the link.
* **iOS** — `ios/Runner/Info.plist` declares `CFBundleURLSchemes` → `swingscanner`.

Only a short-lived, single-use `auth_code` travels in the link, never an access token or the app
secret. The `state` value is always verified.

FYERS access tokens expire daily at **06:30 IST**.

### Secret ID in Settings (no rebuild)

Open **Settings → Secret ID**, paste the app id and the secret from *FYERS dashboard → My API
apps → your app → Secret ID*, and tap **Save Secret ID**. Both values are stored in the phone's
keystore / keychain and override the build defines. **Remove** drops them.

* Nothing is written to the APK, to `shared_preferences` or to this repository.
* A secret on the device is still a secret on the device. Use it only on a phone you control.
  For anything you install on another phone, use the backend exchange.

Only documented FYERS v3 endpoints are used: `/api/v3/generate-authcode`,
`/api/v3/validate-authcode`, `/data/history` (daily and hourly), `/data/quotes`,
`/data/marketStatus`, and the public NSE cash symbol master `NSE_CM.csv`. Calls use
`Authorization: app_id:access_token`, are chunked (daily history ≤ 350 days, quotes ≤ 50 symbols,
hourly ≤ 60 days per request) and retried with bounded backoff on 429/5xx only.

## 3. V4 strategy

The scanner implements one daily strategy with an optional 1-hour entry confirmation. It replaces
the earlier "score only" label: **a high score never qualifies a trade by itself.**

```
daily candles → clean and validate → indicator snapshot
              → BUY score (0-100) + SELL score (0-100)
              → mandatory filters for the chosen side
              → 1H confirmation (completed hourly candles)
              → structure stop, targets, position size
              → STRONG / WATCHLIST / NO TRADE
```

### Universe and data quality

* The universe is the **top 120 NSE cash symbols by today's traded value**, used as a fast
  liquidity pre-filter. The scan then requires the configured **20-session average traded value**
  (default ₹5 crore) and average volume, so one unusually busy day cannot put a thin stock in.
* Universe size, minimum traded value and minimum volume are configurable in Settings.
* Invalid OHLC rows, duplicate days and the still-forming daily candle are dropped.
* A symbol needs `max(EMA200, 60, breakout window, 120-session structure, MACD warm-up, ADX×2) + 20`
  completed candles — **240** with the defaults.
* A last session older than `maxStaleDays` (default 4) is **stale** and produces no signal.
* Corporate actions and exchange holidays are not modelled: FYERS candles are used as delivered,
  and the staleness check prevents using an old session as a fresh signal.

### Daily BUY score (100 points)

| Block | Max | Rules |
| --- | ---: | --- |
| A. Trend strength | 20 | close above EMA20 3, above EMA50 3, above EMA200 3, EMA20 above EMA50 4, EMA50 above EMA200 3, EMA20 rising over 5 sessions 2, EMA50 rising over 5 sessions 2 |
| B. Relative strength | 15 | 20-day outperformance vs Nifty: >3 pts 7, 1–3 pts 5, 0–1 pts 2; 60-day: >5 pts 8, 2–5 pts 6, 0–2 pts 3 |
| C. Breakout quality | 15 | close above prior 20-session high 7, at least 0.1 ATR beyond it 3, close in the top 25% of the bar 3, entry within 0.5 ATR of the level 2 |
| D. Volume and liquidity | 12 | volume ratio ≥2.0 8, ≥1.5 6, ≥1.2 3; sufficient 20-day traded value and volume 2; healthy expansion (1.2–3.0x, not a one-off spike) 2 |
| E. Momentum | 12 | RSI inside the RSI filter band (50–80) 3, ADX at or above the ADX filter (20, rising not required) 3, +DI > -DI 3, MACD above signal with a positive histogram 3 |
| F. Setup quality | 16 | base volatility contraction (ATR before the signal bar) 4, base-volume contraction 3, close near the high 3, entry ≤3% beyond the level 3, entry ≤8% above EMA20 3 |
| G. Reward-to-risk | 10 | ≥3.0R 10, ≥2.5R 9, ≥2.2R 8, ≥2.0R 6 |

The **SELL** score uses mirrored evidence and is never `100 − buyScore`: close below the EMAs,
EMA20 below EMA50, falling averages, underperformance, a close below the prior 20-session low,
volume on the breakdown, RSI 32–48, -DI above +DI and MACD below signal.

### Mandatory filters (all must pass)

1. Valid, sufficient completed daily history.
2. Liquidity (20-session average traded value and volume).
3. BUY: close above EMA50 and EMA200. SELL: close below both.
4. BUY: positive 20-day relative strength vs Nifty. SELL: negative.
5. BUY: close above the prior 20-session high. SELL: close below the prior 20-session low.
6. Volume at least 1.5x the 20-session average.
7. ATR between 1% and 8% of the close (a stock that is too quiet cannot reach the target;
   a stock that is too wild makes the stop a coin flip). Configurable in Settings.
8. BUY: RSI 50–80. SELL: RSI 25–50.
9. ADX at least 20.
10. BUY: +DI above -DI. SELL: -DI above +DI.
11. Reward-to-risk at least 2.0R on the planned entry and structure stop.
12. Market regime: BUY is blocked in a strongly bearish Nifty regime, SELL in a strongly bullish
    one. A strict option requires Nifty to be fully bullish for buys and fully bearish for sells.
13. Optional sector filter (off by default; shown as context).

Every failed filter is stored on the result and shown on the detail screen.

### 1H entry confirmation (20 points)

| Condition | Points |
| --- | ---: |
| Price above EMA20 and EMA50 with EMA20 rising (inverse for SELL) | 5 |
| RSI 52–70 for BUY, 30–48 for SELL | 3 |
| ADX ≥20 and rising with the correct DI direction | 4 |
| MACD aligned with the trade direction | 3 |
| Breakout continuation or a successful retest of the daily level | 3 |
| Volume vs the same time-of-day slot over prior sessions | 2 |

* Only **completed** 1H candles are used.
* A strong signal needs **15/20** on the last completed 1H candle, plus the daily filters still
  valid. The EMA and price-action checks earn points inside the 20; they are not a second gate.
* When the confirmed entry is used, the plan is repriced from that executable 1H close and the
  reward-to-risk ratio is checked again.
* Hourly volume is compared with the same hour over previous sessions, never with a whole-day
  average.
* Hourly data is fetched only for names that already passed the daily filters, so a scan pays for
  a few hourly requests, not 120.

### Classification

| Daily score | Class |
| --- | --- |
| 80–100 | Strong candidate (needs all filters and 1H confirmation) |
| 70–79 | Watchlist |
| 60–69 | Weak candidate → shown as NO TRADE |
| Below 60 | Reject |

Statuses in the UI: **STRONG BUY**, **BUY WATCHLIST**, **STRONG SELL / EXIT**,
**SELL WATCHLIST**, **NO TRADE**.

A bearish signal is an **exit, reduce or avoid** view for cash holdings. It is not an instruction
to short in the NSE cash delivery segment.

### Entry, stop and targets

* Entry = next executable price: the last completed 1H close after confirmation (daily close when
  the 1H confirmation is switched off).
* Stop = beyond the recent swing low/high **and** the broken level, plus a 0.5 ATR buffer.
  The setup is rejected when the stop is wider than `maxStopDistancePct` (default 10%).
* Target 1 = the nearest major 120-session resistance/support, or a 1.5x measured move when no
  level is available. Target 2 = one extra R beyond Target 1.
* Reward-to-risk is always measured on Target 1. A setup below 2.0R never qualifies.
* Maximum holding period: 10 sessions (configurable).

### Risk and position sizing

* Risk per trade: 0.5% of account equity.
* Maximum open positions: 3. Maximum combined open risk: 1.5%.
* `Quantity = floor(equity × risk% / |entry − stop|)`. The score never changes the size.
* Estimated costs: brokerage, STT (sell side), exchange and SEBI charges, GST, stamp duty and
  slippage. All are configurable in Settings.
* The app reports the size and the rupee risk; it does not place orders.

### Market and sector context

* Market regime comes from Nifty close versus EMA20/EMA50: bullish, bearish or neutral. It is
  stored with every signal and every backtest trade.
* Market breadth is the percentage of the scanned universe above its EMA50. It is context, not a
  mandatory filter.
* Sector strength is the 20-session return of the sector index minus Nifty. It is shown on the
  detail screen and can be switched to a filter after backtesting. Sector index histories are
  cached in memory for six hours.

## 4. Caching and failure handling

* Daily candles are cached per symbol for up to 6 hours (Settings → Clear cache).
* Hourly candles are kept in memory for the session (6 hours).
* Quotes are refreshed on demand; the dashboard shows the actual quote age, never "live".
* Expired tokens (−8/−15/−16/−17 or HTTP 401) mark the app disconnected and prompt re-login.
* HTTP 429/5xx and network errors are retried with exponential backoff (3 attempts), then reported.
* A failing symbol is skipped, listed in the run's error map, and does not abort the scan.
* No prices, candles, scores or results are hardcoded anywhere.

## 5. Backtesting

The backtester is mandatory before any performance claim. It supports three strategies on the same
candles:

* **A** — the previous daily score with legacy weights.
* **B** — the V4 daily score with mandatory filters.
* **C** — V4 daily score plus the 1H entry confirmation.

```bash
dart run tool/backtest.dart --token=$FYERS_ACCESS_TOKEN --days=1500 --with-1h
```

How the replay works:

* every decision uses only candles up to that bar;
* entries fill at the **next bar's open** (the first executable price after the close), never at
  the signal close;
* the stop is checked before the target when both are touched on one bar;
* gaps through a stop fill at the open;
* after Target 1 the stop trails by `trailingAtrMultiple × ATR`;
* one open position per symbol, `maxOpenPositions` overall, and combined open risk capped at
  `maxPortfolioRiskPct`;
* position size is recomputed from the live equity at each entry;
* brokerage, STT, exchange/SEBI charges, GST, stamp duty and slippage are charged per trade;
* the first 80% of trades are reported as in-sample and the last 20% as out-of-sample;
* results are also grouped by market regime and sector.

Reported metrics include total trades, wins, losses, win rate, average win and loss in R, average
planned R:R, net expectancy per trade, profit factor, maximum drawdown, longest losing streak,
average holding period, net return after costs, and the in-sample/out-of-sample split.

**The repository contains no performance numbers.** A backtest needs a valid FYERS token and real
history. Nothing here claims a win rate, accuracy or profit.

### Data limits of the backtest

* FYERS history through this app covers roughly 400 days by default; pass `--days=` for more where
  the plan allows. Five years may need a paid plan or an external data source.
* Strategy C needs hourly history. The tool fetches it for `--hourly-days` (default 120), so its
  trade sample is shorter than A and B. When no hourly data is supplied, the tool says that
  Strategy C was **not evaluated** instead of reporting zero trades.
* Survivorship bias is not removed: only symbols that trade today can be fetched from FYERS.
* Costs, slippage and taxes are modelled; partial fills and real broker behaviour are not.

## 6. Tests

```bash
flutter analyze
flutter test
```

Covered: EMA/RSI/ATR/ADX maths, V4 point totals, every BUY block, mirrored SELL blocks, mandatory
filter failures, classification with and without 1H confirmation, structure stop and target
rejection, reward-to-risk bands, position sizing, transaction costs, hourly candle cleaning and
the 1H gate, candle cleaning and staleness, backtest entries at the next open, cost application
and the missing-hourly-data path.

## 7. Deliberately out of scope

Order placement, auto-buy/auto-sell, portfolio tracking, notifications, advanced charting, AI
advice and multi-user accounts. If trading were ever added it would need a separate FYERS app with
order permission, server-side order-intent validation, explicit confirmation per order,
rate-limit and idempotency handling, audit logging and a second security review. None of that is
implemented here.

## Disclaimer

Educational analysis tool, not investment advice. Bearish results describe exit-watch setups for
existing holdings, not a recommendation to short. Verify every level before acting.
