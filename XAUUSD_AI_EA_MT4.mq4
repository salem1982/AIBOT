Let me display all EA files for you to copy and upload:
Action: file_editor view /app/mt4_ea/XAUUSD_AI_EA_MT4.mq4
Observation: /app/mt4_ea/XAUUSD_AI_EA_MT4.mq4:
1|//+------------------------------------------------------------------+
2|//|                                      XAUUSD_AI_EA_MT4.mq4        |
3|//|                        AI-Powered Gold Trading Expert Advisor     |
4|//|                                    MetaTrader 4 Version           |
5|//+------------------------------------------------------------------+
6|#property copyright "XAUUSD AI Trading Platform"
7|#property link      "https://smart-mt5-ea.preview.emergentagent.com"
8|#property version   "1.00"
9|#property description "AI/ML Powered XAUUSD Trading EA for MT4"
10|#property strict
11|
12|//+------------------------------------------------------------------+
13|//| Input Parameters                                                  |
14|//+------------------------------------------------------------------+
15|extern string     Section1          = "=== TRADING SETTINGS ===";
16|extern int        InpTimeframe      = 5;              // Timeframe (minutes)
17|extern double     InpRiskPercent    = 1.0;            // Risk Per Trade (%)
18|extern double     InpMaxDailyLoss   = 3.0;            // Max Daily Loss (%)
19|extern int        InpMaxOpenTrades  = 3;              // Max Open Trades
20|extern int        InpMagicNumber    = 123456;         // Magic Number
21|extern int        InpSlippage       = 30;             // Slippage (points)
22|
23|extern string     Section2          = "=== STRATEGY PARAMETERS ===";
24|extern int        InpRSIPeriod      = 14;             // RSI Period
25|extern int        InpRSIOversold    = 30;             // RSI Oversold Level
26|extern int        InpRSIOverbought  = 70;             // RSI Overbought Level
27|extern int        InpMACDFast       = 12;             // MACD Fast EMA
28|extern int        InpMACDSlow       = 26;             // MACD Slow EMA
29|extern int        InpMACDSignal     = 9;              // MACD Signal
30|extern int        InpATRPeriod      = 14;             // ATR Period
31|extern double     InpATRMultiplierSL = 2.0;           // ATR Multiplier for SL
32|extern double     InpATRMultiplierTP = 4.0;           // ATR Multiplier for TP
33|
34|extern string     Section3          = "=== RISK MANAGEMENT ===";
35|extern bool       InpUseTrailingSL  = true;           // Use Trailing Stop
36|extern double     InpTrailingStart  = 1.5;            // Trailing Start (ATR mult)
37|extern double     InpTrailingStep   = 0.5;            // Trailing Step (ATR mult)
38|extern bool       InpUseBreakeven   = true;           // Use Break-Even
39|extern double     InpBreakevenStart = 1.0;            // Break-Even Start (ATR mult)
40|
41|extern string     Section4          = "=== SESSION FILTER ===";
42|extern bool       InpUseSessionFilter = true;         // Use Session Filter
43|extern int        InpSessionStartHour = 8;            // Session Start Hour
44|extern int        InpSessionEndHour   = 17;           // Session End Hour
45|extern bool       InpTradeFriday      = false;        // Trade on Friday
46|
47|extern string     Section5          = "=== NEWS FILTER ===";
48|extern bool       InpUseNewsFilter  = true;           // Enable News Filter
49|extern int        InpMinutesBeforeNews = 30;          // Minutes Before News
50|extern int        InpMinutesAfterNews  = 15;          // Minutes After News
51|
52|//+------------------------------------------------------------------+
53|//| Global Variables                                                  |
54|//+------------------------------------------------------------------+
55|double dailyStartBalance;
56|double dailyPnL;
57|datetime lastTradeTime;
58|datetime currentDay;
59|int timeframe;
60|
61|//+------------------------------------------------------------------+
62|//| Expert initialization function                                    |
63|//+------------------------------------------------------------------+
64|int OnInit()
65|{
66|   // Convert timeframe input to MT4 constant
67|   switch(InpTimeframe)
68|   {
69|      case 1:  timeframe = PERIOD_M1;  break;
70|      case 5:  timeframe = PERIOD_M5;  break;
71|      case 15: timeframe = PERIOD_M15; break;
72|      case 30: timeframe = PERIOD_M30; break;
73|      case 60: timeframe = PERIOD_H1;  break;
74|      case 240: timeframe = PERIOD_H4; break;
75|      case 1440: timeframe = PERIOD_D1; break;
76|      default: timeframe = PERIOD_M5;
77|   }
78|   
79|   // Initialize daily tracking
80|   dailyStartBalance = AccountBalance();
81|   dailyPnL = 0;
82|   currentDay = iTime(Symbol(), PERIOD_D1, 0);
83|   lastTradeTime = 0;
84|   
85|   Print("XAUUSD AI EA MT4 initialized!");
86|   Print("Risk per trade: ", InpRiskPercent, "%");
87|   Print("Timeframe: M", InpTimeframe);
88|   
89|   return(INIT_SUCCEEDED);
90|}
91|
92|//+------------------------------------------------------------------+
93|//| Expert deinitialization function                                  |
94|//+------------------------------------------------------------------+
95|void OnDeinit(const int reason)
96|{
97|   Comment("");
98|   Print("XAUUSD AI EA MT4 stopped. Reason: ", reason);
99|}
100|
101|//+------------------------------------------------------------------+
102|//| Expert tick function                                              |
103|//+------------------------------------------------------------------+
104|void OnTick()
105|{
106|   // Check for new day
107|   datetime newDay = iTime(Symbol(), PERIOD_D1, 0);
108|   if(newDay != currentDay)
109|   {
110|      currentDay = newDay;
111|      dailyStartBalance = AccountBalance();
112|      dailyPnL = 0;
113|      Print("New trading day. Balance: ", dailyStartBalance);
114|   }
115|   
116|   // Calculate daily PnL
117|   dailyPnL = (AccountBalance() - dailyStartBalance) / dailyStartBalance * 100;
118|   
119|   // Check daily loss limit
120|   if(dailyPnL <= -InpMaxDailyLoss)
121|   {
122|      Comment("Daily loss limit reached: ", DoubleToStr(dailyPnL, 2), "%");
123|      return;
124|   }
125|   
126|   // Manage existing positions
127|   ManagePositions();
128|   
129|   // Check if we can open new trades
130|   if(!CanOpenNewTrade())
131|      return;
132|   
133|   // Check for new bar
134|   static datetime lastBarTime = 0;
135|   datetime currentBarTime = iTime(Symbol(), timeframe, 0);
136|   if(currentBarTime == lastBarTime)
137|      return;
138|   lastBarTime = currentBarTime;
139|   
140|   // Get indicator values
141|   double rsi = iRSI(Symbol(), timeframe, InpRSIPeriod, PRICE_CLOSE, 0);
142|   double macd = iMACD(Symbol(), timeframe, InpMACDFast, InpMACDSlow, InpMACDSignal, PRICE_CLOSE, MODE_MAIN, 0);
143|   double macdSignal = iMACD(Symbol(), timeframe, InpMACDFast, InpMACDSlow, InpMACDSignal, PRICE_CLOSE, MODE_SIGNAL, 0);
144|   double atr = iATR(Symbol(), timeframe, InpATRPeriod, 0);
145|   double ma20 = iMA(Symbol(), timeframe, 20, 0, MODE_SMA, PRICE_CLOSE, 0);
146|   double ma50 = iMA(Symbol(), timeframe, 50, 0, MODE_SMA, PRICE_CLOSE, 0);
147|   
148|   double bid = MarketInfo(Symbol(), MODE_BID);
149|   double ask = MarketInfo(Symbol(), MODE_ASK);
150|   
151|   // Get trade signal
152|   int signal = GetTradeSignal(rsi, macd, macdSignal, bid, ma20, ma50);
153|   
154|   // Update chart display
155|   UpdateChartComment(rsi, macd, macdSignal, atr, signal);
156|   
157|   if(signal == 0)
158|      return;
159|   
160|   // Calculate lot size
161|   double lotSize = CalculateLotSize(atr);
162|   if(lotSize <= 0)
163|      return;
164|   
165|   // Normalize SL and TP
166|   double point = MarketInfo(Symbol(), MODE_POINT);
167|   int digits = (int)MarketInfo(Symbol(), MODE_DIGITS);
168|   
169|   // Execute trade
170|   int ticket = -1;
171|   
172|   if(signal == 1) // BUY
173|   {
174|      double sl = NormalizeDouble(bid - (atr * InpATRMultiplierSL), digits);
175|      double tp = NormalizeDouble(bid + (atr * InpATRMultiplierTP), digits);
176|      
177|      ticket = OrderSend(Symbol(), OP_BUY, lotSize, ask, InpSlippage, sl, tp, 
178|                         "XAUUSD AI EA BUY", InpMagicNumber, 0, clrGreen);
179|      
180|      if(ticket > 0)
181|      {
182|         Print("BUY order #", ticket, " opened. Lot: ", lotSize, " SL: ", sl, " TP: ", tp);
183|         lastTradeTime = TimeCurrent();
184|      }
185|      else
186|      {
187|         Print("BUY order failed. Error: ", GetLastError());
188|      }
189|   }
190|   else if(signal == -1) // SELL
191|   {
192|      double sl = NormalizeDouble(ask + (atr * InpATRMultiplierSL), digits);
193|      double tp = NormalizeDouble(ask - (atr * InpATRMultiplierTP), digits);
194|      
195|      ticket = OrderSend(Symbol(), OP_SELL, lotSize, bid, InpSlippage, sl, tp,
196|                         "XAUUSD AI EA SELL", InpMagicNumber, 0, clrRed);
197|      
198|      if(ticket > 0)
199|      {
200|         Print("SELL order #", ticket, " opened. Lot: ", lotSize, " SL: ", sl, " TP: ", tp);
201|         lastTradeTime = TimeCurrent();
202|      }
203|      else
204|      {
205|         Print("SELL order failed. Error: ", GetLastError());
206|      }
207|   }
208|}
209|
210|//+------------------------------------------------------------------+
211|//| Get trade signal                                                  |
212|//+------------------------------------------------------------------+
213|int GetTradeSignal(double rsi, double macd, double macdSignal, double price, double ma20, double ma50)
214|{
215|   int bullishPoints = 0;
216|   int bearishPoints = 0;
217|   
218|   // RSI Signal (Primary - 2 points)
219|   if(rsi < InpRSIOversold)
220|      bullishPoints += 2;
221|   else if(rsi > InpRSIOverbought)
222|      bearishPoints += 2;
223|   
224|   // MACD Confirmation (1 point)
225|   if(macd > macdSignal)
226|      bullishPoints += 1;
227|   else if(macd < macdSignal)
228|      bearishPoints += 1;
229|   
230|   // Trend Filter (1 point)
231|   if(price > ma20 && ma20 > ma50)
232|      bullishPoints += 1;
233|   else if(price < ma20 && ma20 < ma50)
234|      bearishPoints += 1;
235|   
236|   // Generate signal (need RSI + confirmation)
237|   if(bullishPoints >= 3 && rsi < InpRSIOversold)
238|      return 1;  // BUY
239|   
240|   if(bearishPoints >= 3 && rsi > InpRSIOverbought)
241|      return -1; // SELL
242|   
243|   return 0; // NO SIGNAL
244|}
245|
246|//+------------------------------------------------------------------+
247|//| Check if we can open new trade                                    |
248|//+------------------------------------------------------------------+
249|bool CanOpenNewTrade()
250|{
251|   // Check max open trades
252|   if(CountOpenTrades() >= InpMaxOpenTrades)
253|      return false;
254|   
255|   // Check session filter
256|   if(InpUseSessionFilter && !IsWithinTradingSession())
257|      return false;
258|   
259|   // Check Friday filter
260|   if(!InpTradeFriday && DayOfWeek() == 5)
261|      return false;
262|   
263|   // Check news filter
264|   if(InpUseNewsFilter && IsNearNewsEvent())
265|      return false;
266|   
267|   // Minimum time between trades
268|   if(TimeCurrent() - lastTradeTime < PeriodSeconds(timeframe) * 2)
269|      return false;
270|   
271|   return true;
272|}
273|
274|//+------------------------------------------------------------------+
275|//| Count open trades with our magic number                           |
276|//+------------------------------------------------------------------+
277|int CountOpenTrades()
278|{
279|   int count = 0;
280|   for(int i = OrdersTotal() - 1; i >= 0; i--)
281|   {
282|      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
283|      {
284|         if(OrderSymbol() == Symbol() && OrderMagicNumber() == InpMagicNumber)
285|         {
286|            if(OrderType() == OP_BUY || OrderType() == OP_SELL)
287|               count++;
288|         }
289|      }
290|   }
291|   return count;
292|}
293|
294|//+------------------------------------------------------------------+
295|//| Check if within trading session                                   |
296|//+------------------------------------------------------------------+
297|bool IsWithinTradingSession()
298|{
299|   int currentHour = Hour();
300|   
301|   if(InpSessionStartHour < InpSessionEndHour)
302|      return (currentHour >= InpSessionStartHour && currentHour < InpSessionEndHour);
303|   else
304|      return (currentHour >= InpSessionStartHour || currentHour < InpSessionEndHour);
305|}
306|
307|//+------------------------------------------------------------------+
308|//| Check if near high-impact news                                    |
309|//+------------------------------------------------------------------+
310|bool IsNearNewsEvent()
311|{
312|   int hour = Hour();
313|   int minute = Minute();
314|   int totalMinutes = hour * 60 + minute;
315|   
316|   // NFP/CPI time: 13:30 GMT
317|   int newsTime1 = 13 * 60 + 30;
318|   if(MathAbs(totalMinutes - newsTime1) < InpMinutesBeforeNews)
319|      return true;
320|   
321|   // FOMC time: 19:00 GMT
322|   int newsTime2 = 19 * 60;
323|   if(MathAbs(totalMinutes - newsTime2) < InpMinutesBeforeNews)
324|      return true;
325|   
326|   return false;
327|}
328|
329|//+------------------------------------------------------------------+
330|//| Calculate lot size based on risk                                  |
331|//+------------------------------------------------------------------+
332|double CalculateLotSize(double atr)
333|{
334|   double balance = AccountBalance();
335|   double riskAmount = balance * InpRiskPercent / 100;
336|   
337|   // Get tick value
338|   double tickValue = MarketInfo(Symbol(), MODE_TICKVALUE);
339|   double tickSize = MarketInfo(Symbol(), MODE_TICKSIZE);
340|   double pipValue = tickValue / tickSize;
341|   
342|   // SL distance
343|   double slDistance = atr * InpATRMultiplierSL;
344|   
345|   // Calculate lot size
346|   double lotSize = riskAmount / (slDistance * pipValue);
347|   
348|   // Apply constraints
349|   double minLot = MarketInfo(Symbol(), MODE_MINLOT);
350|   double maxLot = MarketInfo(Symbol(), MODE_MAXLOT);
351|   double lotStep = MarketInfo(Symbol(), MODE_LOTSTEP);
352|   
353|   lotSize = MathFloor(lotSize / lotStep) * lotStep;
354|   lotSize = MathMax(minLot, MathMin(maxLot, lotSize));
355|   
356|   return NormalizeDouble(lotSize, 2);
357|}
358|
359|//+------------------------------------------------------------------+
360|//| Manage existing positions                                         |
361|//+------------------------------------------------------------------+
362|void ManagePositions()
363|{
364|   double atr = iATR(Symbol(), timeframe, InpATRPeriod, 0);
365|   int digits = (int)MarketInfo(Symbol(), MODE_DIGITS);
366|   
367|   for(int i = OrdersTotal() - 1; i >= 0; i--)
368|   {
369|      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
370|         continue;
371|      
372|      if(OrderSymbol() != Symbol() || OrderMagicNumber() != InpMagicNumber)
373|         continue;
374|      
375|      int orderType = OrderType();
376|      if(orderType != OP_BUY && orderType != OP_SELL)
377|         continue;
378|      
379|      double openPrice = OrderOpenPrice();
380|      double currentSL = OrderStopLoss();
381|      double currentTP = OrderTakeProfit();
382|      double currentPrice = (orderType == OP_BUY) ? Bid : Ask;
383|      
384|      // Break-Even
385|      if(InpUseBreakeven)
386|      {
387|         double beDistance = atr * InpBreakevenStart;
388|         double beOffset = atr * 0.1;
389|         
390|         if(orderType == OP_BUY)
391|         {
392|            if(Bid >= openPrice + beDistance && currentSL < openPrice)
393|            {
394|               double newSL = NormalizeDouble(openPrice + beOffset, digits);
395|               if(OrderModify(OrderTicket(), openPrice, newSL, currentTP, 0, clrBlue))
396|                  Print("Break-even set for BUY #", OrderTicket());
397|            }
398|         }
399|         else if(orderType == OP_SELL)
400|         {
401|            if(Ask <= openPrice - beDistance && currentSL > openPrice)
402|            {
403|               double newSL = NormalizeDouble(openPrice - beOffset, digits);
404|               if(OrderModify(OrderTicket(), openPrice, newSL, currentTP, 0, clrBlue))
405|                  Print("Break-even set for SELL #", OrderTicket());
406|            }
407|         }
408|      }
409|      
410|      // Trailing Stop
411|      if(InpUseTrailingSL)
412|      {
413|         double trailStart = atr * InpTrailingStart;
414|         double trailStep = atr * InpTrailingStep;
415|         
416|         if(orderType == OP_BUY)
417|         {
418|            if(Bid >= openPrice + trailStart)
419|            {
420|               double newSL = NormalizeDouble(Bid - trailStep, digits);
421|               if(newSL > currentSL + Point)
422|               {
423|                  if(OrderModify(OrderTicket(), openPrice, newSL, currentTP, 0, clrGreen))
424|                     Print("Trailing SL updated for BUY #", OrderTicket());
425|               }
426|            }
427|         }
428|         else if(orderType == OP_SELL)
429|         {
430|            if(Ask <= openPrice - trailStart)
431|            {
432|               double newSL = NormalizeDouble(Ask + trailStep, digits);
433|               if(newSL < currentSL - Point)
434|               {
435|                  if(OrderModify(OrderTicket(), openPrice, newSL, currentTP, 0, clrRed))
436|                     Print("Trailing SL updated for SELL #", OrderTicket());
437|               }
438|            }
439|         }
440|      }
441|   }
442|}
443|
444|//+------------------------------------------------------------------+
445|//| Update chart comment                                              |
446|//+------------------------------------------------------------------+
447|void UpdateChartComment(double rsi, double macd, double macdSignal, double atr, int signal)
448|{
449|   string signalText = "WAIT";
450|   if(signal == 1) signalText = "BUY SIGNAL";
451|   else if(signal == -1) signalText = "SELL SIGNAL";
452|   
453|   string sessionStatus = InpUseSessionFilter ? (IsWithinTradingSession() ? "Active" : "Closed") : "Off";
454|   string newsStatus = InpUseNewsFilter ? (IsNearNewsEvent() ? "PAUSED" : "Clear") : "Off";
455|   
456|   Comment(
457|      "\n",
458|      "══════════════════════════════════\n",
459|      "    XAUUSD AI EA MT4 v1.0\n",
460|      "══════════════════════════════════\n",
461|      "Signal: ", signalText, "\n",
462|      "──────────────────────────────────\n",
463|      "RSI (14): ", DoubleToStr(rsi, 2), "\n",
464|      "MACD: ", DoubleToStr(macd, 5), "\n",
465|      "ATR: ", DoubleToStr(atr, 2), "\n",
466|      "──────────────────────────────────\n",
467|      "Open Trades: ", CountOpenTrades(), " / ", InpMaxOpenTrades, "\n",
468|      "Daily P&L: ", DoubleToStr(dailyPnL, 2), "%\n",
469|      "Session: ", sessionStatus, "\n",
470|      "News: ", newsStatus, "\n",
471|      "──────────────────────────────────\n",
472|      "Risk: ", DoubleToStr(InpRiskPercent, 1), "% | Max Loss: ", DoubleToStr(InpMaxDailyLoss, 1), "%\n",
473|      "══════════════════════════════════"
474|   );
475|}
476|
477|//+------------------------------------------------------------------+
478|//| Get period seconds helper                                         |
479|//+------------------------------------------------------------------+
480|int PeriodSeconds(int period)
481|{
482|   return period * 60;
483|}
484|//+------------------------------------------------------------------+
485|