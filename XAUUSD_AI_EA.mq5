
Action: file_editor view /app/mt5_ea/XAUUSD_AI_EA.mq5
Observation: /app/mt5_ea/XAUUSD_AI_EA.mq5:
1|//+------------------------------------------------------------------+
2|//|                                    XAUUSD_AI_EA.mq5              |
3|//|                        AI-Powered Gold Trading Expert Advisor     |
4|//|                              Based on Research & ML Signals       |
5|//+------------------------------------------------------------------+
6|#property copyright "XAUUSD AI Trading Platform"
7|#property link      "https://smart-mt5-ea.preview.emergentagent.com"
8|#property version   "1.00"
9|#property description "AI/ML Powered XAUUSD Trading EA with News Filter"
10|#property strict
11|
12|#include <Trade\Trade.mqh>
13|#include <Trade\PositionInfo.mqh>
14|#include <Trade\AccountInfo.mqh>
15|#include <Indicators\Trend.mqh>
16|#include <Indicators\Oscilators.mqh>
17|
18|//+------------------------------------------------------------------+
19|//| Input Parameters                                                  |
20|//+------------------------------------------------------------------+
21|input group "=== TRADING SETTINGS ==="
22|input ENUM_TIMEFRAMES   InpTimeframe        = PERIOD_M5;      // Timeframe
23|input double            InpRiskPercent      = 1.0;            // Risk Per Trade (%)
24|input double            InpMaxDailyLoss     = 3.0;            // Max Daily Loss (%)
25|input int               InpMaxOpenTrades    = 3;              // Max Open Trades
26|input int               InpMagicNumber      = 123456;         // Magic Number
27|
28|input group "=== STRATEGY PARAMETERS ==="
29|input int               InpRSIPeriod        = 14;             // RSI Period
30|input int               InpRSIOversold      = 30;             // RSI Oversold Level
31|input int               InpRSIOverbought    = 70;             // RSI Overbought Level
32|input int               InpMACDFast         = 12;             // MACD Fast EMA
33|input int               InpMACDSlow         = 26;             // MACD Slow EMA
34|input int               InpMACDSignal       = 9;              // MACD Signal
35|input int               InpATRPeriod        = 14;             // ATR Period
36|input double            InpATRMultiplierSL  = 2.0;            // ATR Multiplier for SL
37|input double            InpATRMultiplierTP  = 4.0;            // ATR Multiplier for TP (1:2 RR)
38|
39|input group "=== RISK MANAGEMENT ==="
40|input bool              InpUseTrailingSL    = true;           // Use Trailing Stop
41|input double            InpTrailingStart    = 1.5;            // Trailing Start (ATR multiplier)
42|input double            InpTrailingStep     = 0.5;            // Trailing Step (ATR multiplier)
43|input bool              InpUseBreakeven     = true;           // Use Break-Even
44|input double            InpBreakevenStart   = 1.0;            // Break-Even Start (ATR multiplier)
45|input double            InpBreakevenOffset  = 0.1;            // Break-Even Offset (ATR multiplier)
46|
47|input group "=== SESSION FILTER ==="
48|input bool              InpUseSessionFilter = true;           // Use Session Filter
49|input int               InpSessionStartHour = 8;              // Session Start Hour (Server Time)
50|input int               InpSessionEndHour   = 17;             // Session End Hour (Server Time)
51|input bool              InpTradeFriday      = false;          // Trade on Friday
52|
53|input group "=== NEWS FILTER ==="
54|input bool              InpUseNewsFilter    = true;           // Enable News Filter
55|input int               InpMinutesBeforeNews= 30;             // Minutes Before High-Impact News
56|input int               InpMinutesAfterNews = 15;             // Minutes After High-Impact News
57|
58|input group "=== API SIGNALS (OPTIONAL) ==="
59|input bool              InpUseAPISignals    = false;          // Use API Signals for Confirmation
60|input string            InpAPIUrl           = "https://smart-mt5-ea.preview.emergentagent.com/api"; // API URL
61|input double            InpMinConfidence    = 0.7;            // Minimum Signal Confidence
62|
63|//+------------------------------------------------------------------+
64|//| Global Variables                                                  |
65|//+------------------------------------------------------------------+
66|CTrade         trade;
67|CPositionInfo  positionInfo;
68|CAccountInfo   accountInfo;
69|
70|int handleRSI;
71|int handleMACD;
72|int handleATR;
73|int handleMA20;
74|int handleMA50;
75|
76|double dailyStartBalance;
77|double dailyPnL;
78|datetime lastTradeTime;
79|datetime currentDay;
80|
81|//+------------------------------------------------------------------+
82|//| Expert initialization function                                    |
83|//+------------------------------------------------------------------+
84|int OnInit()
85|{
86|   // Set magic number
87|   trade.SetExpertMagicNumber(InpMagicNumber);
88|   trade.SetDeviationInPoints(30);
89|   trade.SetTypeFilling(ORDER_FILLING_IOC);
90|   
91|   // Initialize indicators
92|   handleRSI = iRSI(_Symbol, InpTimeframe, InpRSIPeriod, PRICE_CLOSE);
93|   handleMACD = iMACD(_Symbol, InpTimeframe, InpMACDFast, InpMACDSlow, InpMACDSignal, PRICE_CLOSE);
94|   handleATR = iATR(_Symbol, InpTimeframe, InpATRPeriod);
95|   handleMA20 = iMA(_Symbol, InpTimeframe, 20, 0, MODE_SMA, PRICE_CLOSE);
96|   handleMA50 = iMA(_Symbol, InpTimeframe, 50, 0, MODE_SMA, PRICE_CLOSE);
97|   
98|   if(handleRSI == INVALID_HANDLE || handleMACD == INVALID_HANDLE || 
99|      handleATR == INVALID_HANDLE || handleMA20 == INVALID_HANDLE || handleMA50 == INVALID_HANDLE)
100|   {
101|      Print("Error creating indicators!");
102|      return INIT_FAILED;
103|   }
104|   
105|   // Initialize daily tracking
106|   dailyStartBalance = accountInfo.Balance();
107|   dailyPnL = 0;
108|   currentDay = iTime(_Symbol, PERIOD_D1, 0);
109|   lastTradeTime = 0;
110|   
111|   Print("XAUUSD AI EA initialized successfully!");
112|   Print("Risk per trade: ", InpRiskPercent, "%");
113|   Print("Max daily loss: ", InpMaxDailyLoss, "%");
114|   
115|   return INIT_SUCCEEDED;
116|}
117|
118|//+------------------------------------------------------------------+
119|//| Expert deinitialization function                                  |
120|//+------------------------------------------------------------------+
121|void OnDeinit(const int reason)
122|{
123|   IndicatorRelease(handleRSI);
124|   IndicatorRelease(handleMACD);
125|   IndicatorRelease(handleATR);
126|   IndicatorRelease(handleMA20);
127|   IndicatorRelease(handleMA50);
128|   
129|   Print("XAUUSD AI EA deinitialized. Reason: ", reason);
130|}
131|
132|//+------------------------------------------------------------------+
133|//| Expert tick function                                              |
134|//+------------------------------------------------------------------+
135|void OnTick()
136|{
137|   // Check for new day - reset daily PnL
138|   datetime newDay = iTime(_Symbol, PERIOD_D1, 0);
139|   if(newDay != currentDay)
140|   {
141|      currentDay = newDay;
142|      dailyStartBalance = accountInfo.Balance();
143|      dailyPnL = 0;
144|      Print("New trading day started. Balance: ", dailyStartBalance);
145|   }
146|   
147|   // Calculate current daily PnL
148|   dailyPnL = (accountInfo.Balance() - dailyStartBalance) / dailyStartBalance * 100;
149|   
150|   // Check daily loss limit
151|   if(dailyPnL <= -InpMaxDailyLoss)
152|   {
153|      Comment("Daily loss limit reached: ", DoubleToString(dailyPnL, 2), "%. Trading paused.");
154|      return;
155|   }
156|   
157|   // Manage existing positions
158|   ManagePositions();
159|   
160|   // Check if we can open new trades
161|   if(!CanOpenNewTrade())
162|      return;
163|   
164|   // Check for new bar
165|   static datetime lastBarTime = 0;
166|   datetime currentBarTime = iTime(_Symbol, InpTimeframe, 0);
167|   if(currentBarTime == lastBarTime)
168|      return;
169|   lastBarTime = currentBarTime;
170|   
171|   // Get indicator values
172|   double rsi[], macd[], macdSignal[], atr[], ma20[], ma50[];
173|   
174|   if(!GetIndicatorValues(rsi, macd, macdSignal, atr, ma20, ma50))
175|      return;
176|   
177|   // Get current price
178|   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
179|   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
180|   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
181|   
182|   // Check trading conditions
183|   int signal = GetTradeSignal(rsi[0], macd[0], macdSignal[0], bid, ma20[0], ma50[0]);
184|   
185|   if(signal == 0)
186|      return;
187|   
188|   // Calculate position size
189|   double lotSize = CalculateLotSize(atr[0]);
190|   if(lotSize <= 0)
191|      return;
192|   
193|   // Calculate SL and TP
194|   double sl, tp;
195|   
196|   if(signal == 1) // BUY
197|   {
198|      sl = bid - (atr[0] * InpATRMultiplierSL);
199|      tp = bid + (atr[0] * InpATRMultiplierTP);
200|      
201|      if(trade.Buy(lotSize, _Symbol, ask, sl, tp, "XAUUSD AI EA - BUY"))
202|      {
203|         Print("BUY order placed. Lot: ", lotSize, " SL: ", sl, " TP: ", tp);
204|         lastTradeTime = TimeCurrent();
205|      }
206|   }
207|   else if(signal == -1) // SELL
208|   {
209|      sl = ask + (atr[0] * InpATRMultiplierSL);
210|      tp = ask - (atr[0] * InpATRMultiplierTP);
211|      
212|      if(trade.Sell(lotSize, _Symbol, bid, sl, tp, "XAUUSD AI EA - SELL"))
213|      {
214|         Print("SELL order placed. Lot: ", lotSize, " SL: ", sl, " TP: ", tp);
215|         lastTradeTime = TimeCurrent();
216|      }
217|   }
218|   
219|   // Update comment
220|   UpdateChartComment(rsi[0], macd[0], macdSignal[0], atr[0], signal);
221|}
222|
223|//+------------------------------------------------------------------+
224|//| Get indicator values                                              |
225|//+------------------------------------------------------------------+
226|bool GetIndicatorValues(double &rsi[], double &macd[], double &macdSignal[], 
227|                        double &atr[], double &ma20[], double &ma50[])
228|{
229|   ArraySetAsSeries(rsi, true);
230|   ArraySetAsSeries(macd, true);
231|   ArraySetAsSeries(macdSignal, true);
232|   ArraySetAsSeries(atr, true);
233|   ArraySetAsSeries(ma20, true);
234|   ArraySetAsSeries(ma50, true);
235|   
236|   if(CopyBuffer(handleRSI, 0, 0, 3, rsi) < 3) return false;
237|   if(CopyBuffer(handleMACD, 0, 0, 3, macd) < 3) return false;
238|   if(CopyBuffer(handleMACD, 1, 0, 3, macdSignal) < 3) return false;
239|   if(CopyBuffer(handleATR, 0, 0, 3, atr) < 3) return false;
240|   if(CopyBuffer(handleMA20, 0, 0, 3, ma20) < 3) return false;
241|   if(CopyBuffer(handleMA50, 0, 0, 3, ma50) < 3) return false;
242|   
243|   return true;
244|}
245|
246|//+------------------------------------------------------------------+
247|//| Get trade signal                                                  |
248|//+------------------------------------------------------------------+
249|int GetTradeSignal(double rsi, double macd, double macdSignal, double price, double ma20, double ma50)
250|{
251|   int signal = 0;
252|   int bullishPoints = 0;
253|   int bearishPoints = 0;
254|   
255|   // RSI Signal (Primary)
256|   if(rsi < InpRSIOversold)
257|      bullishPoints += 2;
258|   else if(rsi > InpRSIOverbought)
259|      bearishPoints += 2;
260|   
261|   // MACD Signal (Confirmation)
262|   if(macd > macdSignal)
263|      bullishPoints += 1;
264|   else if(macd < macdSignal)
265|      bearishPoints += 1;
266|   
267|   // Trend Filter (MA)
268|   if(price > ma20 && ma20 > ma50)
269|      bullishPoints += 1;
270|   else if(price < ma20 && ma20 < ma50)
271|      bearishPoints += 1;
272|   
273|   // Generate signal based on points
274|   // Need RSI + at least one confirmation
275|   if(bullishPoints >= 3 && rsi < InpRSIOversold)
276|      signal = 1;  // BUY
277|   else if(bearishPoints >= 3 && rsi > InpRSIOverbought)
278|      signal = -1; // SELL
279|   
280|   return signal;
281|}
282|
283|//+------------------------------------------------------------------+
284|//| Check if we can open new trade                                    |
285|//+------------------------------------------------------------------+
286|bool CanOpenNewTrade()
287|{
288|   // Check max open trades
289|   int openTrades = CountOpenTrades();
290|   if(openTrades >= InpMaxOpenTrades)
291|   {
292|      return false;
293|   }
294|   
295|   // Check session filter
296|   if(InpUseSessionFilter && !IsWithinTradingSession())
297|   {
298|      return false;
299|   }
300|   
301|   // Check Friday filter
302|   MqlDateTime timeStruct;
303|   TimeToStruct(TimeCurrent(), timeStruct);
304|   if(!InpTradeFriday && timeStruct.day_of_week == 5)
305|   {
306|      return false;
307|   }
308|   
309|   // Check news filter (simplified - checks time around common news hours)
310|   if(InpUseNewsFilter && IsNearNewsEvent())
311|   {
312|      return false;
313|   }
314|   
315|   // Minimum time between trades (prevent overtrading)
316|   if(TimeCurrent() - lastTradeTime < PeriodSeconds(InpTimeframe) * 2)
317|   {
318|      return false;
319|   }
320|   
321|   return true;
322|}
323|
324|//+------------------------------------------------------------------+
325|//| Count open trades with our magic number                           |
326|//+------------------------------------------------------------------+
327|int CountOpenTrades()
328|{
329|   int count = 0;
330|   for(int i = PositionsTotal() - 1; i >= 0; i--)
331|   {
332|      if(positionInfo.SelectByIndex(i))
333|      {
334|         if(positionInfo.Symbol() == _Symbol && positionInfo.Magic() == InpMagicNumber)
335|            count++;
336|      }
337|   }
338|   return count;
339|}
340|
341|//+------------------------------------------------------------------+
342|//| Check if within trading session                                   |
343|//+------------------------------------------------------------------+
344|bool IsWithinTradingSession()
345|{
346|   MqlDateTime timeStruct;
347|   TimeToStruct(TimeCurrent(), timeStruct);
348|   
349|   int currentHour = timeStruct.hour;
350|   
351|   if(InpSessionStartHour < InpSessionEndHour)
352|   {
353|      return (currentHour >= InpSessionStartHour && currentHour < InpSessionEndHour);
354|   }
355|   else
356|   {
357|      return (currentHour >= InpSessionStartHour || currentHour < InpSessionEndHour);
358|   }
359|}
360|
361|//+------------------------------------------------------------------+
362|//| Check if near high-impact news event                              |
363|//+------------------------------------------------------------------+
364|bool IsNearNewsEvent()
365|{
366|   // Common high-impact news times (simplified check)
367|   // NFP: First Friday of month, 8:30 EST (13:30 GMT)
368|   // FOMC: 14:00 EST (19:00 GMT)
369|   // CPI: Usually 8:30 EST (13:30 GMT)
370|   
371|   MqlDateTime timeStruct;
372|   TimeToStruct(TimeCurrent(), timeStruct);
373|   
374|   // Check around common news release times (13:00-14:30 GMT and 18:00-20:00 GMT)
375|   int hour = timeStruct.hour;
376|   int minute = timeStruct.min;
377|   int totalMinutes = hour * 60 + minute;
378|   
379|   // 8:30 AM EST = 13:30 GMT (NFP, CPI time)
380|   int newsTime1 = 13 * 60 + 30;
381|   if(MathAbs(totalMinutes - newsTime1) < InpMinutesBeforeNews)
382|      return true;
383|   
384|   // 2:00 PM EST = 19:00 GMT (FOMC time)  
385|   int newsTime2 = 19 * 60;
386|   if(MathAbs(totalMinutes - newsTime2) < InpMinutesBeforeNews)
387|      return true;
388|   
389|   return false;
390|}
391|
392|//+------------------------------------------------------------------+
393|//| Calculate lot size based on risk                                  |
394|//+------------------------------------------------------------------+
395|double CalculateLotSize(double atr)
396|{
397|   double balance = accountInfo.Balance();
398|   double riskAmount = balance * InpRiskPercent / 100;
399|   
400|   // Calculate pip value
401|   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
402|   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
403|   double pipValue = tickValue / tickSize;
404|   
405|   // SL distance in price
406|   double slDistance = atr * InpATRMultiplierSL;
407|   
408|   // Calculate lot size
409|   double lotSize = riskAmount / (slDistance * pipValue);
410|   
411|   // Apply lot constraints
412|   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
413|   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
414|   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
415|   
416|   // Round to lot step
417|   lotSize = MathFloor(lotSize / lotStep) * lotStep;
418|   
419|   // Apply min/max constraints
420|   if(lotSize < minLot) lotSize = minLot;
421|   if(lotSize > maxLot) lotSize = maxLot;
422|   
423|   // Additional safety - max 5% of balance per trade
424|   double maxLotByBalance = balance * 0.05 / (SymbolInfoDouble(_Symbol, SYMBOL_MARGIN_INITIAL) + 0.001);
425|   if(lotSize > maxLotByBalance) lotSize = maxLotByBalance;
426|   
427|   return NormalizeDouble(lotSize, 2);
428|}
429|
430|//+------------------------------------------------------------------+
431|//| Manage existing positions (trailing, breakeven)                   |
432|//+------------------------------------------------------------------+
433|void ManagePositions()
434|{
435|   double atr[];
436|   ArraySetAsSeries(atr, true);
437|   if(CopyBuffer(handleATR, 0, 0, 1, atr) < 1)
438|      return;
439|   
440|   for(int i = PositionsTotal() - 1; i >= 0; i--)
441|   {
442|      if(!positionInfo.SelectByIndex(i))
443|         continue;
444|      
445|      if(positionInfo.Symbol() != _Symbol || positionInfo.Magic() != InpMagicNumber)
446|         continue;
447|      
448|      double openPrice = positionInfo.PriceOpen();
449|      double currentSL = positionInfo.StopLoss();
450|      double currentTP = positionInfo.TakeProfit();
451|      double currentPrice = positionInfo.PriceCurrent();
452|      double profit = positionInfo.Profit();
453|      
454|      // Break-Even
455|      if(InpUseBreakeven && currentSL != openPrice)
456|      {
457|         double breakEvenTrigger = atr[0] * InpBreakevenStart;
458|         double breakEvenOffset = atr[0] * InpBreakevenOffset;
459|         
460|         if(positionInfo.PositionType() == POSITION_TYPE_BUY)
461|         {
462|            if(currentPrice >= openPrice + breakEvenTrigger && currentSL < openPrice)
463|            {
464|               double newSL = openPrice + breakEvenOffset;
465|               trade.PositionModify(positionInfo.Ticket(), newSL, currentTP);
466|               Print("Break-even set for BUY position. New SL: ", newSL);
467|            }
468|         }
469|         else if(positionInfo.PositionType() == POSITION_TYPE_SELL)
470|         {
471|            if(currentPrice <= openPrice - breakEvenTrigger && currentSL > openPrice)
472|            {
473|               double newSL = openPrice - breakEvenOffset;
474|               trade.PositionModify(positionInfo.Ticket(), newSL, currentTP);
475|               Print("Break-even set for SELL position. New SL: ", newSL);
476|            }
477|         }
478|      }
479|      
480|      // Trailing Stop
481|      if(InpUseTrailingSL)
482|      {
483|         double trailingStart = atr[0] * InpTrailingStart;
484|         double trailingStep = atr[0] * InpTrailingStep;
485|         
486|         if(positionInfo.PositionType() == POSITION_TYPE_BUY)
487|         {
488|            if(currentPrice >= openPrice + trailingStart)
489|            {
490|               double newSL = currentPrice - trailingStep;
491|               if(newSL > currentSL + SymbolInfoDouble(_Symbol, SYMBOL_POINT))
492|               {
493|                  trade.PositionModify(positionInfo.Ticket(), newSL, currentTP);
494|                  Print("Trailing stop updated for BUY. New SL: ", newSL);
495|               }
496|            }
497|         }
498|         else if(positionInfo.PositionType() == POSITION_TYPE_SELL)
499|         {
500|            if(currentPrice <= openPrice - trailingStart)
501|            {
502|               double newSL = currentPrice + trailingStep;
503|               if(newSL < currentSL - SymbolInfoDouble(_Symbol, SYMBOL_POINT))
504|               {
505|                  trade.PositionModify(positionInfo.Ticket(), newSL, currentTP);
506|                  Print("Trailing stop updated for SELL. New SL: ", newSL);
507|               }
508|            }
509|         }
510|      }
511|   }
512|}
513|
514|//+------------------------------------------------------------------+
515|//| Update chart comment                                              |
516|//+------------------------------------------------------------------+
517|void UpdateChartComment(double rsi, double macd, double macdSignal, double atr, int signal)
518|{
519|   string signalText = "WAIT";
520|   color signalColor = clrGray;
521|   
522|   if(signal == 1)
523|   {
524|      signalText = "BUY SIGNAL";
525|      signalColor = clrLime;
526|   }
527|   else if(signal == -1)
528|   {
529|      signalText = "SELL SIGNAL";
530|      signalColor = clrRed;
531|   }
532|   
533|   string sessionStatus = InpUseSessionFilter ? (IsWithinTradingSession() ? "Active" : "Closed") : "Disabled";
534|   string newsStatus = InpUseNewsFilter ? (IsNearNewsEvent() ? "HIGH IMPACT - PAUSED" : "Clear") : "Disabled";
535|   
536|   string comment = StringFormat(
537|      "══════════════════════════════════\n"
538|      "    XAUUSD AI TRADING EA v1.0\n"
539|      "══════════════════════════════════\n"
540|      "Signal: %s\n"
541|      "──────────────────────────────────\n"
542|      "RSI (14): %.2f\n"
543|      "MACD: %.5f | Signal: %.5f\n"
544|      "ATR (14): %.2f\n"
545|      "──────────────────────────────────\n"
546|      "Open Trades: %d / %d\n"
547|      "Daily P&L: %.2f%%\n"
548|      "Session: %s\n"
549|      "News Filter: %s\n"
550|      "──────────────────────────────────\n"
551|      "Risk/Trade: %.1f%%\n"
552|      "Max Daily Loss: %.1f%%\n"
553|      "══════════════════════════════════",
554|      signalText,
555|      rsi,
556|      macd, macdSignal,
557|      atr,
558|      CountOpenTrades(), InpMaxOpenTrades,
559|      dailyPnL,
560|      sessionStatus,
561|      newsStatus,
562|      InpRiskPercent,
563|      InpMaxDailyLoss
564|   );
565|   
566|   Comment(comment);
567|}
568|
569|//+------------------------------------------------------------------+
570|//| OnTrade - Handle trade events                                     |
571|//+------------------------------------------------------------------+
572|void OnTrade()
573|{
574|   // Log trade events
575|   Print("Trade event occurred. Open positions: ", CountOpenTrades());
576|}
577|
578|//+------------------------------------------------------------------+
579|