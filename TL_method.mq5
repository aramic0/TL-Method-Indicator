//+------------------------------------------------------------------+
//| TL_method.mq5 — Trendline Detection & Strength Indicator         |
//| Standalone indicator extracted from Multisymbol EA TL_method.mqh  |
//| Draws persistent trendlines, calculates strength from anchor      |
//| touches, and generates buy/sell signal arrows when conditions met.|
//|                                                                    |
//| Author: Aram Mohammed                                              |
//+------------------------------------------------------------------+
#property copyright "Aram Mohammed"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

//--- Buy signal arrows
#property indicator_label1  "TL Buy Signal"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  C'164,255,72'
#property indicator_width1  2

//--- Sell signal arrows
#property indicator_label2  "TL Sell Signal"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  C'239,121,24'
#property indicator_width2  2

//+------------------------------------------------------------------+
//| Enums                                                              |
//+------------------------------------------------------------------+
enum adr_atr_norml
{
    adr_norml = 0  /*ADR norml*/,
    atr_norml = 1  /*ATR norml*/
};

//+------------------------------------------------------------------+
//| Inputs                                                             |
//+------------------------------------------------------------------+
input group "=============== Trendline Detection ==============="
input int    TL_bars               = 500;    // Bars to analyze (100-1000)
input int    TL_min_second_bar     = 1;      // Min bar for TL second anchor (1-50)

input group "=============== Trendline Conditions ==============="
input bool   activate_TL_conditions = true;  // Activate TL conditions (signals)
input bool   TL_first_touch        = false;  // First touch for condition
input double TL_to_price_level     = 0;      // Price from TL level ADR (0-5, 0=disabled)
input int    TL_str_level          = 1;      // TL strength level (0-10, 0=disabled)
input int    TL_str_overal_level   = 0;      // TL overall strength level (0-20, 0=disabled)
input double TL_str_level_optim    = 1;      // Distance from anchors to count str ADR (0.5-5)
input double TL_str_adr_optim      = 7;      // Size of movement from anchors ADR (5-20)
input int    TL_str_bars_optim     = 12;     // Bars between anchors (5-50)

input group "=============== OP Level ==============="
input double TL_OP_level           = 0;      // TL OP level ADR (0-5, 0=disabled)

input group "=============== Broken Trendline ==============="
input bool   TL_broken_cond        = false;  // Activate broken TL condition
input int    TL_broken_str_level   = 1;      // Min TL strength for broken cond (0=any)
input int    TL_broken_bars        = 3;      // Bars lookback for break (1-20)

input group "=============== Count After ==============="
input int    TL_count_after_level  = 0;      // TLs formed after qualifying TL (0=disabled)

input group "=============== Visual ==============="
input color  TL_UP_color = C'164,255,72';    // UP trendline color (support)
input color  TL_DN_color = C'239,121,24';    // DN trendline color (resistance)
input bool   show_TL_str_in_chart  = true;   // Show TL strength in chart
input bool   show_signals          = true;   // Show buy/sell signal arrows

input group "=============== Alerts ==============="
input bool   send_alert        = false;    // Send MT5 Alert popup
input bool   send_notification = false;    // Send push notification
input bool   alert_play_sound  = true;     // Play sound on signal
input string alert_sound_file  = "alert.wav"; // Sound file name
input int    alert_cooldown_bars = 1;      // Bars between same-direction alerts (1+)

input group "=============== Normalization ==============="
input adr_atr_norml NormMode   = atr_norml;  // Normalization mode
input int           ATR_Period = 450;         // ATR period
input int           ADR_Days   = 28;          // ADR days period

//+------------------------------------------------------------------+
//| Constants                                                          |
//+------------------------------------------------------------------+
#define TL_MAX_TRENDLINES 50

//+------------------------------------------------------------------+
//| Indicator buffers                                                  |
//+------------------------------------------------------------------+
double BuySignalBuffer[];
double SellSignalBuffer[];

//+------------------------------------------------------------------+
//| ATR Cache (self-contained)                                         |
//+------------------------------------------------------------------+
int    g_atr_handle = INVALID_HANDLE;
double g_atr_value  = 0.0;
datetime g_atr_time = 0;

double GetATRValue()
{
    datetime current_time = iTime(_Symbol, PERIOD_CURRENT, 0);
    if(g_atr_time == current_time && g_atr_value > 0)
        return g_atr_value;

    if(g_atr_handle == INVALID_HANDLE)
    {
        g_atr_handle = iATR(_Symbol, PERIOD_CURRENT, ATR_Period);
        if(g_atr_handle == INVALID_HANDLE) return 0.0;
    }

    double buf[];
    ArraySetAsSeries(buf, true);
    if(CopyBuffer(g_atr_handle, 0, 0, 1, buf) > 0 && buf[0] > 0)
    {
        g_atr_value = buf[0];
        g_atr_time  = current_time;
        return buf[0];
    }
    return (g_atr_value > 0) ? g_atr_value : 0.0;
}

//+------------------------------------------------------------------+
//| ADR Cache (self-contained)                                         |
//+------------------------------------------------------------------+
double g_adr_value = 0.0;
datetime g_adr_time = 0;

double GetADRValue()
{
    datetime current_day = iTime(_Symbol, PERIOD_D1, 0);
    if(g_adr_time == current_day && g_adr_value > 0)
        return g_adr_value;

    double highs[], lows[];
    ArraySetAsSeries(highs, true);
    ArraySetAsSeries(lows, true);
    int copied  = CopyHigh(_Symbol, PERIOD_D1, 1, ADR_Days, highs);
    int copied2 = CopyLow(_Symbol, PERIOD_D1, 1, ADR_Days, lows);
    if(copied >= ADR_Days && copied2 >= ADR_Days)
    {
        // R3-#3: Validate D1 bars (match EA's GetSymbolADRValue logic)
        double sum = 0;
        int valid_days = 0;
        for(int d = 0; d < ADR_Days; d++)
        {
            if(highs[d] > 0 && lows[d] > 0 && highs[d] >= lows[d])
            {
                sum += highs[d] - lows[d];
                valid_days++;
            }
        }
        if(valid_days >= (int)(ADR_Days * 0.7))
        {
            g_adr_value = sum / valid_days;
            g_adr_time  = current_day;
            return g_adr_value;
        }
    }
    return (g_adr_value > 0) ? g_adr_value : 0.0;
}

//+------------------------------------------------------------------+
//| Normalization (same as EA)                                         |
//+------------------------------------------------------------------+
double normalization(double point1, double point2, adr_atr_norml norml)
{
    if(norml == adr_norml)
    {
        double adr = GetADRValue();
        return (adr > 0) ? ((point1 - point2) / adr) * 100.0 : 0.0;
    }
    if(norml == atr_norml)
    {
        double atr = GetATRValue();
        return (atr > 0) ? ((point1 - point2) / atr) : 0.0;
    }
    return 0.0;
}

//+------------------------------------------------------------------+
//| Bid helper                                                         |
//+------------------------------------------------------------------+
double Bid() { return SymbolInfoDouble(_Symbol, SYMBOL_BID); }

//+------------------------------------------------------------------+
//| Price data cache — batch CopyHigh/Low/Close once per recalc        |
//+------------------------------------------------------------------+
double g_cached_high[];
double g_cached_low[];
double g_cached_close[];
int    g_cached_bars = 0;

bool RefreshPriceCache(int bars_needed)
{
    ArraySetAsSeries(g_cached_high, true);
    ArraySetAsSeries(g_cached_low, true);
    ArraySetAsSeries(g_cached_close, true);

    int h = CopyHigh(_Symbol, PERIOD_CURRENT, 0, bars_needed, g_cached_high);
    int l = CopyLow(_Symbol, PERIOD_CURRENT, 0, bars_needed, g_cached_low);
    int c = CopyClose(_Symbol, PERIOD_CURRENT, 0, bars_needed, g_cached_close);

    g_cached_bars = MathMin(MathMin(h, l), c);
    return (g_cached_bars > 0);
}

double CachedHigh(int bar)
{
    return (bar >= 0 && bar < g_cached_bars) ? g_cached_high[bar] : iHigh(_Symbol, PERIOD_CURRENT, bar);
}

double CachedLow(int bar)
{
    return (bar >= 0 && bar < g_cached_bars) ? g_cached_low[bar] : iLow(_Symbol, PERIOD_CURRENT, bar);
}

double CachedClose(int bar)
{
    return (bar >= 0 && bar < g_cached_bars) ? g_cached_close[bar] : iClose(_Symbol, PERIOD_CURRENT, bar);
}

int CachedHighest(int count, int start)
{
    if(start < 0 || start >= g_cached_bars || start + count > g_cached_bars)
        return iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, count, start);
    int end = start + count;
    int best = start;
    double best_val = g_cached_high[start];
    for(int i = start + 1; i < end; i++)
        if(g_cached_high[i] > best_val) { best_val = g_cached_high[i]; best = i; }
    return best;
}

int CachedLowest(int count, int start)
{
    if(start < 0 || start >= g_cached_bars || start + count > g_cached_bars)
        return iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, count, start);
    int end = start + count;
    int best = start;
    double best_val = g_cached_low[start];
    for(int i = start + 1; i < end; i++)
        if(g_cached_low[i] < best_val) { best_val = g_cached_low[i]; best = i; }
    return best;
}

//+------------------------------------------------------------------+
//| Chart object helpers                                               |
//+------------------------------------------------------------------+
bool TrendCreate(const long chart_ID, const string name, const int sub_window,
                 datetime time1, double price1, datetime time2, double price2,
                 const color clr, const ENUM_LINE_STYLE style, const int width,
                 const bool back, const bool selection,
                 const bool ray_left, const bool ray_right)
{
    ResetLastError();
    if(!ObjectCreate(chart_ID, name, OBJ_TREND, sub_window, time1, price1, time2, price2))
        return false;
    ObjectSetInteger(chart_ID, name, OBJPROP_COLOR, clr);
    ObjectSetInteger(chart_ID, name, OBJPROP_STYLE, style);
    ObjectSetInteger(chart_ID, name, OBJPROP_WIDTH, width);
    ObjectSetInteger(chart_ID, name, OBJPROP_BACK, back);
    ObjectSetInteger(chart_ID, name, OBJPROP_SELECTABLE, selection);
    ObjectSetInteger(chart_ID, name, OBJPROP_SELECTED, selection);
    ObjectSetInteger(chart_ID, name, OBJPROP_RAY_LEFT, ray_left);
    ObjectSetInteger(chart_ID, name, OBJPROP_RAY_RIGHT, ray_right);
    ObjectSetInteger(chart_ID, name, OBJPROP_HIDDEN, true);
    return true;
}

bool LabelCreate(const long chart_ID, const string name, const int sub_window,
                 const int x, const int y, const ENUM_BASE_CORNER corner,
                 const string text, const string font, const int font_size,
                 const color clr, const double angle = 0.0,
                 const ENUM_ANCHOR_POINT anchor = ANCHOR_LEFT_UPPER)
{
    ResetLastError();
    if(!ObjectCreate(chart_ID, name, OBJ_LABEL, sub_window, 0, 0))
        return false;
    ObjectSetInteger(chart_ID, name, OBJPROP_XDISTANCE, x);
    ObjectSetInteger(chart_ID, name, OBJPROP_YDISTANCE, y);
    ObjectSetInteger(chart_ID, name, OBJPROP_CORNER, corner);
    ObjectSetString(chart_ID, name, OBJPROP_TEXT, text);
    ObjectSetString(chart_ID, name, OBJPROP_FONT, font);
    ObjectSetInteger(chart_ID, name, OBJPROP_FONTSIZE, font_size);
    ObjectSetDouble(chart_ID, name, OBJPROP_ANGLE, angle);
    ObjectSetInteger(chart_ID, name, OBJPROP_ANCHOR, anchor);
    ObjectSetInteger(chart_ID, name, OBJPROP_COLOR, clr);
    ObjectSetInteger(chart_ID, name, OBJPROP_BACK, false);
    ObjectSetInteger(chart_ID, name, OBJPROP_SELECTABLE, false);
    ObjectSetInteger(chart_ID, name, OBJPROP_HIDDEN, true);
    return true;
}

//+------------------------------------------------------------------+
//| Trendline data structure                                           |
//+------------------------------------------------------------------+
struct TL_Data
{
    int first_run;
    bool needs_redraw;
    ENUM_TIMEFRAMES last_timeframe;

    // UP trendlines
    double   UP_slopes[TL_MAX_TRENDLINES];
    double   UP_intercepts[TL_MAX_TRENDLINES];
    bool     UP_ray_right[TL_MAX_TRENDLINES];
    int      UP_crucial_point[TL_MAX_TRENDLINES];
    int      UP_crucial_point2[TL_MAX_TRENDLINES];
    datetime UP_anchor_time1[TL_MAX_TRENDLINES];
    datetime UP_anchor_time2[TL_MAX_TRENDLINES];
    double   UP_anchor_price1[TL_MAX_TRENDLINES];
    double   UP_anchor_price2[TL_MAX_TRENDLINES];
    string   UP_names[TL_MAX_TRENDLINES];
    double   UP_break_point[TL_MAX_TRENDLINES];
    datetime UP_break_point_time[TL_MAX_TRENDLINES];
    int      UP_str_from_anchors[TL_MAX_TRENDLINES];
    int      UP_count;

    // DN trendlines
    double   DN_slopes[TL_MAX_TRENDLINES];
    double   DN_intercepts[TL_MAX_TRENDLINES];
    bool     DN_ray_right[TL_MAX_TRENDLINES];
    int      DN_crucial_point[TL_MAX_TRENDLINES];
    int      DN_crucial_point2[TL_MAX_TRENDLINES];
    datetime DN_anchor_time1[TL_MAX_TRENDLINES];
    datetime DN_anchor_time2[TL_MAX_TRENDLINES];
    double   DN_anchor_price1[TL_MAX_TRENDLINES];
    double   DN_anchor_price2[TL_MAX_TRENDLINES];
    string   DN_names[TL_MAX_TRENDLINES];
    double   DN_break_point[TL_MAX_TRENDLINES];
    datetime DN_break_point_time[TL_MAX_TRENDLINES];
    int      DN_str_from_anchors[TL_MAX_TRENDLINES];
    int      DN_count;

    void Initialize()
    {
        first_run = 0;
        needs_redraw = false;
        last_timeframe = PERIOD_CURRENT;
        UP_count = 0;
        DN_count = 0;
        for(int i = 0; i < TL_MAX_TRENDLINES; i++)
        {
            UP_slopes[i] = 0; UP_intercepts[i] = 0; UP_ray_right[i] = true;
            UP_crucial_point[i] = 0; UP_crucial_point2[i] = 0;
            UP_anchor_time1[i] = 0; UP_anchor_time2[i] = 0;
            UP_anchor_price1[i] = 0; UP_anchor_price2[i] = 0;
            UP_names[i] = ""; UP_break_point[i] = 0; UP_break_point_time[i] = 0;
            UP_str_from_anchors[i] = 0;

            DN_slopes[i] = 0; DN_intercepts[i] = 0; DN_ray_right[i] = true;
            DN_crucial_point[i] = 0; DN_crucial_point2[i] = 0;
            DN_anchor_time1[i] = 0; DN_anchor_time2[i] = 0;
            DN_anchor_price1[i] = 0; DN_anchor_price2[i] = 0;
            DN_names[i] = ""; DN_break_point[i] = 0; DN_break_point_time[i] = 0;
            DN_str_from_anchors[i] = 0;
        }
    }
};

TL_Data g_tl;

//+------------------------------------------------------------------+
//| New bar detection                                                  |
//+------------------------------------------------------------------+
datetime g_last_bar_time = 0;

bool IsNewBar()
{
    datetime t = iTime(_Symbol, PERIOD_CURRENT, 0);
    if(t != g_last_bar_time)
    {
        g_last_bar_time = t;
        return true;
    }
    return false;
}

//+------------------------------------------------------------------+
//| Alert system — cooldown tracking                                   |
//+------------------------------------------------------------------+
int      g_alert_lock_L = 0;         // 0=ready, 1=locked
int      g_alert_lock_S = 0;
int      g_alert_bar_count_L = 0;    // bars elapsed since last alert
int      g_alert_bar_count_S = 0;
datetime g_alert_last_bar_time = 0;
datetime g_arrow_buy_bar  = 0;      // bar time where last BUY arrow was drawn
datetime g_arrow_sell_bar = 0;      // bar time where last SELL arrow was drawn

void AlertCooldownTick()
{
    datetime t = iTime(_Symbol, PERIOD_CURRENT, 0);
    bool new_alert_bar = (t != 0 && g_alert_last_bar_time != 0 && t != g_alert_last_bar_time);
    g_alert_last_bar_time = t;

    if(new_alert_bar)
    {
        if(g_alert_lock_L == 1) g_alert_bar_count_L++;
        if(g_alert_lock_S == 1) g_alert_bar_count_S++;
    }

    int cd = MathMax(alert_cooldown_bars, 1);
    if(g_alert_bar_count_L >= cd) { g_alert_lock_L = 0; g_alert_bar_count_L = 0; }
    if(g_alert_bar_count_S >= cd) { g_alert_lock_S = 0; g_alert_bar_count_S = 0; }
}

void TL_FireAlert(bool is_buy)
{
    string dir  = is_buy ? "BUY" : "SELL";
    string tf   = EnumToString(_Period);
    string msg  = "TL " + dir + " - " + _Symbol + " " + tf;

    if(send_alert)
        Alert(msg);

    if(send_notification)
    {
        string push_msg = (StringLen(msg) > 255) ? StringSubstr(msg, 0, 255) : msg;
        SendNotification(push_msg);
    }

    if(alert_play_sound)
        PlaySound(alert_sound_file);

    // Lock this direction
    if(is_buy)  { g_alert_lock_L = 1; g_alert_bar_count_L = 0; }
    else        { g_alert_lock_S = 1; g_alert_bar_count_S = 0; }
}

//+------------------------------------------------------------------+
//| TL value calculation                                               |
//+------------------------------------------------------------------+
double TL_CalcValueAtBar(double slope, double intercept, int bar)
{
    return slope * (-bar) + intercept;
}

//+------------------------------------------------------------------+
//| Cleanup all TL objects                                             |
//+------------------------------------------------------------------+
void TL_CleanupLabels()
{
    for(int i = 1; i <= TL_MAX_TRENDLINES; i++)
    {
        string up_label = "TLI_UP_str_" + IntegerToString(i);
        string dn_label = "TLI_DN_str_" + IntegerToString(i);
        if(ObjectFind(ChartID(), up_label) >= 0) ObjectDelete(ChartID(), up_label);
        if(ObjectFind(ChartID(), dn_label) >= 0) ObjectDelete(ChartID(), dn_label);
    }
}

void TL_CleanupAll()
{
    TL_CleanupLabels();
    for(int i = 0; i < TL_MAX_TRENDLINES; i++)
    {
        string up_name = "TLI_UP" + IntegerToString(i + 1);
        string dn_name = "TLI_DN" + IntegerToString(i + 1);
        string up_name2 = "TLI__UP" + IntegerToString(i + 1);
        string dn_name2 = "TLI__DN" + IntegerToString(i + 1);
        if(ObjectFind(ChartID(), up_name) >= 0) ObjectDelete(ChartID(), up_name);
        if(ObjectFind(ChartID(), dn_name) >= 0) ObjectDelete(ChartID(), dn_name);
        if(ObjectFind(ChartID(), up_name2) >= 0) ObjectDelete(ChartID(), up_name2);
        if(ObjectFind(ChartID(), dn_name2) >= 0) ObjectDelete(ChartID(), dn_name2);
    }
}

//+------------------------------------------------------------------+
//| Create/Update trendlines (core algorithm from EA)                  |
//+------------------------------------------------------------------+
void TL_create_optimized(string bias, int point1)
{
    int max_trendlines = MathMin(TL_MAX_TRENDLINES, 20);
    int max_search = 200;
    color tl_color = clrWhite;
    double sym_point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
    ENUM_TIMEFRAMES timeframe = PERIOD_CURRENT;

    int existing_count = (bias == "UP") ? g_tl.UP_count : g_tl.DN_count;

    // ========== PHASE 1: Update existing trendlines ==========
    int valid_count = 0;

    for(int idx = 0; idx < existing_count && idx < TL_MAX_TRENDLINES; idx++)
    {
        datetime anchor_time1, anchor_time2;
        double anchor_price1, anchor_price2;
        bool ray_right_val;
        string tl_name;

        if(bias == "UP")
        {
            anchor_time1  = g_tl.UP_anchor_time1[idx];
            anchor_time2  = g_tl.UP_anchor_time2[idx];
            anchor_price1 = g_tl.UP_anchor_price1[idx];
            anchor_price2 = g_tl.UP_anchor_price2[idx];
            ray_right_val = g_tl.UP_ray_right[idx];
            tl_name       = g_tl.UP_names[idx];
        }
        else
        {
            anchor_time1  = g_tl.DN_anchor_time1[idx];
            anchor_time2  = g_tl.DN_anchor_time2[idx];
            anchor_price1 = g_tl.DN_anchor_price1[idx];
            anchor_price2 = g_tl.DN_anchor_price2[idx];
            ray_right_val = g_tl.DN_ray_right[idx];
            tl_name       = g_tl.DN_names[idx];
        }

        if(anchor_time1 == 0 || anchor_time2 == 0) continue;

        int bar1 = iBarShift(_Symbol, timeframe, anchor_time1);
        int bar2 = iBarShift(_Symbol, timeframe, anchor_time2);

        if(bar1 <= 0 || bar1 > point1 + 50) continue;
        if(bar2 <= 0 || bar2 >= bar1) continue;

        double x1 = -bar1;
        double x2 = -bar2;
        double m = (anchor_price2 - anchor_price1) / (x2 - x1);
        double b = anchor_price1 - m * x1;

        datetime break_time = (bias == "UP") ? g_tl.UP_break_point_time[idx] :
                                               g_tl.DN_break_point_time[idx];

        // If already broken and enough bars passed, remove it
        if(!ray_right_val && break_time > 0)
        {
            int bars_since_break = iBarShift(_Symbol, timeframe, break_time);
            int removal_threshold = TL_broken_cond ? MathMax(7, TL_broken_bars + 1) : 7;
            if(bars_since_break >= removal_threshold)
            {
                if(ObjectFind(ChartID(), tl_name) >= 0)
                    ObjectDelete(ChartID(), tl_name);
                continue;
            }
        }

        // Check for NEW break on bar 0
        if(ray_right_val)
        {
            double tl_value_0 = m * 0 + b;
            double current_close = CachedClose(0);
            double current_high  = CachedHigh(0);
            double current_low   = CachedLow(0);

            bool broken = (bias == "DN" && (current_close > tl_value_0 || current_high > tl_value_0 + sym_point * 5)) ||
                          (bias == "UP" && (current_close < tl_value_0 || current_low < tl_value_0 - sym_point * 5));

            if(broken)
            {
                if(bias == "UP")
                {
                    g_tl.UP_ray_right[idx] = false;
                    g_tl.UP_break_point[idx] = tl_value_0;
                    g_tl.UP_break_point_time[idx] = iTime(_Symbol, timeframe, 0);
                }
                else
                {
                    g_tl.DN_ray_right[idx] = false;
                    g_tl.DN_break_point[idx] = tl_value_0;
                    g_tl.DN_break_point_time[idx] = iTime(_Symbol, timeframe, 0);
                }
                ray_right_val = false;

                if(ObjectFind(ChartID(), tl_name) >= 0)
                    ObjectDelete(ChartID(), tl_name);
                TrendCreate(ChartID(), tl_name, 0, anchor_time1, anchor_price1,
                           iTime(_Symbol, timeframe, 0), tl_value_0,
                           clrGray, STYLE_SOLID, 2, true, false, false, false);
            }
        }

        // Keep this trendline — copy to valid position
        string new_tl_name = "TLI_" + bias + IntegerToString(valid_count + 1);

        if(valid_count != idx)
        {
            if(tl_name != new_tl_name)
            {
                if(ObjectFind(ChartID(), tl_name) >= 0)
                    ObjectDelete(ChartID(), tl_name);
            }

            if(bias == "UP")
            {
                g_tl.UP_slopes[valid_count]          = m;
                g_tl.UP_intercepts[valid_count]      = b;
                g_tl.UP_ray_right[valid_count]       = ray_right_val;
                g_tl.UP_crucial_point[valid_count]   = bar1;
                g_tl.UP_crucial_point2[valid_count]  = bar2;
                g_tl.UP_anchor_time1[valid_count]    = anchor_time1;
                g_tl.UP_anchor_time2[valid_count]    = anchor_time2;
                g_tl.UP_anchor_price1[valid_count]   = anchor_price1;
                g_tl.UP_anchor_price2[valid_count]   = anchor_price2;
                g_tl.UP_names[valid_count]           = new_tl_name;
                g_tl.UP_break_point[valid_count]      = g_tl.UP_break_point[idx];
                g_tl.UP_break_point_time[valid_count] = g_tl.UP_break_point_time[idx];
                g_tl.UP_str_from_anchors[valid_count] = g_tl.UP_str_from_anchors[idx];
            }
            else
            {
                g_tl.DN_slopes[valid_count]          = m;
                g_tl.DN_intercepts[valid_count]      = b;
                g_tl.DN_ray_right[valid_count]       = ray_right_val;
                g_tl.DN_crucial_point[valid_count]   = bar1;
                g_tl.DN_crucial_point2[valid_count]  = bar2;
                g_tl.DN_anchor_time1[valid_count]    = anchor_time1;
                g_tl.DN_anchor_time2[valid_count]    = anchor_time2;
                g_tl.DN_anchor_price1[valid_count]   = anchor_price1;
                g_tl.DN_anchor_price2[valid_count]   = anchor_price2;
                g_tl.DN_names[valid_count]           = new_tl_name;
                g_tl.DN_break_point[valid_count]      = g_tl.DN_break_point[idx];
                g_tl.DN_break_point_time[valid_count] = g_tl.DN_break_point_time[idx];
                g_tl.DN_str_from_anchors[valid_count] = g_tl.DN_str_from_anchors[idx];
            }
        }
        else
        {
            if(bias == "UP")
            {
                g_tl.UP_slopes[valid_count]         = m;
                g_tl.UP_intercepts[valid_count]     = b;
                g_tl.UP_crucial_point[valid_count]  = bar1;
                g_tl.UP_crucial_point2[valid_count] = bar2;
            }
            else
            {
                g_tl.DN_slopes[valid_count]         = m;
                g_tl.DN_intercepts[valid_count]     = b;
                g_tl.DN_crucial_point[valid_count]  = bar1;
                g_tl.DN_crucial_point2[valid_count] = bar2;
            }
            new_tl_name = tl_name;
        }

        // Update visual object
        if(ObjectFind(ChartID(), new_tl_name) < 0)
        {
            if(ray_right_val)
            {
                TrendCreate(ChartID(), new_tl_name, 0, anchor_time1, anchor_price1,
                           anchor_time2, anchor_price2,
                           tl_color, STYLE_SOLID, 2, true, false, false, true);
            }
            else
            {
                double break_price = (bias == "UP") ? g_tl.UP_break_point[valid_count] :
                                                      g_tl.DN_break_point[valid_count];
                datetime break_tm = (bias == "UP") ? g_tl.UP_break_point_time[valid_count] :
                                                     g_tl.DN_break_point_time[valid_count];
                if(break_tm > 0)
                {
                    TrendCreate(ChartID(), new_tl_name, 0, anchor_time1, anchor_price1,
                               break_tm, break_price,
                               clrGray, STYLE_SOLID, 2, true, false, false, false);
                }
            }
        }

        valid_count++;
    }

    // ========== PHASE 2: Search for NEW trendlines ==========
    if(valid_count < max_trendlines)
    {
        int min_bar = MathMax(TL_min_second_bar, 1);
        int POINTx = (bias == "DN") ? CachedHighest(point1, min_bar) :
                                      CachedLowest(point1, min_bar);

        if(POINTx > min_bar)
        {
            int tl_count = valid_count;

            for(int a = 0; a < max_trendlines - valid_count && POINTx > min_bar; a++)
            {
                bool created = false;
                string tl_name = "TLI_" + bias + IntegerToString(tl_count + 1);

                int search_limit = MathMin(POINTx, max_search);
                for(int i = min_bar; i < search_limit; i++)
                {
                    datetime time1 = iTime(_Symbol, timeframe, POINTx);
                    datetime time2 = iTime(_Symbol, timeframe, i);
                    double x1 = -POINTx;
                    double x2 = -i;
                    double price1 = (bias == "DN") ? CachedHigh(POINTx) :
                                                     CachedLow(POINTx);
                    double price2 = (bias == "DN") ? CachedHigh(i) :
                                                     CachedLow(i);

                    if(x2 == x1) continue;
                    double m = (price2 - price1) / (x2 - x1);
                    double b = price1 - m * x1;

                    // Validate trendline
                    bool valid = true;
                    int violation_count = 0;
                    int max_violations = 2;
                    double violation_tolerance = sym_point * 10;

                    for(int n = 1; n < POINTx && valid; n++)
                    {
                        double y_n = m * (-n) + b;
                        if(bias == "DN")
                        {
                            double high_val = CachedHigh(n);
                            if(high_val > y_n + violation_tolerance)
                                valid = false;
                            else if(high_val > y_n + sym_point)
                                violation_count++;
                        }
                        if(bias == "UP")
                        {
                            double low_val = CachedLow(n);
                            if(low_val < y_n - violation_tolerance)
                                valid = false;
                            else if(low_val < y_n - sym_point)
                                violation_count++;
                        }
                        if(violation_count > max_violations)
                            valid = false;
                    }

                    if(valid)
                    {
                        if(tl_count >= TL_MAX_TRENDLINES) break;

                        // Check for break
                        bool is_broken = false;
                        double break_price = 0;
                        datetime break_time = 0;

                        for(int scan = i - 1; scan >= 0; scan--)
                        {
                            double tl_val = m * (-scan) + b;
                            bool bar_broke = false;

                            if(bias == "DN")
                            {
                                double high_val  = CachedHigh(scan);
                                double close_val = CachedClose(scan);
                                bar_broke = (close_val > tl_val) || (high_val > tl_val + sym_point * 5);
                            }
                            else
                            {
                                double low_val   = CachedLow(scan);
                                double close_val = CachedClose(scan);
                                bar_broke = (close_val < tl_val) || (low_val < tl_val - sym_point * 5);
                            }

                            if(bar_broke)
                            {
                                break_price = tl_val;
                                break_time  = iTime(_Symbol, timeframe, scan);
                                is_broken   = true;
                                break;
                            }
                        }

                        // Store new trendline
                        if(bias == "UP")
                        {
                            g_tl.UP_slopes[tl_count]          = m;
                            g_tl.UP_intercepts[tl_count]      = b;
                            g_tl.UP_ray_right[tl_count]       = !is_broken;
                            g_tl.UP_crucial_point[tl_count]   = POINTx;
                            g_tl.UP_crucial_point2[tl_count]  = i;
                            g_tl.UP_anchor_time1[tl_count]    = time1;
                            g_tl.UP_anchor_time2[tl_count]    = time2;
                            g_tl.UP_anchor_price1[tl_count]   = price1;
                            g_tl.UP_anchor_price2[tl_count]   = price2;
                            g_tl.UP_names[tl_count]           = tl_name;
                            g_tl.UP_break_point[tl_count]     = is_broken ? break_price : 0;
                            g_tl.UP_break_point_time[tl_count]= is_broken ? break_time : 0;
                        }
                        else
                        {
                            g_tl.DN_slopes[tl_count]          = m;
                            g_tl.DN_intercepts[tl_count]      = b;
                            g_tl.DN_ray_right[tl_count]       = !is_broken;
                            g_tl.DN_crucial_point[tl_count]   = POINTx;
                            g_tl.DN_crucial_point2[tl_count]  = i;
                            g_tl.DN_anchor_time1[tl_count]    = time1;
                            g_tl.DN_anchor_time2[tl_count]    = time2;
                            g_tl.DN_anchor_price1[tl_count]   = price1;
                            g_tl.DN_anchor_price2[tl_count]   = price2;
                            g_tl.DN_names[tl_count]           = tl_name;
                            g_tl.DN_break_point[tl_count]     = is_broken ? break_price : 0;
                            g_tl.DN_break_point_time[tl_count]= is_broken ? break_time : 0;
                        }

                        // Create visual
                        if(is_broken && break_time > 0)
                        {
                            TrendCreate(ChartID(), tl_name, 0, time1, price1, break_time, break_price,
                                       clrGray, STYLE_SOLID, 2, true, false, false, false);
                        }
                        else
                        {
                            TrendCreate(ChartID(), tl_name, 0, time1, price1, time2, price2,
                                       tl_color, STYLE_SOLID, 2, true, false, false, true);
                        }

                        tl_count++;
                        POINTx = i;  // Chain: next TL starts from second anchor
                        created = true;
                        break;
                    }
                }

                if(!created) break;
            }

            valid_count = tl_count;
        }
    }

    // Update counts
    if(bias == "UP")
        g_tl.UP_count = valid_count;
    else
        g_tl.DN_count = valid_count;
}

//+------------------------------------------------------------------+
//| Calculate strength from anchor touches                             |
//+------------------------------------------------------------------+
void TL_calc_strength()
{
    // UP trendline strengths
    for(int i = 0; i < g_tl.UP_count && i < TL_MAX_TRENDLINES; i++)
    {
        int anchor = 0;
        g_tl.UP_str_from_anchors[i] = 0;

        int crucial = g_tl.UP_crucial_point[i];
        if(crucial <= 5 || crucial >= 5000) continue;

        double m = g_tl.UP_slopes[i];
        double b = g_tl.UP_intercepts[i];

        double running_highest = 0;
        for(int z = 0; z < crucial; z++)
        {
            double h = CachedHigh(z);
            if(h > running_highest) running_highest = h;
            if(z < 5) continue;

            double tl_value  = TL_CalcValueAtBar(m, b, z);
            double low_value = CachedLow(z);

            if(normalization(low_value, tl_value, NormMode) <= TL_str_level_optim &&
               (anchor == 0 || (z - anchor) >= TL_str_bars_optim) &&
               normalization(running_highest, low_value, NormMode) >= TL_str_adr_optim)
            {
                g_tl.UP_str_from_anchors[i]++;
                anchor = z;
            }
        }
    }

    // DN trendline strengths
    for(int i = 0; i < g_tl.DN_count && i < TL_MAX_TRENDLINES; i++)
    {
        int anchor = 0;
        g_tl.DN_str_from_anchors[i] = 0;

        int crucial = g_tl.DN_crucial_point[i];
        if(crucial <= 5 || crucial >= 5000) continue;

        double m = g_tl.DN_slopes[i];
        double b = g_tl.DN_intercepts[i];

        double running_lowest = DBL_MAX;
        for(int z = 0; z < crucial; z++)
        {
            double l = CachedLow(z);
            if(l < running_lowest) running_lowest = l;
            if(z < 5) continue;

            double tl_value   = TL_CalcValueAtBar(m, b, z);
            double high_value = CachedHigh(z);

            if(normalization(tl_value, high_value, NormMode) <= TL_str_level_optim &&
               (anchor == 0 || (z - anchor) >= TL_str_bars_optim) &&
               normalization(high_value, running_lowest, NormMode) >= TL_str_adr_optim)
            {
                g_tl.DN_str_from_anchors[i]++;
                anchor = z;
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Evaluate conditions — returns buy/sell signals                     |
//+------------------------------------------------------------------+
void TL_evaluate_conditions(bool &cond_L, bool &cond_S, bool &cond_OP_L, bool &cond_OP_S)
{
    cond_L = false;
    cond_S = false;
    cond_OP_L = true;
    cond_OP_S = true;

    if(!activate_TL_conditions) return;

    int up_count = g_tl.UP_count;
    int dn_count = g_tl.DN_count;

    // Overall strength
    bool TL_str_overal_cond_L = true;
    bool TL_str_overal_cond_S = true;

    if(TL_str_overal_level != 0)
    {
        int overall_str = 0;
        for(int i = 0; i < up_count && i < TL_MAX_TRENDLINES; i++)
            if(g_tl.UP_ray_right[i])
                overall_str += g_tl.UP_str_from_anchors[i];
        for(int i = 0; i < dn_count && i < TL_MAX_TRENDLINES; i++)
            if(g_tl.DN_ray_right[i])
                overall_str -= g_tl.DN_str_from_anchors[i];

        TL_str_overal_cond_L = overall_str >= TL_str_overal_level;
        TL_str_overal_cond_S = overall_str <= -TL_str_overal_level;
    }

    bool active_short_cond = false, active_long_cond = false;
    bool broken_long_cond = false, broken_short_cond = false;
    bool count_after_short_cond = false, count_after_long_cond = false;

    // Check SHORT conditions (DN trendlines — price near resistance)
    for(int i = 0; i < dn_count && i < TL_MAX_TRENDLINES; i++)
    {
        if(!g_tl.DN_ray_right[i]) continue;

        double m = g_tl.DN_slopes[i];
        double b = g_tl.DN_intercepts[i];
        int crucial = g_tl.DN_crucial_point[i];
        if(crucial <= 0 || crucial >= 5000) continue;

        double tl_val_0 = TL_CalcValueAtBar(m, b, 0);
        double tl_val_1 = TL_CalcValueAtBar(m, b, 1);

        bool price_cond = true, str_cond = true, first_touch_cond = true;

        if(TL_first_touch && TL_to_price_level != 0)
        {
            int highest_bar = CachedHighest(MathMin(crucial, 500), 1);
            if(highest_bar > 0)
            {
                double high_at_highest = CachedHigh(highest_bar);
                first_touch_cond = normalization(tl_val_1, high_at_highest, NormMode) >= TL_to_price_level;
            }
        }

        if(TL_to_price_level != 0)
        {
            double high_0 = CachedHigh(0);
            double high_1 = CachedHigh(1);
            price_cond = first_touch_cond &&
                        normalization(tl_val_0, high_0, NormMode) <= TL_to_price_level &&
                        high_1 <= tl_val_1;
        }

        if(TL_str_level != 0)
            str_cond = g_tl.DN_str_from_anchors[i] >= TL_str_level;

        if(price_cond && str_cond)
        {
            active_short_cond = true;
            if(TL_count_after_level > 0 && !count_after_short_cond)
            {
                int count_after = 0;
                int qualifying_anchor2 = g_tl.DN_crucial_point2[i];
                for(int j = 0; j < dn_count && j < TL_MAX_TRENDLINES; j++)
                {
                    if(j == i) continue;
                    if(!g_tl.DN_ray_right[j]) continue;
                    if(g_tl.DN_crucial_point[j] < qualifying_anchor2)
                        count_after++;
                }
                if(count_after >= TL_count_after_level)
                    count_after_short_cond = true;
            }
        }
        if(active_short_cond && (TL_count_after_level == 0 || count_after_short_cond))
            break;
    }

    // Check LONG conditions (UP trendlines — price near support)
    for(int i = 0; i < up_count && i < TL_MAX_TRENDLINES; i++)
    {
        if(!g_tl.UP_ray_right[i]) continue;

        double m = g_tl.UP_slopes[i];
        double b = g_tl.UP_intercepts[i];
        int crucial = g_tl.UP_crucial_point[i];
        if(crucial <= 0 || crucial >= 5000) continue;

        double tl_val_0 = TL_CalcValueAtBar(m, b, 0);
        double tl_val_1 = TL_CalcValueAtBar(m, b, 1);

        bool price_cond = true, str_cond = true, first_touch_cond = true;

        if(TL_first_touch && TL_to_price_level != 0)
        {
            int lowest_bar = CachedLowest(MathMin(crucial, 500), 1);
            if(lowest_bar > 0)
            {
                double low_at_lowest = CachedLow(lowest_bar);
                first_touch_cond = normalization(low_at_lowest, tl_val_1, NormMode) >= TL_to_price_level;
            }
        }

        if(TL_to_price_level != 0)
        {
            double low_0 = CachedLow(0);
            double low_1 = CachedLow(1);
            price_cond = first_touch_cond &&
                        normalization(low_0, tl_val_0, NormMode) <= TL_to_price_level &&
                        low_1 >= tl_val_1;
        }

        if(TL_str_level != 0)
            str_cond = g_tl.UP_str_from_anchors[i] >= TL_str_level;

        if(price_cond && str_cond)
        {
            active_long_cond = true;
            if(TL_count_after_level > 0 && !count_after_long_cond)
            {
                int count_after = 0;
                int qualifying_anchor2 = g_tl.UP_crucial_point2[i];
                for(int j = 0; j < up_count && j < TL_MAX_TRENDLINES; j++)
                {
                    if(j == i) continue;
                    if(!g_tl.UP_ray_right[j]) continue;
                    if(g_tl.UP_crucial_point[j] < qualifying_anchor2)
                        count_after++;
                }
                if(count_after >= TL_count_after_level)
                    count_after_long_cond = true;
            }
        }
        if(active_long_cond && (TL_count_after_level == 0 || count_after_long_cond))
            break;
    }

    // Broken TL conditions
    if(TL_broken_cond)
    {
        // Broken DN TLs -> LONG signal
        for(int i = 0; i < dn_count && i < TL_MAX_TRENDLINES; i++)
        {
            if(g_tl.DN_ray_right[i]) continue;
            if(g_tl.DN_break_point_time[i] == 0) continue;

            int break_bar = iBarShift(_Symbol, PERIOD_CURRENT, g_tl.DN_break_point_time[i]);
            if(break_bar < 0 || break_bar > TL_broken_bars) continue;

            if(TL_broken_str_level > 0 && g_tl.DN_str_from_anchors[i] < TL_broken_str_level) continue;

            broken_long_cond = true;

            if(TL_count_after_level > 0 && !count_after_long_cond)
            {
                int count_after = 0;
                int qualifying_anchor2 = g_tl.DN_crucial_point2[i];
                for(int j = 0; j < up_count && j < TL_MAX_TRENDLINES; j++)
                {
                    if(!g_tl.UP_ray_right[j]) continue;
                    if(g_tl.UP_crucial_point[j] < qualifying_anchor2)
                        count_after++;
                }
                if(count_after >= TL_count_after_level)
                    count_after_long_cond = true;
            }

            if(broken_long_cond && (TL_count_after_level == 0 || count_after_long_cond))
                break;
        }

        // Broken UP TLs -> SHORT signal
        for(int i = 0; i < up_count && i < TL_MAX_TRENDLINES; i++)
        {
            if(g_tl.UP_ray_right[i]) continue;
            if(g_tl.UP_break_point_time[i] == 0) continue;

            int break_bar = iBarShift(_Symbol, PERIOD_CURRENT, g_tl.UP_break_point_time[i]);
            if(break_bar < 0 || break_bar > TL_broken_bars) continue;

            if(TL_broken_str_level > 0 && g_tl.UP_str_from_anchors[i] < TL_broken_str_level) continue;

            broken_short_cond = true;

            if(TL_count_after_level > 0 && !count_after_short_cond)
            {
                int count_after = 0;
                int qualifying_anchor2 = g_tl.UP_crucial_point2[i];
                for(int j = 0; j < dn_count && j < TL_MAX_TRENDLINES; j++)
                {
                    if(!g_tl.DN_ray_right[j]) continue;
                    if(g_tl.DN_crucial_point[j] < qualifying_anchor2)
                        count_after++;
                }
                if(count_after >= TL_count_after_level)
                    count_after_short_cond = true;
            }

            if(broken_short_cond && (TL_count_after_level == 0 || count_after_short_cond))
                break;
        }
    }

    // Combine conditions
    bool has_active_cond = (TL_to_price_level != 0 || TL_str_level != 0);

    bool any_long_cond_met = true;
    bool any_short_cond_met = true;

    if(has_active_cond)
    {
        any_long_cond_met  = any_long_cond_met && active_long_cond;
        any_short_cond_met = any_short_cond_met && active_short_cond;
    }
    if(TL_broken_cond)
    {
        any_long_cond_met  = any_long_cond_met && broken_long_cond;
        any_short_cond_met = any_short_cond_met && broken_short_cond;
    }
    if(TL_count_after_level > 0)
    {
        any_long_cond_met  = any_long_cond_met && count_after_long_cond;
        any_short_cond_met = any_short_cond_met && count_after_short_cond;
    }

    if(has_active_cond || TL_broken_cond || TL_count_after_level > 0)
    {
        cond_L = any_long_cond_met && TL_str_overal_cond_L;
        cond_S = any_short_cond_met && TL_str_overal_cond_S;
    }
    else
    {
        // If no conditions configured at all, require at least overall strength
        // (when TL_str_overal_level==0 too, no signal — arrows respect condition levels)
        if(TL_str_overal_level > 0)
        {
            cond_L = TL_str_overal_cond_L;
            cond_S = TL_str_overal_cond_S;
        }
        else
        {
            cond_L = false;
            cond_S = false;
        }
    }

    // OP conditions — check distance from active TLs to Bid
    if(TL_OP_level != 0)
    {
        cond_OP_L = true;
        cond_OP_S = true;

        // OP_L: Check if ALL active DN trendlines are at safe distance
        for(int i = 0; i < dn_count && i < TL_MAX_TRENDLINES; i++)
        {
            if(!g_tl.DN_ray_right[i]) continue;
            double tl_val = TL_CalcValueAtBar(g_tl.DN_slopes[i], g_tl.DN_intercepts[i], 0);
            bool str_ok = (TL_str_level == 0) || g_tl.DN_str_from_anchors[i] >= TL_str_level;
            if(str_ok && normalization(tl_val, Bid(), NormMode) < TL_OP_level)
            {
                cond_OP_L = false;
                break;
            }
        }

        // OP_S: Check if ALL active UP trendlines are at safe distance
        for(int i = 0; i < up_count && i < TL_MAX_TRENDLINES; i++)
        {
            if(!g_tl.UP_ray_right[i]) continue;
            double tl_val = TL_CalcValueAtBar(g_tl.UP_slopes[i], g_tl.UP_intercepts[i], 0);
            bool str_ok = (TL_str_level == 0) || g_tl.UP_str_from_anchors[i] >= TL_str_level;
            if(str_ok && normalization(Bid(), tl_val, NormMode) < TL_OP_level)
            {
                cond_OP_S = false;
                break;
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Update visual strength labels and colors                           |
//+------------------------------------------------------------------+
void TL_update_visual_strength()
{
    if(TL_str_level == 0 && !show_TL_str_in_chart) return;

    int color_threshold = MathMax(TL_str_level, 1);  // colorize TLs with str >= threshold (min 1)

    // UP trendlines
    for(int i = 0; i < g_tl.UP_count && i < TL_MAX_TRENDLINES; i++)
    {
        if(!g_tl.UP_ray_right[i]) continue;

        if(g_tl.UP_str_from_anchors[i] >= color_threshold)
        {
            string tl_name = g_tl.UP_names[i];
            if(ObjectFind(ChartID(), tl_name) >= 0)
                ObjectSetInteger(ChartID(), tl_name, OBJPROP_COLOR, TL_UP_color);

            if(show_TL_str_in_chart)
            {
                double up_val = TL_CalcValueAtBar(g_tl.UP_slopes[i], g_tl.UP_intercepts[i], 0);
                int X_chart = 0, Y_chart = 0;
                ChartTimePriceToXY(ChartID(), 0, iTime(_Symbol, PERIOD_CURRENT, 0), up_val, X_chart, Y_chart);

                string label_name = "TLI_UP_str_" + IntegerToString(i + 1);
                LabelCreate(ChartID(), label_name, 0, X_chart, Y_chart, CORNER_LEFT_UPPER,
                           IntegerToString(g_tl.UP_str_from_anchors[i]), "Tahoma", 8, TL_UP_color);
            }
        }
    }

    // DN trendlines
    for(int i = 0; i < g_tl.DN_count && i < TL_MAX_TRENDLINES; i++)
    {
        if(!g_tl.DN_ray_right[i]) continue;

        if(g_tl.DN_str_from_anchors[i] >= color_threshold)
        {
            string tl_name = g_tl.DN_names[i];
            if(ObjectFind(ChartID(), tl_name) >= 0)
                ObjectSetInteger(ChartID(), tl_name, OBJPROP_COLOR, TL_DN_color);

            if(show_TL_str_in_chart)
            {
                double dn_val = TL_CalcValueAtBar(g_tl.DN_slopes[i], g_tl.DN_intercepts[i], 0);
                int X_chart = 0, Y_chart = 0;
                ChartTimePriceToXY(ChartID(), 0, iTime(_Symbol, PERIOD_CURRENT, 0), dn_val, X_chart, Y_chart);

                string label_name = "TLI_DN_str_" + IntegerToString(i + 1);
                LabelCreate(ChartID(), label_name, 0, X_chart, Y_chart - 15, CORNER_LEFT_UPPER,
                           IntegerToString(g_tl.DN_str_from_anchors[i]), "Tahoma", 8, TL_DN_color);
            }
        }
    }
}

//+------------------------------------------------------------------+
//| OnInit                                                             |
//+------------------------------------------------------------------+
int OnInit()
{
    // Setup buffers
    SetIndexBuffer(0, BuySignalBuffer, INDICATOR_DATA);
    SetIndexBuffer(1, SellSignalBuffer, INDICATOR_DATA);

    PlotIndexSetInteger(0, PLOT_ARROW, 233);  // Up arrow
    PlotIndexSetInteger(1, PLOT_ARROW, 234);  // Down arrow

    PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);

    // Initialize TL data
    g_tl.Initialize();
    g_last_bar_time = 0;

    IndicatorSetString(INDICATOR_SHORTNAME, "TL Method (" + IntegerToString(TL_bars) + ")");

    return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| OnDeinit                                                           |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    // Clean up all chart objects
    TL_CleanupAll();
    ChartRedraw(ChartID());

    // Release ATR handle
    if(g_atr_handle != INVALID_HANDLE)
    {
        IndicatorRelease(g_atr_handle);
        g_atr_handle = INVALID_HANDLE;
    }
}

//+------------------------------------------------------------------+
//| OnCalculate                                                        |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
    if(rates_total < TL_bars + 10) return 0;

    // Initialize empty values on first calculation
    if(prev_calculated == 0)
    {
        ArrayInitialize(BuySignalBuffer, EMPTY_VALUE);
        ArrayInitialize(SellSignalBuffer, EMPTY_VALUE);
        TL_CleanupAll();       // R3-#1: delete stale chart objects before reinit
        g_tl.Initialize();
        g_tl.first_run = 0;
        // Reset alert cooldowns
        g_alert_lock_L = 0; g_alert_lock_S = 0;
        g_alert_bar_count_L = 0; g_alert_bar_count_S = 0;
        g_alert_last_bar_time = 0;
        g_arrow_buy_bar = 0; g_arrow_sell_bar = 0;
    }

    // Detect new bar
    bool new_bar = IsNewBar();

    // Check if recalculation needed
    bool timeframe_changed = (g_tl.last_timeframe != _Period);

    if(timeframe_changed)
    {
        g_tl.last_timeframe = _Period;
        g_tl.first_run = 0;
        g_tl.UP_count = 0;
        g_tl.DN_count = 0;
        TL_CleanupAll();
    }

    bool needs_recalc = (g_tl.first_run < 2) || new_bar || timeframe_changed;

    if(needs_recalc)
    {
        RefreshPriceCache(TL_bars + MathMax(MathMax(TL_min_second_bar, 1), 50) + 10);
        TL_CleanupLabels();

        if(timeframe_changed)
        {
            g_tl.UP_count = 0;
            g_tl.DN_count = 0;
        }

        g_tl.needs_redraw = true;

        // Create/Update trendlines
        TL_create_optimized("UP", TL_bars);
        TL_create_optimized("DN", TL_bars);

        if(new_bar)
            g_tl.first_run = 0;
    }

    g_tl.first_run++;

    // Fix #3: Only recalculate strength and update visuals on new bar / recalc
    if(needs_recalc)
    {
        TL_calc_strength();
        TL_update_visual_strength();
    }

    // Alert cooldown — must tick every call to count bars for cooldown
    AlertCooldownTick();

    // Evaluate conditions — decoupled from show_signals so alerts work independently
    if(activate_TL_conditions && needs_recalc)
    {
        bool cond_L = false, cond_S = false;
        bool cond_OP_L = true, cond_OP_S = true;
        TL_evaluate_conditions(cond_L, cond_S, cond_OP_L, cond_OP_S);

        // Combine entry + OP conditions
        bool buy_signal  = cond_L && cond_OP_L;
        bool sell_signal = cond_S && cond_OP_S;

        int bar0 = rates_total - 1;

        // Arrow + alert cooldown tracking
        datetime cur_bar_time = iTime(_Symbol, PERIOD_CURRENT, 0);

        // Write arrows with cooldown + preserve on same bar's subsequent ticks
        if(show_signals)
        {
            double arrow_offset = MathMax(GetATRValue() * 0.5, _Point * 20);

            // BUY arrow
            if(buy_signal && g_alert_lock_L == 0)
            {
                BuySignalBuffer[bar0] = low[bar0] - arrow_offset;
                g_arrow_buy_bar = cur_bar_time;
            }
            else if(g_arrow_buy_bar == cur_bar_time)
            {
                BuySignalBuffer[bar0] = low[bar0] - arrow_offset;  // preserve on same bar
            }
            else
            {
                BuySignalBuffer[bar0] = EMPTY_VALUE;
            }

            // SELL arrow
            if(sell_signal && g_alert_lock_S == 0)
            {
                SellSignalBuffer[bar0] = high[bar0] + arrow_offset;
                g_arrow_sell_bar = cur_bar_time;
            }
            else if(g_arrow_sell_bar == cur_bar_time)
            {
                SellSignalBuffer[bar0] = high[bar0] + arrow_offset;  // preserve on same bar
            }
            else
            {
                SellSignalBuffer[bar0] = EMPTY_VALUE;
            }
        }
        else
        {
            BuySignalBuffer[bar0]  = EMPTY_VALUE;
            SellSignalBuffer[bar0] = EMPTY_VALUE;
        }

        // Fire alerts regardless of show_signals
        if(buy_signal && g_alert_lock_L == 0)
            TL_FireAlert(true);
        if(sell_signal && g_alert_lock_S == 0)
            TL_FireAlert(false);
    }
    else if(needs_recalc)
    {
        int bar0 = rates_total - 1;
        BuySignalBuffer[bar0]  = EMPTY_VALUE;
        SellSignalBuffer[bar0] = EMPTY_VALUE;
    }

    // Fix #4: Redraw only when trendlines changed
    if(g_tl.needs_redraw)
    {
        ChartRedraw(ChartID());
        g_tl.needs_redraw = false;
    }

    return rates_total;
}
//+------------------------------------------------------------------+
