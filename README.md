# TL Method Indicator

A MetaTrader 5 indicator that automatically detects, draws, and evaluates trendlines with strength scoring and configurable buy/sell signal generation.

![MQL5](https://img.shields.io/badge/Platform-MetaTrader%205-blue)
![License](https://img.shields.io/badge/License-MIT-green)

## Features

- **Automatic Trendline Detection** — Scans up to 1000 bars to find valid support (UP) and resistance (DN) trendlines using swing high/low chaining with slope validation
- **Strength Scoring** — Calculates trendline strength by counting anchor touches that meet ADR/ATR distance thresholds
- **Buy/Sell Signal Arrows** — Generates chart arrows when price approaches strong trendlines, with configurable condition gating
- **Alert System** — MT5 popup alerts, push notifications, and sound alerts with per-direction bar-based cooldown
- **Broken Trendline Detection** — Identifies recently broken trendlines for reversal signals
- **OP Level Filter** — Filters signals based on distance from opposing trendlines (opposing position level)
- **Overall Strength Filter** — Net strength across all active trendlines as a directional filter
- **Count After Filter** — Requires N trendlines formed after a qualifying trendline for confluence
- **Performance Optimized** — Batch price data caching (CopyHigh/Low/Close) reduces ~20K individual calls to 3 per recalc

## Installation

1. Copy `TL_method.mq5` to your MetaTrader 5 `MQL5/Indicators/` folder
2. Compile in MetaEditor (F7)
3. Drag the indicator onto any chart

The default indicators folder is typically at:
```
%APPDATA%\MetaQuotes\Terminal\<TERMINAL_ID>\MQL5\Indicators\
```

## Input Parameters

### Trendline Detection
| Parameter | Default | Description |
|-----------|---------|-------------|
| TL_bars | 500 | Bars to analyze for trendlines (100-1000) |
| TL_min_second_bar | 1 | Minimum bar for second trendline anchor (1-50) |

### Trendline Conditions
| Parameter | Default | Description |
|-----------|---------|-------------|
| activate_TL_conditions | true | Enable signal generation |
| TL_first_touch | false | Require first touch for price condition |
| TL_to_price_level | 0 | Price proximity to TL in ADR/ATR (0=disabled) |
| TL_str_level | 1 | Minimum trendline strength (0=disabled) |
| TL_str_overal_level | 0 | Net overall strength threshold (0=disabled) |
| TL_str_level_optim | 1 | Distance from anchors to count strength (ADR) |
| TL_str_adr_optim | 7 | Size of movement from anchors (ADR) |
| TL_str_bars_optim | 12 | Minimum bars between anchors |

### OP Level
| Parameter | Default | Description |
|-----------|---------|-------------|
| TL_OP_level | 0 | Distance filter from opposing TLs (ADR, 0=disabled) |

### Broken Trendline
| Parameter | Default | Description |
|-----------|---------|-------------|
| TL_broken_cond | false | Enable broken trendline signals |
| TL_broken_str_level | 1 | Minimum strength for broken TL condition |
| TL_broken_bars | 3 | Bars lookback for break detection |

### Count After
| Parameter | Default | Description |
|-----------|---------|-------------|
| TL_count_after_level | 0 | TLs formed after qualifying TL (0=disabled) |

### Visual
| Parameter | Default | Description |
|-----------|---------|-------------|
| TL_UP_color | Green | Support trendline color |
| TL_DN_color | Orange | Resistance trendline color |
| show_TL_str_in_chart | true | Display strength labels on chart |
| show_signals | true | Show buy/sell signal arrows |

### Alerts
| Parameter | Default | Description |
|-----------|---------|-------------|
| send_alert | false | MT5 Alert popup |
| send_notification | false | Push notification to mobile |
| alert_play_sound | true | Play sound on signal |
| alert_sound_file | alert.wav | Sound file name |
| alert_cooldown_bars | 1 | Bars between same-direction signals (1+) |

### Normalization
| Parameter | Default | Description |
|-----------|---------|-------------|
| NormMode | ATR | ADR or ATR normalization |
| ATR_Period | 450 | ATR calculation period |
| ADR_Days | 28 | ADR calculation period (daily bars) |

## How It Works

### Trendline Detection
The indicator scans historical bars to find swing highs (for resistance/DN trendlines) and swing lows (for support/UP trendlines). It chains anchor points to form trendlines, validates them against price violations, and tracks break events.

### Strength Calculation
For each trendline, the indicator counts how many times price bounced near the trendline (anchor touches) while meeting minimum distance and ADR thresholds. Higher strength = more validated trendline.

### Signal Generation
Signals are generated when multiple conditions are met simultaneously:
1. **Price condition** — Price is within the specified ADR distance of a strong trendline
2. **Strength condition** — The trendline meets the minimum strength threshold
3. **OP condition** — No opposing trendline is too close (prevents trading into resistance/support)
4. **Overall strength** — Net directional strength across all trendlines supports the trade direction
5. **Broken TL** — Optionally require a recently broken opposing trendline
6. **Count after** — Optionally require confluence from multiple trendlines

### Arrow & Alert Cooldown
Both arrows and alerts respect the `alert_cooldown_bars` setting. After a signal fires, subsequent same-direction signals are suppressed for N bars to prevent signal spam.

## Normalization Modes

- **ATR** — Distances normalized by Average True Range (default, adapts to volatility)
- **ADR** — Distances normalized by Average Daily Range (based on D1 bars)

## Performance

The indicator uses batch price data caching — a single `CopyHigh`/`CopyLow`/`CopyClose` call per recalculation replaces thousands of individual `iHigh`/`iLow` calls. Recalculation only occurs on new bars (not every tick), keeping CPU usage minimal.

## License

MIT License — see [LICENSE](LICENSE) for details.

## Author

Aram Mohammed
