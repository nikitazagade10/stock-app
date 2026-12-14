# NSE Swing Scanner V5 — Stock Find Rules and Formula

This is the rule set the app uses. The code is the source of truth:
`lib/scanner/score_calculator.dart`, `lib/scanner/strategy_weights.dart`,
`lib/scanner/indicator_calculator.dart`, `lib/scanner/hourly_confirmation.dart`,
`lib/models/scanner_settings.dart`.

## 1. What the scanner looks at

| Item | Value |
|---|---|
| Market | NSE cash, top 120 most liquid symbols |
| Main timeframe | Daily candles only |
| Entry check | 1H candles |
| Setup types | Breakout and pullback |
| Benchmark | Nifty 50 |
| Daily history needed | 220 completed candles |
| Benchmark history needed | 65 completed candles |
| Oldest usable candle | 4 days |
| Session timing | Today's candle is dropped until 15:30 IST |

A signal uses only completed candles. The 20-day high/low, the volume average
and the ATR base leave out the signal bar. This stops look-ahead.

## 2. Indicators

| Indicator | Setting |
|---|---|
| EMA | 20, 50, 200 |
| EMA slope | 5 sessions |
| RSI | 14, Wilder |
| MACD | 12 / 26 / 9 |
| ADX / +DI / −DI | 14, Wilder |
| ATR | 14, Wilder |
| Breakout window | 20 sessions (prior high / low) |
| Volume average | 20 sessions |
| Relative strength | 20 sessions and 60 sessions vs Nifty |
| Swing (stop) | 5 sessions |
| Structure (target) | 120 sessions |

Formulas:

- EMA: `EMA = (close − EMA_prev) × 2/(n+1) + EMA_prev`, seeded with a simple average.
- RSI: `RSI = 100 − 100/(1 + avgGain/avgLoss)`, Wilder smoothing.
- ATR: Wilder smoothing of true range, `TR = max(high−low, |high−prevClose|, |low−prevClose|)`.
- Relative strength: `RS = stock % change − Nifty % change` (percentage points).
- Relative volume: `signal volume / average volume of the 20 sessions before it`.
- ATR %: `ATR / close × 100`.
- Extension beyond level: `(close − prior 20-day high) / prior high × 100`.
- Close location: `(close − low) / (high − low)`, clamped 0 to 1.
- EMA distance: `(close − EMA20) / EMA20 × 100`, and the same for EMA50.
- Average traded value: `average of close × volume over 20 sessions`.

## 3. Daily score — 100 points

`Score = A + B + C + D + E + F`. The SELL score is built from the same blocks
with the mirror conditions. It is never `100 − BUY`.

### A. Trend — 25 points
| Condition | Points |
|---|---|
| Close above EMA20 | 4 |
| Close above EMA50 | 5 |
| Close above EMA200 | 4 |
| EMA20 above EMA50 | 5 |
| EMA50 rising over 5 sessions | 3 |
| EMA20 rising over 5 sessions | 4 |

### B. Relative strength vs Nifty — 15 points
| 20-session RS | Points | 60-session RS | Points |
|---|---|---|---|
| > 3 pts | 7 | > 5 pts | 8 |
| > 1 pt | 5 | > 2 pts | 6 |
| > 0 | 2 | > 0 | 3 |
| ≤ 0 | 0 | ≤ 0 | 0 |

Only the highest band of each column applies. SELL uses the same bands with
negative values.

### C. Setup quality — 20 points

Score the breakout and the pullback separately. Use the higher score.

**Breakout setup**
| Condition | Points |
|---|---|
| Close above the previous 20-day high | 8 |
| Close within 3% of the previous 20-day high | 6 |
| Close in the upper 30% of the bar range (close location ≥ 0.70) | 6 |

**Pullback setup**
| Condition | Points |
|---|---|
| Price above EMA50 | 6 |
| Price within 1% of EMA20, or 1.5% of EMA50 | 6 |
| Bullish reversal candle near EMA20 or EMA50 | 8 |

The bullish reversal candle is a bar that closes above its open, closes in the
upper half of its range, and trades within 2% of EMA20 or EMA50. The SELL side
mirrors every condition.

### D. Volume and liquidity — 10 points
| Condition | Points |
|---|---|
| Relative volume ≥ 1.5 | 6 |
| Relative volume ≥ 1.2 | 4 |
| Liquidity filter passes | 2 |
| Volume higher than the previous session | 2 |

### E. Momentum — 15 points
| Condition | Points |
|---|---|
| RSI between 50 and 70 | 4 |
| ADX ≥ 18 | 3 |
| +DI > −DI | 3 |
| MACD above signal, or MACD histogram improving | 3 |
| RSI higher than the previous session | 2 |

SELL uses RSI 30–50, RSI falling, and −DI above +DI.

### F. Reward-to-risk — 15 points
| Reward-to-risk | Points | Stop distance | Points |
|---|---|---|---|
| ≥ 3.0R | 10 | ≤ 5% | 5 |
| ≥ 2.5R | 8 | ≤ 7% | 3 |
| ≥ 2.0R | 6 | ≤ 10% | 1 |
| < 2.0R | 0 | > 10% | 0 |

Only the highest band of each column applies. Maximum 15 points.

## 4. Mandatory filters — all must pass for BUY

A high score cannot bypass a filter.

1. Close above EMA50.
2. Close above EMA200.
3. 20-session relative strength above Nifty > 0.
4. ATR between 1% and 8% of the close.
5. RSI between 45 and 75.
6. ADX at least 15.
7. +DI above −DI.
8. Volume at least 1.2× the 20-session average, or a valid pullback setup with liquidity.
9. 20-day average traded value at least ₹5 crore.
10. 20-day average volume at least 1,00,000 shares.
11. Stop distance not more than 10% of the entry.
12. Reward-to-risk at least 2.0R.
13. Nifty must not be strongly bearish.

The previous 20-day high is **not** mandatory. Both breakout and pullback
setups are allowed.

SELL mirrors: close below EMA50 and EMA200, RS20 < 0, RSI 25–55, −DI above +DI,
Nifty not strongly bullish.

## 5. Entry, stop and target

- Entry (BUY) = the next tradable price above the signal bar high.
  Entry (SELL) = the next price below the signal bar low.
  After a 1H confirmation, the entry becomes the last completed 1H close.
- Stop (BUY) = nearest 5-session swing low − 0.5 × ATR.
  Stop (SELL) = nearest 5-session swing high + 0.5 × ATR.
  The 20-day high is never used as a swing-low stop.
- Risk = `|entry − stop|`. Reject if risk ≤ 0 or risk > 10% of entry.
- Target 1 = the nearest 120-session structure high above the entry (BUY),
  else `entry + 2 × risk`. Cap: `entry + 6 × risk`. SELL is the mirror.
- Target 2 = `entry + 3R` (SELL: `entry − 3R`).
- Reward-to-risk = `|target 1 − entry| / |entry − stop|`.
- A trade is skipped when the real reward-to-risk is below 2.0R.

## 6. 1H entry confirmation — 20 points

Needs at least 60 completed 1H candles. Gate: 10 of 20 points.

| Check | Points | Rule |
|---|---|---|
| EMA9 above EMA20 | 3 | EMA9 > EMA20 (SELL: below) |
| Price above EMA20 | 2 | Close > EMA20 (SELL: below) |
| RSI | 3 | BUY 50–72, SELL 28–50 |
| ADX | 2 | ≥ 15 |
| DI direction | 2 | +DI > −DI (SELL: −DI > +DI) |
| MACD | 3 | Above signal, or histogram improving (SELL: mirror) |
| Price action | 3 | Higher low than the last 1H bar, or a bullish candle |
| Volume | 2 | ≥ 0.8× the average of the same time-of-day slot |

Use only the last completed 1H candle. The 1H score is a gate. It is never
added to the daily score.

## 7. Signal labels

| Daily score | Label |
|---|---|
| 80–100, all filters pass, 1H ≥ 10 | Strong candidate |
| 70–79, all filters pass, 1H ≥ 10 | Candidate |
| 65–69 | Watchlist |
| 50–64 | Not a signal yet |
| Below 50 | No trade |

A watchlist or a developing setup is not a buy signal.

## 8. Market trend filter

Use Nifty 50 daily data:

- Close above EMA20 and EMA50 = bullish market.
- Close above EMA50 but below EMA20 = cautious market.
- Close below EMA20 and EMA50 = bearish market.

No new BUY while Nifty is strongly bearish. No SELL while it is strongly bullish.

## 9. Sell / exit rules

The SELL score is built independently. It is never `100 − BUY`. It uses close
below EMA20/EMA50, EMA20 below EMA50, RSI below 50, −DI above +DI, MACD below
signal, a break of the previous 20-day low, and weak relative strength.

A SELL signal is exit / avoid information only. The app cannot place an order.

## 10. Risk and position size

- Risk per trade = 0.5% of equity.
- Quantity = `floor((equity × 0.005) / risk per share)`.
- Maximum 3 open positions and 1.5% combined open risk.
- Maximum hold = 10 sessions.
- Trailing stop = 2 × ATR.

## 11. Scanner output

Each card shows: symbol, price, daily BUY and SELL scores, 1H score, setup type
(Breakout / Pullback), RS20, RS60, RSI, ADX, relative volume, ATR %, entry,
stop, targets, reward-to-risk, quantity, status and the failed checks.

## 12. Technical rules

- At least 220 completed daily candles before a score.
- Completed candles only. No forming bar.
- The signal bar is excluded from the 20-day high/low and the volume average.
- Nifty 50 is the relative-strength benchmark.
- No look-ahead in the backtest: entry is the next bar's open.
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
