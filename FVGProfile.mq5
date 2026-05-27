//+------------------------------------------------------------------+
//|                                              FVGProfile.mq5       |
//|  Fair Value Gap Profile + Rolling POC — MQL5 port                 |
//|  Histogram of FVG density by price level + POC tracking           |
//+------------------------------------------------------------------+
#property copyright   "FXTool"
#property link        "https://fxtool.net"
#property version     "1.00"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   1

#property indicator_label1  "POC"
#property indicator_type1   DRAW_LINE
#property indicator_color1  C'255,102,0'
#property indicator_width1  2
#property indicator_style1  STYLE_SOLID

input group              "=== 参数 ==="
input int             InpPeriod        = 500;              // 回溯周期
input int             InpBins          = 40;               // Profile 行数
input int             InpOffset        = 10;               // 水平偏移

input group              "=== 显示 ==="
input bool            InpShowFVG       = true;             // 显示 FVG 色块
input bool            InpShowPct       = true;             // 显示强度百分比
input bool            InpShowPOC       = true;             // 显示 Rolling POC
input bool            InpShowDelta     = true;             // 显示 Delta 成交量
input bool            InpShowCount     = true;             // 显示多空 FVG 计数
input bool            InpHeatmap       = false;            // 启用热力图

input group              "=== 颜色 ==="
input color           InpBullClr       = clrLime;          // 看涨颜色
input color           InpBearClr       = C'255,165,0';     // 看跌颜色
input color           InpBgClr         = C'73,73,73';      // 背景色
input color           InpPocClr        = C'255,102,0';     // POC 颜色

#define PFX "FVG_"

double BufPOC[];
double BufPOCRaw[];

//+------------------------------------------------------------------+
color BlendColor(color fg, int transparency)
{
   double t = MathMax(0, MathMin(100, transparency)) / 100.0;
   long bgL = ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   color bg = (color)bgL;
   int fR=(fg>>0)&0xFF, fG=(fg>>8)&0xFF, fB=(fg>>16)&0xFF;
   int bR=(bg>>0)&0xFF, bG=(bg>>8)&0xFF, bB=(bg>>16)&0xFF;
   return (color)(((int)(fB*(1-t)+bB*t)<<16)|((int)(fG*(1-t)+bG*t)<<8)|(int)(fR*(1-t)+bR*t));
}

//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, BufPOC, INDICATOR_DATA);
   SetIndexBuffer(1, BufPOCRaw, INDICATOR_CALCULATIONS);
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, InpPeriod + 10);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, InpPocClr);
   IndicatorSetString(INDICATOR_SHORTNAME, "FVG Profile + POC");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) { ObjectsDeleteAll(0, PFX); }

//+------------------------------------------------------------------+
// Calculate Rolling POC for each bar
//+------------------------------------------------------------------+
double CalcPOC(const double &high[], const double &low[], int idx, int period, int bins)
{
   if(idx < period + 2) return 0;

   double hi = -DBL_MAX, lo = DBL_MAX;
   for(int i = 0; i < period; i++)
   {
      if(high[idx - i] > hi) hi = high[idx - i];
      if(low[idx - i] < lo)  lo = low[idx - i];
   }
   if(hi <= lo) return 0;

   double stp = (hi - lo) / bins;
   int counts[];
   ArrayResize(counts, bins);
   ArrayInitialize(counts, 0);

   for(int i = 0; i < period && (idx - i - 2) >= 0; i++)
   {
      int bi = idx - i;
      // Bull FVG: high[i+2] < low[i] → high[bi-2] < low[bi]
      if(high[bi - 2] < low[bi])
      {
         double avg = (high[bi - 2] + low[bi]) / 2.0;
         int binIdx = (int)MathFloor((avg - lo) / stp);
         if(binIdx >= 0 && binIdx < bins)
            counts[binIdx]++;
      }
      // Bear FVG: low[i+2] > high[i] → low[bi-2] > high[bi]
      if(low[bi - 2] > high[bi])
      {
         double avg = (low[bi - 2] + high[bi]) / 2.0;
         int binIdx = (int)MathFloor((avg - lo) / stp);
         if(binIdx >= 0 && binIdx < bins)
            counts[binIdx]++;
      }
   }

   int maxAct = 0, maxIdx = 0;
   for(int i = 0; i < bins; i++)
   {
      if(counts[i] > maxAct) { maxAct = counts[i]; maxIdx = i; }
   }

   if(maxAct == 0) return 0;
   return lo + stp * maxIdx + stp / 2.0;
}

//+------------------------------------------------------------------+
// Draw static profile on last bar
//+------------------------------------------------------------------+
void DrawProfile(const double &open[], const double &high[],
                 const double &low[], const double &close[],
                 const long &tick_volume[], int rates_total)
{
   // Clean previous profile objects
   ObjectsDeleteAll(0, PFX);

   int last = rates_total - 1;
   int period = MathMin(InpPeriod, last - 2);
   if(period < 10) return;

   // Find range
   double hi = -DBL_MAX, lo = DBL_MAX;
   for(int i = 0; i < period; i++)
   {
      if(high[last - i] > hi) hi = high[last - i];
      if(low[last - i] < lo)  lo = low[last - i];
   }
   if(hi <= lo) return;

   double step = (hi - lo) / InpBins;
   int digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   // Count FVGs per bin
   int bullGaps[], bearGaps[];
   double bullVol[], bearVol[];
   ArrayResize(bullGaps, InpBins); ArrayInitialize(bullGaps, 0);
   ArrayResize(bearGaps, InpBins); ArrayInitialize(bearGaps, 0);
   ArrayResize(bullVol, InpBins);  ArrayInitialize(bullVol, 0);
   ArrayResize(bearVol, InpBins);  ArrayInitialize(bearVol, 0);

   int maxBullGaps = 0, maxBearGaps = 0;

   for(int i = 0; i < period && (last - i - 2) >= 0; i++)
   {
      int bi = last - i;

      // Bull FVG
      if(high[bi - 2] < low[bi])
      {
         double avg = (high[bi - 2] + low[bi]) / 2.0;

         if(InpShowFVG)
         {
            string nmFvg = PFX + "BF" + IntegerToString(i);
            ObjectCreate(0, nmFvg, OBJ_RECTANGLE, 0,
                         iTime(_Symbol, _Period, last - bi + 2), high[bi - 2],
                         iTime(_Symbol, _Period, last - bi - 1), low[bi]);
            ObjectSetInteger(0, nmFvg, OBJPROP_COLOR, BlendColor(InpBullClr, 10));
            ObjectSetInteger(0, nmFvg, OBJPROP_FILL, true);
            ObjectSetInteger(0, nmFvg, OBJPROP_BACK, true);
            ObjectSetInteger(0, nmFvg, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, nmFvg, OBJPROP_HIDDEN, true);
         }

         for(int k = 0; k < InpBins; k++)
         {
            double L = lo + step * k + step / 2.0;
            if(MathAbs(avg - L) < step / 2.0)
            {
               bullGaps[k]++;
               bullVol[k] += (double)tick_volume[bi - 1];
               if(bullGaps[k] > maxBullGaps) maxBullGaps = bullGaps[k];
               break;
            }
         }
      }

      // Bear FVG
      if(low[bi - 2] > high[bi])
      {
         double avg = (low[bi - 2] + high[bi]) / 2.0;

         if(InpShowFVG)
         {
            string nmFvg = PFX + "SF" + IntegerToString(i);
            ObjectCreate(0, nmFvg, OBJ_RECTANGLE, 0,
                         iTime(_Symbol, _Period, last - bi + 2), low[bi - 2],
                         iTime(_Symbol, _Period, last - bi - 1), high[bi]);
            ObjectSetInteger(0, nmFvg, OBJPROP_COLOR, BlendColor(InpBearClr, 10));
            ObjectSetInteger(0, nmFvg, OBJPROP_FILL, true);
            ObjectSetInteger(0, nmFvg, OBJPROP_BACK, true);
            ObjectSetInteger(0, nmFvg, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, nmFvg, OBJPROP_HIDDEN, true);
         }

         for(int k = 0; k < InpBins; k++)
         {
            double L = lo + step * k + step / 2.0;
            if(MathAbs(avg - L) < step / 2.0)
            {
               bearGaps[k]++;
               bearVol[k] += (double)tick_volume[bi - 1];
               if(bearGaps[k] > maxBearGaps) maxBearGaps = bearGaps[k];
               break;
            }
         }
      }
   }

   // Profile positioning
   datetime tBase = iTime(_Symbol, _Period, 0) + (50 + InpOffset) * PeriodSeconds();
   int maxGapsTotal = maxBullGaps + maxBearGaps;
   if(maxGapsTotal == 0) maxGapsTotal = 1;

   // Background
   string nmBg = PFX + "BG";
   ObjectCreate(0, nmBg, OBJ_RECTANGLE, 0,
                iTime(_Symbol, _Period, MathMin(period, rates_total - 1)), hi,
                tBase, lo);
   ObjectSetInteger(0, nmBg, OBJPROP_COLOR, BlendColor(InpBgClr, 80));
   ObjectSetInteger(0, nmBg, OBJPROP_FILL, true);
   ObjectSetInteger(0, nmBg, OBJPROP_BACK, true);
   ObjectSetInteger(0, nmBg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nmBg, OBJPROP_HIDDEN, true);

   // Vertical separator
   string nmSep = PFX + "Sep";
   ObjectCreate(0, nmSep, OBJ_TREND, 0, tBase, hi, tBase, lo);
   ObjectSetInteger(0, nmSep, OBJPROP_COLOR, C'200,200,200');
   ObjectSetInteger(0, nmSep, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nmSep, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nmSep, OBJPROP_HIDDEN, true);

   // Draw profile bars
   for(int k = 0; k < InpBins; k++)
   {
      if(bullGaps[k] == 0 && bearGaps[k] == 0) continue;

      double binLo = lo + step * k;
      double binHi = binLo + step;

      int bullW = bullGaps[k] > 0 ? MathMax(1, (int)(bullGaps[k] / (double)MathMax(1, maxBullGaps) * 25)) : 0;
      int bearW = bearGaps[k] > 0 ? MathMax(1, (int)(bearGaps[k] / (double)MathMax(1, maxBearGaps) * 25)) : 0;

      double delta = bullVol[k] - bearVol[k];
      double totalPct = (bullGaps[k] + bearGaps[k]) / (double)maxGapsTotal * 100;

      // Bull bar (right side)
      if(bullW > 0)
      {
         datetime t1 = tBase;
         datetime t2 = tBase - bullW * PeriodSeconds();
         string nm = PFX + "PB" + IntegerToString(k);
         ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t2, binHi, t1, binLo);
         ObjectSetInteger(0, nm, OBJPROP_COLOR, InpBullClr);
         ObjectSetInteger(0, nm, OBJPROP_FILL, true);
         ObjectSetInteger(0, nm, OBJPROP_BACK, false);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      }

      // Bear bar (left of bull)
      if(bearW > 0)
      {
         datetime t1 = tBase - bullW * PeriodSeconds();
         datetime t2 = t1 - bearW * PeriodSeconds();
         string nm = PFX + "PS" + IntegerToString(k);
         ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t2, binHi, t1, binLo);
         ObjectSetInteger(0, nm, OBJPROP_COLOR, InpBearClr);
         ObjectSetInteger(0, nm, OBJPROP_FILL, true);
         ObjectSetInteger(0, nm, OBJPROP_BACK, false);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      }

      // Count text — placed INSIDE each bar
      if(InpShowCount)
      {
         double midY = (binHi + binLo) / 2.0;

         if(bullGaps[k] > 0)
         {
            datetime bullMid = tBase - (bullW / 2) * PeriodSeconds();
            string nmBullCnt = PFX + "CB" + IntegerToString(k);
            ObjectDelete(0, nmBullCnt);
            ObjectCreate(0, nmBullCnt, OBJ_TEXT, 0, bullMid, midY);
            ObjectSetString(0, nmBullCnt, OBJPROP_TEXT, "\x25B2" + IntegerToString(bullGaps[k]));
            ObjectSetInteger(0, nmBullCnt, OBJPROP_COLOR, clrWhite);
            ObjectSetInteger(0, nmBullCnt, OBJPROP_FONTSIZE, 7);
            ObjectSetString(0, nmBullCnt, OBJPROP_FONT, "Arial Bold");
            ObjectSetInteger(0, nmBullCnt, OBJPROP_ANCHOR, ANCHOR_CENTER);
            ObjectSetInteger(0, nmBullCnt, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, nmBullCnt, OBJPROP_HIDDEN, true);
         }

         if(bearGaps[k] > 0)
         {
            datetime bearStart = tBase - bullW * PeriodSeconds();
            datetime bearMid = bearStart - (bearW / 2) * PeriodSeconds();
            string nmBearCnt = PFX + "CS" + IntegerToString(k);
            ObjectDelete(0, nmBearCnt);
            ObjectCreate(0, nmBearCnt, OBJ_TEXT, 0, bearMid, midY);
            ObjectSetString(0, nmBearCnt, OBJPROP_TEXT, "\x25BC" + IntegerToString(bearGaps[k]));
            ObjectSetInteger(0, nmBearCnt, OBJPROP_COLOR, clrWhite);
            ObjectSetInteger(0, nmBearCnt, OBJPROP_FONTSIZE, 7);
            ObjectSetString(0, nmBearCnt, OBJPROP_FONT, "Arial Bold");
            ObjectSetInteger(0, nmBearCnt, OBJPROP_ANCHOR, ANCHOR_CENTER);
            ObjectSetInteger(0, nmBearCnt, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, nmBearCnt, OBJPROP_HIDDEN, true);
         }
      }

      // Percentage text
      color pctClr = delta > 0 ? InpBullClr : InpBearClr;
      if(InpShowPct)
      {
         string nmPct = PFX + "P" + IntegerToString(k);
         datetime tPct = tBase + 2 * PeriodSeconds();
         ObjectCreate(0, nmPct, OBJ_TEXT, 0, tPct, (binHi + binLo) / 2.0);
         ObjectSetString(0, nmPct, OBJPROP_TEXT, DoubleToString(totalPct, 1) + "% |");
         ObjectSetInteger(0, nmPct, OBJPROP_COLOR, pctClr);
         ObjectSetInteger(0, nmPct, OBJPROP_FONTSIZE, 8);
         ObjectSetString(0, nmPct, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, nmPct, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nmPct, OBJPROP_HIDDEN, true);
      }

      // Delta text
      if(InpShowDelta)
      {
         string nmDlt = PFX + "D" + IntegerToString(k);
         int dOffset = InpShowPct ? 12 : 2;
         datetime tDlt = tBase + dOffset * PeriodSeconds();
         string dSign = delta >= 0 ? "+" : "";

         string volStr;
         double absDelta = MathAbs(delta);
         if(absDelta >= 1e9) volStr = DoubleToString(delta / 1e9, 1) + "B";
         else if(absDelta >= 1e6) volStr = DoubleToString(delta / 1e6, 1) + "M";
         else if(absDelta >= 1e3) volStr = DoubleToString(delta / 1e3, 1) + "K";
         else volStr = DoubleToString(delta, 0);

         ObjectCreate(0, nmDlt, OBJ_TEXT, 0, tDlt, (binHi + binLo) / 2.0);
         ObjectSetString(0, nmDlt, OBJPROP_TEXT, "\x0394 " + volStr);
         ObjectSetInteger(0, nmDlt, OBJPROP_COLOR, pctClr);
         ObjectSetInteger(0, nmDlt, OBJPROP_FONTSIZE, 8);
         ObjectSetString(0, nmDlt, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, nmDlt, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nmDlt, OBJPROP_HIDDEN, true);
      }

      // Heatmap overlay
      if(InpHeatmap)
      {
         int hmAlpha = (int)(100 - totalPct);
         string nmHm = PFX + "H" + IntegerToString(k);
         ObjectCreate(0, nmHm, OBJ_RECTANGLE, 0,
                      iTime(_Symbol, _Period, MathMin(period, rates_total - 1)), binHi,
                      tBase, binLo);
         ObjectSetInteger(0, nmHm, OBJPROP_COLOR, BlendColor(C'200,200,200', MathMax(50, hmAlpha)));
         ObjectSetInteger(0, nmHm, OBJPROP_FILL, true);
         ObjectSetInteger(0, nmHm, OBJPROP_BACK, true);
         ObjectSetInteger(0, nmHm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nmHm, OBJPROP_HIDDEN, true);
      }
   }

   // POC label
   if(InpShowPOC && BufPOC[last] > 0)
   {
      string nmPocLbl = PFX + "PocLbl";
      ObjectCreate(0, nmPocLbl, OBJ_TEXT, 0,
                   iTime(_Symbol, _Period, 0) + 2 * PeriodSeconds(), BufPOC[last]);
      ObjectSetString(0, nmPocLbl, OBJPROP_TEXT, "< PoC");
      ObjectSetInteger(0, nmPocLbl, OBJPROP_COLOR, InpPocClr);
      ObjectSetInteger(0, nmPocLbl, OBJPROP_FONTSIZE, 8);
      ObjectSetString(0, nmPocLbl, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, nmPocLbl, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nmPocLbl, OBJPROP_HIDDEN, true);
   }
}

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[],
                const double &high[], const double &low[],
                const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
{
   if(rates_total < InpPeriod + 10) return 0;

   int start = prev_calculated > 0 ? prev_calculated - 1 : InpPeriod + 5;

   // Rolling POC: pass 1 — raw POC per bar
   if(InpShowPOC)
   {
      // Only calculate for bars with enough lookback
      for(int i = start; i < rates_total; i++)
      {
         int lookback = MathMin(InpPeriod, i - 2);
         if(lookback < 20)
            BufPOCRaw[i] = 0;
         else
            BufPOCRaw[i] = CalcPOC(high, low, i, lookback, InpBins);
      }

      // Pass 2 — proper SMA(10) on raw values
      for(int i = start; i < rates_total; i++)
      {
         double sum = 0;
         int cnt = 0;
         for(int j = 0; j < 10 && (i - j) >= 0; j++)
         {
            if(BufPOCRaw[i - j] > 0) { sum += BufPOCRaw[i - j]; cnt++; }
         }
         BufPOC[i] = cnt > 0 ? sum / cnt : 0;

         // Only show last 'period' bars of the line
         if(i < rates_total - InpPeriod)
            BufPOC[i] = 0;
      }
   }

   // Static profile on last bar only
   static datetime s_lastDraw = 0;
   if(time[rates_total - 1] != s_lastDraw || prev_calculated == 0)
   {
      s_lastDraw = time[rates_total - 1];
      DrawProfile(open, high, low, close, tick_volume, rates_total);
      ChartRedraw(0);
   }

   return rates_total;
}
//+------------------------------------------------------------------+
