# FVG Profile + Rolling POC — MetaTrader 5 Indicator

A free, open-source Fair Value Gap (FVG) profile indicator for MetaTrader 5. It builds a histogram of FVG density by price level and tracks the Point of Control (POC) with a smoothed rolling line.

## What It Does

- Scans the last N bars for bullish and bearish Fair Value Gaps
- Builds a volume-profile-style histogram showing where FVGs cluster
- Draws a Rolling POC line (SMA-smoothed) so you can see where gap density shifts over time
- Shows delta volume, strength percentages, and bull/bear FVG counts per price level
- Optional heatmap overlay for quick visual scanning

## Features

| Feature | Description |
|---------|-------------|
| FVG Profile Histogram | Bull (green) and bear (orange) bars by price level |
| Rolling POC Line | Smoothed Point of Control tracking FVG density shifts |
| Delta Volume | Net volume difference between bull and bear gaps per bin |
| Strength % | Relative FVG concentration as percentage per price level |
| Bull/Bear Count | Individual gap counts shown inside each bar |
| Heatmap Mode | Optional colored overlay across the chart background |
| Full Customization | Colors, lookback period, bin count, and display toggles |

## Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| Lookback Period | 500 | Number of bars to scan for FVGs |
| Profile Bins | 40 | Number of price levels in the histogram |
| Horizontal Offset | 10 | Shift the profile display right |
| Show FVG Blocks | true | Draw colored rectangles for each FVG |
| Show Strength % | true | Display percentage labels |
| Show Rolling POC | true | Draw the POC line |
| Show Delta Volume | true | Show net volume delta |
| Show Bull/Bear Count | true | Show gap counts inside bars |
| Enable Heatmap | false | Overlay heatmap on chart |

## Installation

1. Download `FVGProfile.mq5`
2. Copy to `MQL5/Indicators/` in your MetaTrader 5 data folder
3. Restart MetaTrader 5 or refresh the Navigator panel
4. Drag the indicator onto any chart

## Screenshots

*Coming soon*

## How FVG Detection Works

A **Bullish FVG** forms when the high of bar[i-2] is below the low of bar[i], leaving an unfilled gap. A **Bearish FVG** forms when the low of bar[i-2] is above the high of bar[i]. The indicator counts these gaps per price bin and weights them by tick volume.

The **Rolling POC** is the price level with the highest FVG concentration, recalculated per bar and smoothed with a 10-period SMA to reduce noise.

## Use Cases

- Identify price levels where institutional order flow created gaps
- Find high-probability support/resistance zones based on FVG clustering
- Combine with order flow or smart money concepts (SMC) for confluence
- Use the POC line as a dynamic fair value reference

## License

MIT License. Free to use, modify, and distribute.

## More Trading Tools

Built by [FXTool](https://fxtool.co) — free MT5 trading tools, indicators, and Expert Advisors.

- [Pip Calculator](https://fxtool.co/en/tools/pip-calculator)
- [Position Size Calculator](https://fxtool.co/en/tools/position-size-calculator)
- [Drawdown Calculator](https://fxtool.co/en/tools/drawdown-calculator)
- [50+ Free MT5 EAs and Indicators](https://fxtool.co/en/products)
