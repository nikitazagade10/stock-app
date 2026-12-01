# Swing Scanner — NSE swing-trade detection (Flutter)

An **analysis-only** Flutter app that scans NSE cash-market stocks with daily candles and
explains every result with a transparent 100-point score.

**It cannot trade.** There is no order endpoint, no auto-buy and no auto-sell anywhere in the
code. A score is a ranking of how well a stock matches the configured rules — not a probability
or a promise of profit.

```
lib/                  Flutter app (Dart, Provider state, Material UI)
  main.dart           dependency wiring
  app.dart            four-tab shell
  config/             compile-time configuration (--dart-define)
  models/             Stock, Candle, ScanResult, ScannerSettings
  services/           FYERS auth, FYERS market data, secure token, local storage
  repositories/       market data + caching + scan orchestration, watchlist
  scanner/            indicators, score calculator, scanner rules
  screens/            Dashboard, Buy & Sell, Watch List, Settings, stock detail
  widgets/            stock card, score breakdown, status views
  state/              AppState (ChangeNotifier) shared by the four tabs
test/                 indicator, scoring and scanner unit tests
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
| `FYERS_REDIRECT_URL` | Exact redirect URL registered in the FYERS dashboard. Default `swingscanner://fyers-callback` (app deep link, no copy-paste). |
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

The app posts the auth code and expects JSON back:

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
clients. (Personal builds can skip the backend by supplying `FYERS_APP_SECRET`; that path
computes the hash inside the app and is explicitly unsafe for distribution.)

### Redirect URL to register

Register this **exact** value as the Redirect URL of your FYERS app in the FYERS API dashboard:

```
https://trade.fyers.in/api-login/redirect-uri/index.html
```

The app shows the same value in **Settings → FYERS connection → Register in FYERS**, with a copy
button. It must match the value the app is built with — the default is now this HTTPS URL (overridden with
`--dart-define=FYERS_REDIRECT_URL=...` if needed). This is where FYERS sends the browser **after** a
successful sign-in, so it only ever carries the short-lived `auth_code` and `state`, never an access token.

The app still finishes the login by reopening through its own deep link. FYERS hands the browser to the
HTTPS redirect above, and the app then needs that page to send the browser back to the app itself:

```
swingscanner://fyers-callback?auth_code=…&state=…
```

The easiest path is when the FYERS dashboard allows a second registered redirect: register the HTTPS URL
above and also register `swingscanner://fyers-callback`, so after login FYERS can send the browser straight
to the app. If the dashboard only allows one redirect, see the bridge section below; the app still finishes
the login by itself.

Platform wiring for the callback already in this project:

* **Android** — `android/app/src/main/AndroidManifest.xml` declares the `VIEW`/`BROWSABLE`
  intent-filter for scheme `swingscanner` / host `fyers-callback`, keeps `launchMode="singleTop"`, and sets
  `flutter_deeplinking_enabled=false` so `app_links` (not Flutter's own handler) receives the link.
* **iOS** — `ios/Runner/Info.plist` declares `CFBundleURLTypes` → `CFBundleURLSchemes` → `swingscanner`,
  so the link reopens the app on iPhone/iPad.

### Sign-in flow in the app

1. Settings → **Connect FYERS**: the app creates a random OAuth `state`, stores it locally, and
   opens the FYERS login page in your browser.
2. You sign in with FYERS. FYERS redirects the browser to the registered redirect URL
   (`https://trade.fyers.in/api-login/redirect-uri/index.html` by default), carrying the short-lived
   `auth_code` and `state`. The operating system / that redirect page then reopens the app on its deep
   link — no manual step — so the app receives
   `swingscanner://fyers-callback?auth_code=…&state=…` and the OS reopens the app on that link.
3. The app verifies `state`, exchanges the single-use `auth_code` (through your backend, or the
   personal-build hash), and stores the access token in the platform keychain / keystore.
4. Settings shows **Waiting for FYERS to return you to the app…** meanwhile, with **Enter code
   manually** and **Cancel** as fallbacks if a browser refuses to hand the link back.

Only a short-lived, single-use `auth_code` travels in the link, never an access token or the app
secret. A custom scheme can be claimed by another app on the device, which is why the token
exchange happens after the redirect and the `state` is always verified.

FYERS access tokens expire daily at **06:30 IST**; a token created before that boundary is treated
as expired and the app asks you to connect again.

### Secret ID in Settings (no rebuild)

Instead of passing `FYERS_APP_SECRET` on the command line, open **Settings → Secret ID**, paste
the app id and the secret from *FYERS dashboard → My API apps → your app → Secret ID*, and tap
**Save Secret ID**. Both values are stored in the phone's keystore / keychain (the same place as
the access token), and the saved values override the `--dart-define` ones. **Remove** drops them
and falls back to the build configuration.

* Nothing is written to the APK, to `shared_preferences` or to this repository.
* A secret on the device is still a secret on the device: use it only on a phone you control. For
  anything you install on someone else's phone, use the backend exchange instead — the fields are
  disabled when `AUTH_BACKEND_BASE_URL` is set.
* The app id must look like `SP12345-100`; saving a different app id invalidates the stored access
  token, which is exactly what you want after switching FYERS apps.

### FYERS redirects to the HTTPS URL above — forward it to the app

`https://trade.fyers.in/api-login/redirect-uri/index.html` is where FYERS sends the browser after a
successful sign-in. FYERS can pass `auth_code` and `state` there. That page has to send the browser back
to this app so the app can verify `state` and exchange the code for an access token.

The usual approaches, in order of simplicity:

1. **FYERS allows two registered redirect URLs.** After registering the HTTPS URL above, also register
   `swingscanner://fyers-callback` as a second redirect. FYERS can then send the browser straight to the app
   after login, with no bridge page needed. Confirm in your dashboard whether a single app supports multiple
   redirect URLs.

2. **The FYERS redirect page can link out to the app.** If the dashboard lets you edit the page at that URL,
   add a link or a JavaScript redirect that reads `auth_code` and `state` and navigates the browser to

   ```
   swingscanner://fyers-callback?auth_code=<auth_code>&state=<state>
   ```

   so the app receives the code directly. Only do this when the page is ours to control (for example a page
   we host on our own backend), never a page owned by FYERS.

3. **FYERS only allows one redirect URL and the page is not ours.** Use the backend-bridge route: keep the
   HTTPS URL registered, let the app open the FYERS login through that HTTPS URL, then run a small server route
   at that HTTPS URL that reads `auth_code` and `state` and redirects the browser to our deep link:

   ```js
   // Node/Hono example
   app.get('/fyers/callback', (c) => {
     const code = c.req.query('auth_code');
     const state = c.req.query('state');
     if (!code) {
       return c.html(`<script>location.href='swingscanner://fyers-callback?error=missing_code'</script>`);\r
     }
     return c.redirect(`swingscanner://fyers-callback?auth_code=${encodeURIComponent(code)}&state=${encodeURIComponent(state ?? '')}`, 302);
   });
   ```

   Build with `--dart-define=FYERS_REDIRECT_URL=https://YOUR-BACKEND/fyers/callback`. The app still
   finishes the login by itself.

Only documented FYERS v3 endpoints are used: `/api/v3/generate-authcode`, `/api/v3/validate-authcode`,
   `/data/history`, `/data/quotes`, `/data/marketStatus`, and the public NSE cash symbol master `NSE_CM.csv`.
   Calls use `Authorization: app_id:access_token`, are chunked (daily history ≤ 350 days per request,
   quotes ≤ 50 symbols per request) and retried with bounded backoff on 429/5xx only.
   
Only the documented FYERS v3 endpoints are used:
`/api/v3/generate-authcode`, `/api/v3/validate-authcode`, `/data/history`, `/data/quotes`,
`/data/marketStatus`, and the public NSE cash symbol master `NSE_CM.csv`.
Calls use `Authorization: app_id:access_token`, are chunked (daily history ≤ 350 days per
request, quotes ≤ 50 symbols per request) and retried with bounded backoff on 429/5xx only.

## 3. What each tab shows

* **Dashboard** — market open/closed (when the permission allows), Nifty 50 trend filter,
  strong-buy and strong-sell counts, last scan time, quote age, connection status, Refresh Scan.
* **Buy & Sell List** — segmented Strong Buy / Strong Sell lists. Each card shows symbol, company,
  last price, daily change, score /100, the factors that passed and the signal timestamp. Tapping
  opens the detail view (factors, rationale, entry/stop/target, indicator values).
* **Watch List** — add/remove FYERS symbols by hand, stored on the device; every scan also scores
  the watched symbols so price, change and score stay current.
* **Settings** — FYERS connection, all thresholds, scan universe, data tools, Restore Defaults,
  and inline validation messages for invalid values.

## 4. Scoring (100 points)

All inputs are daily candles. The **current, still-forming candle is dropped**, and breakout
levels, volume averages and swings are computed only from candles **before** the signal candle
(no look-ahead bias).

| Factor | Max | Points | Condition |
| --- | --- | --- | --- |
| Trend | 25 | 7 / 7 / 6 / 5 | close above EMA20 / EMA50 / EMA200, EMA50 higher than 5 sessions ago |
| Relative strength | 20 | 10 + 10 | stock return − Nifty return over 20 sessions > 0, same over 60 sessions > 0 |
| Breakout | 20 | 20 / 12 | close above the highest high of the prior 20 sessions; 12 when within 0.5% of it |
| Volume | 15 | 15 / 8 | signal volume ≥ 1.5× the 20-session average (before the signal day); 8 when ≥ average |
| Momentum | 10 | 4 / 3 / 3 | RSI(14) inside 50–75, MACD(12,26,9) line above signal, ADX(14) ≥ 25 |
| Risk/reward | 10 | 10 / 7 / 3 | ≥ 1.5× the minimum R:R, ≥ the minimum, or any valid setup |

The **sell** score is computed independently with mirrored evidence (close below the EMAs, EMA50
falling, underperformance, close below the prior 20-day low, MACD below signal, bearish RSI band
25–50). It is never `100 − buyScore`.

Indicator definitions: EMA is SMA-seeded with `k = 2/(n+1)`; RSI, ADX/±DI and ATR(14) use Wilder
smoothing; MACD is EMA12 − EMA26 with a 9-period EMA signal.

### Strong-buy gates (all must hold)

1. Nifty 50 filter passes (if enabled): Nifty close > EMA20 and EMA20 > EMA50.
2. Trend fully bullish (25/25).
3. Relative strength positive over both lookbacks (20/20).
4. Close above the prior 20-session high.
5. Volume ≥ the configured multiple of the 20-session average.
6. Momentum supportive: RSI inside the configured band and ADX ≥ threshold. (MACD confirmation
   adds 3 points but is not a hard gate, because a trending stock can sit exactly at MACD = signal.)
7. Reward-to-risk ≥ the configured minimum.
8. Score ≥ the configured minimum (default 75).

Strong-sell gates mirror all of the above. Otherwise the stock appears as a "watch" result with
the failed conditions listed, or as **Insufficient data** / **Stale data**.

### Indicative setup

* **Entry** = the signal close.
* **Stop** = 0.5 × ATR14 beyond the broken breakout/breakdown level, clamped to 0.5–2.0 × ATR14.
* **Target** = entry ± 1.5 × the prior 20-session range (measured move).
* Setups whose risk exceeds 10% of the entry price are rejected (no valid setup).

### Data sufficiency and freshness

A symbol needs `max(EMA200, 60, breakout window, MACD warm-up, ADX×2) + 20` completed candles —
**220** with the defaults. The session day is evaluated in IST: today's candle is ignored while
the market is open and is used normally after the 15:30 IST close. Missing history → *Insufficient data*; a last session older than
`maxStaleDays` (default 4) → *Stale data*. Neither produces a strong signal. Corporate actions and
exchange holidays are not modelled: FYERS daily candles are used as delivered and the staleness
check prevents using an old session as a fresh signal.

## 5. Caching and failure handling

* Daily candles are cached per symbol for up to 6 hours (Settings → Clear cache).
* Quotes are refreshed on demand; the dashboard shows the actual quote age, never "live".
* Expired tokens (−8/−15/−16/−17 or HTTP 401) mark the app disconnected and prompt re-login.
* HTTP 429/5xx and network errors are retried with exponential backoff (3 attempts), then reported.
* A failing symbol is skipped, listed under the dashboard summary, and does not abort the scan.
* No prices, candles, scores or results are hardcoded anywhere.

## 6. Tests

```bash
flutter analyze     # no issues
flutter test        # 28 tests
```

Covered: EMA/RSI/ATR/ADX/percent-return maths against hand-computed values, trend/volume/breakout
factors, trigger vs no-trigger breakout, stop/target clamping, insufficient data, stale data,
candle cleaning (forming candle, duplicates, invalid rows), the market-filter gate and the minimum
score gate.

## 7. FYERS limitations and decisions to confirm

* **Auth exchange needs a server.** FYERS requires the app secret to compute `appIdHash`, so a
  distributed build needs the small backend described above. Confirm you are happy running one.

   * **App type.** The flow here targets an *individual* FYERS app (one account). Supporting multiple FYERS
   users needs a third-party app type plus per-user server-side tokens; the current credential model cannot be
   shared across users.
   
* **Market status** depends on the granted permission; when unavailable the dashboard says
  "Status unavailable" instead of guessing.
* **Rate limits** depend on your FYERS plan. The default universe is 30 symbols, which is a few
  dozen history requests per scan; a larger universe needs a paid plan or a server-side cache.
* **Adjusted prices** are used only if FYERS returns them; otherwise signals can be distorted
  around splits/bonuses.
* **Nifty 50** is requested as `NSE:NIFTY50-INDEX`. If your permission set cannot read the index,
  the market filter and relative strength cannot be computed — the app reports that instead of
  inventing a benchmark.

## 8. Deliberately out of scope

Order placement, auto-buy/auto-sell, portfolio tracking, backtesting, notifications, complex
charting, AI advice, multi-user accounts. If trading were ever added: it would need a separate
FYERS app with order permission, server-side order intent validation, explicit user confirmation
per order, rate-limit and idempotency handling, audit logging, and a second security review. None
of that is implemented here.

## Disclaimer

Educational analysis tool, not investment advice. Bearish results describe exit-watch setups for
existing holdings, not a recommendation to short. Verify every level before acting.
