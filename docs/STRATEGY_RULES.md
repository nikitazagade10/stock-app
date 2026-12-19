# NSE Swing Scanner V6 — Stock Find Rules and Formula

This is the rule set the app uses. The code is the source of truth:
`lib/scanner/score_calculator.dart`, `lib/scanner/strategy_weights.dart`,
`lib/scanner/indicator_calculator.dart`, `lib/scanner/hourly_confirmation.dart`,
`lib/models/scanner_settings.dart`.

V6 changes the rules from V5. It does not change the indicator formulas.

## 1. What the scanner looks at

- Market: NSE cash, top 250 most liquid symbols
- Main timeframe: Daily candles only
- Entry check: 1H candles
- Setup types: Breakout and pullback
- Benchmark: Nifty 50
- Daily history needed: 220 completed candles
- Benchmark history needed: 65 completed candles
- Oldest usable candle: 4 days
- Session timing: Today's candle is dropped until 15:30 IST

A signal uses only completed candles. The 20-day high/low, the volume average
and the ATR base leave out the signal bar. This stops look-ahead.

## 2. Indicators

- EMA: 20, 50, 200
- EMA slope: 5 sessions
- RSI: 14, Wilder
- MACD: 12 / 26 / 9
- ADX / +DI / -DI: 14, Wilder
- ATR: 14, Wilder
- Breakout window: 20 sessions (prior high / low)
- Volume average: 20 sessions
- Relative strength: 20 sessions and 60 sessions vs Nifty
- Swing (stop): 5 sessions
- Structure (target): 120 sessions

Formulas:

- EMA: `EMA = (close - EMA_prev) x 2/(n+1) + EMA_prev`, seeded with a simple average.
- RSI: `RSI = 100 - 100/(1 + avgGain/avgLoss)`, Wilder smoothing.
- ATR: Wilder smoothing of true range, `TR = max(high-low, |high-prevClose|, |low-prevClose|)`.
- Relative strength: `RS = stock % change - Nifty % change` (percentage points).
- Relative volume: `signal volume / average volume of the 20 sessions before it`.
- ATR %: `ATR / close x 100`.
- Extension beyond level: `(close - prior 20-day high) / prior high x 100`.
- Close location: `(close - low) / (high - low)`, clamped 0 to 1.
- EMA distance: `(close - EMA20) / EMA20 x 100`, and the same for EMA50.
- Average traded value: `average of close x volume over 20 sessions`.

## 3. Daily score — 100 points

`Score = A + B + C + D + E + F`. The SELL score is built from the same blocks
with the mirror conditions. It is never `100 - BUY`.

Each band is exclusive. Only the highest band the value reaches applies.

### A. Trend — 25 points

- Close above EMA20: 4
- Close above EMA50: 5
- Close above EMA200: 4
- EMA20 above EMA50: 5
- EMA50 rising over 5 sessions: 3
- EMA20 rising over 5 sessions: 4

SELL uses the mirror: close below EMA20/EMA50/EMA200, EMA20 below EMA50,
EMA50 falling, EMA20 falling.

### B. Relative strength vs Nifty — 15 points

20-session RS:

- > 3 pts: 7
- > 1 pt: 5
- > 0: 2
- <= 0: 0

60-session RS:

- > 5 pts: 8
- > 2 pts: 6
- > 0: 3
- <= 0: 0

SELL uses the same bands with negative values: RS20 < -3: 7, < -1: 5, < 0: 2;
RS60 < -5: 8, < -2: 6, < 0: 3.

### C. Setup quality — 20 points

Score the breakout and the pullback separately. Use the higher score.
Record the setup type of the higher score.

Breakout setup:

- Close above the previous 20-day high: 8
- Close within 3% of the previous 20-day high: 6
- Close in the upper 30% of the bar range (close location >= 0.70): 6

Pullback setup:

- Price above EMA50: 6
- Price within 1% of EMA20, or 1.5% of EMA50: 6
- Bullish reversal candle near EMA20 or EMA50: 8

The bullish reversal candle is a bar that closes above its open, closes in the
upper half of its range, and trades within 2% of EMA20 or EMA50. The SELL side
mirrors every condition.

### D. Volume and liquidity — 10 points

- Relative volume >= 1.5: 6
- Relative volume >= 1.2: 4
- Relative volume > 1.0: 2
- Relative volume <= 1.0: 0
- Liquidity filter passes: 2
- Volume higher than the previous session: 2

Volume is no longer a hard filter. It gives points only. SELL mirrors the
same bands.

### E. Momentum — 15 points

- RSI between 50 and 70: 4
- RSI between 45 and 50, or between 70 and 75: 2
- RSI outside 45 to 75: 0
- ADX >= 18: 3
- ADX between 15 and 18: 2
- ADX below 15: 0
- +DI > -DI: 3
- MACD above signal, or MACD histogram improving: 3
- RSI higher than the previous session: 2

SELL uses RSI 30-50: 4, RSI 25-30 or 50-55: 2, -DI above +DI, MACD below
signal or histogram improving, and RSI falling.

### F. Reward-to-risk — 15 points

Reward-to-risk is taken from Target 1 (see section 5):

- >= 3.0R: 10
- >= 2.5R: 8
- >= 2.0R: 6
- >= 1.5R: 3
- < 1.5R: 0 (trade rejected)

Stop distance:

- <= 5%: 5
- <= 7%: 3
- <= 10%: 1
- > 10%: 0

Maximum 15 points.

## 4. Mandatory filters

All must pass. A high score cannot bypass a filter. Every failed filter is
recorded separately.

Data and market checks:

1. Nifty must not be strongly bearish.

Core BUY filters:

2. Close above EMA50.
3. Close above EMA200.
4. 20-session relative strength above Nifty > 0.
5. ATR between 1.5% and 7% of the close.
6. 20-day average traded value at least Rs 5 crore.
7. 20-day average volume at least 1,00,000 shares.
8. Stop distance not more than 12% of the entry.
9. Reward-to-risk at least 1.5R, checked before and after 1H confirmation.

Not mandatory: RSI band, ADX, DI direction, relative volume, and the previous
20-day high. These give score points only. Both breakout and pullback setups
are allowed.

SELL mirrors the checks: close below EMA50 and EMA200, RS20 < 0, ATR 1.5-7%,
liquidity, stop distance <= 12%, RR >= 1.5R, Nifty not strongly bullish.

## 5. Entry, stop and target

BUY signal is found on a completed daily bar.

Daily plan, before 1H confirmation:

- Entry (BUY) = next tradable price above the signal bar high.
- Entry (SELL) = next tradable price below the signal bar low.
- Stop (BUY) = nearest 5-session swing low - 0.5 x ATR.
- Stop (SELL) = nearest 5-session swing high + 0.5 x ATR.
- The 20-day high is never used as a swing-low stop.
- Risk = `|entry - stop|`. Reject if risk <= 0 or risk > 12% of entry.

Target 1 (BUY):

- Find the nearest 120-session structure high above the entry. Use only
  completed bars before the signal bar. Add a 0.1% buffer.
- If that high exists and is at least `entry + 2 x risk`, Target 1 = that high.
- Else Target 1 = `entry + 2 x risk`.
- Cap: Target 1 = `min(Target 1, entry + 6 x risk)`.
- SELL is the mirror: nearest 120-session low below entry, floor `entry - 2R`,
  cap `entry - 6R`.

Target 2 = `entry + 3R` (SELL: `entry - 3R`).
Reward-to-risk = `|Target 1 - entry| / |entry - stop|`.

1H confirmation and final entry:

- The daily signal is known after 15:30 IST.
- Run the 1H check on the first completed 1H bar of the NEXT session.
- If the 1H score is below the gate, skip the trade.
- Else the final entry is the close of that 1H bar.
- The stop does not change. Recompute risk and Target 1 with the new entry,
  using the Target 1 rules above.
- Skip the trade if risk <= 0, risk > 12% of final entry, or RR < 1.5R.

## 6. 1H entry confirmation — 20 points

Needs at least 60 completed 1H candles. Gate: 8 of 20 points.

Use the first completed 1H bar of the session after the signal day. Do not
use any 1H bar from the signal day as the entry.

- EMA9 above EMA20: 3 (SELL: below)
- Price above EMA20: 2 (SELL: below)
- RSI 50-72: 3 (SELL: 28-50)
- ADX >= 15: 2
- DI direction: 2 (+DI > -DI; SELL: -DI > +DI)
- MACD above signal, or histogram improving: 3 (SELL: mirror)
- Higher low than the last 1H bar, or a bullish candle: 3 (SELL: mirror)
- Volume >= 0.8x the average of the same time-of-day slot: 2

The 1H score is a gate. It is never added to the daily score.

## 7. Signal labels

- 78-100, all filters pass, 1H >= 8: Strong candidate
- 68-77, all filters pass, 1H >= 8: Candidate
- 62-67, or filters pass but 1H < 8: Watchlist
- 50-61: Not a signal yet
- Below 50: No trade

A watchlist or a developing setup is not a buy signal. A Strong candidate or
Candidate is only valid after the 1H confirmation passes and the final RR
check passes.

## 8. Market trend filter

Use Nifty 50 daily data:

- Close above EMA20 and EMA50 = bullish market.
- Close above EMA50 but below EMA20 = cautious market.
- Close below EMA20 and EMA50 = bearish market.

No new BUY while Nifty is strongly bearish. No SELL while it is strongly
bullish.

## 9. Sell / exit rules

The SELL score is built independently. It is never `100 - BUY`. It uses close
below EMA20/EMA50, EMA20 below EMA50, RSI below 50, -DI above +DI, MACD below
signal, a break of the previous 20-day low, and weak relative strength.

A SELL signal is exit / avoid information only. The app cannot place an order.

## 10. Risk and position size

- Risk per trade = 0.5% of equity.
- Quantity = `floor((equity x 0.005) / risk per share)`.
- Risk per share = `|final entry - stop|`.
- Because size shrinks when the stop is wide, the stop distance cap is 12%.
  It is a sanity limit, not the main risk control.
- Maximum 3 open positions and 1.5% combined open risk.
- Maximum hold = 10 sessions.
- Trailing stop = 2 x ATR.

## 11. Scanner output

Each card shows: symbol, price, daily BUY and SELL scores, 1H score, setup type
(Breakout / Pullback), RS20, RS60, RSI, ADX, relative volume, ATR %, entry,
stop, stop distance %, Target 1, Target 2, reward-to-risk after 1H
confirmation, quantity, position value, status and the failed checks.

## 12. Technical rules

- At least 220 completed daily candles before a score.
- At least 60 completed 1H candles before the 1H score.
- Completed candles only. No forming bar.
- The signal bar is excluded from the 20-day high/low, the volume average,
  the ATR base and the 120-session structure level.
- Nifty 50 is the relative-strength benchmark.
- No look-ahead: daily signal after 15:30 IST, 1H check on the next session,
  entry at the close of its first completed 1H bar.
- Backtest: fill at that 1H close. If 1H data is missing, skip the trade.
  Do not fill at the daily close or the signal day's 1H close.
- Trade exit in the backtest: stop, Target 1, or the close of the 10th
  session after entry, whichever comes first.
- Every failed mandatory filter is recorded separately.
- One signal per stock and setup.

## 13. How to check the result

Run on real NSE data:

```
dart run tool/backtest.dart --days=1500 --with-1h
```

It reports win rate, average R, profit factor, maximum drawdown and the first
80% versus the last 20% of trades. These numbers come from real data only. The
app does not show a win rate, and this file makes no claim about profit.

A setting is accepted only if:

- It has at least 30 trades in each half.
- The last 20% is not much worse than the first 80%.
- Average R is positive in both halves.

Change one group of settings at a time. Do not change filters and score bands
in the same run.

## 14. Changes from V5

1. Universe: top 120 -> top 250 symbols.
2. Mandatory filters: 13 -> 9 checks. RSI, ADX, DI and relative volume are now
   score points only. The previous 20-day high is still not mandatory.
3. ATR filter: 1-8% -> 1.5-7%.
4. Stop distance cap: 10% -> 12%. Position size already limits the rupee risk.
5. Target 1: the nearest structure high is used only if it is at least 2R.
   Else use `entry + 2R`. Cap stays at 6R.
6. 1H check now runs on the first completed 1H bar of the next session. Entry
   is the close of that bar. Risk, Target 1 and RR are recomputed after it.
7. RR hard floor is 1.5R, checked before and after 1H confirmation.
8. 1H gate: 10/20 -> 8/20.
9. Score bands now match the filters: RSI 45-50 and ADX 15-18 give points.
10. Labels: 80/70/65 -> 78/68/62.
