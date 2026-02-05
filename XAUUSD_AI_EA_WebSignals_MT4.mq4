
Action: file_editor view /app/mt4_ea/XAUUSD_AI_EA_WebSignals_MT4.mq4
Observation: /app/mt4_ea/XAUUSD_AI_EA_WebSignals_MT4.mq4:
1|//+------------------------------------------------------------------+
2|//|                              XAUUSD_AI_EA_WebSignals_MT4.mq4     |
3|//|                  AI-Powered EA with Web API - MT4 Version         |
4|//+------------------------------------------------------------------+
5|#property copyright "XAUUSD AI Trading Platform"
6|#property version   "1.00"
7|#property description "Fetches ML signals from web API - MT4 Version"
8|#property strict
9|
10|//+------------------------------------------------------------------+
11|//| Input Parameters                                                  |
12|//+------------------------------------------------------------------+
13|extern string     Section1          = "=== API SETTINGS ===";
14|extern string     InpAPIBaseUrl     = "https://smart-mt5-ea.preview.emergentagent.com"; // API URL
15|extern int        InpAPITimeout     = 5000;           // API Timeout (ms)
16|extern double     InpMinConfidence  = 0.65;           // Min Signal Confidence
17|
18|extern string     Section2          = "=== TRADING SETTINGS ===";
19|extern double     InpRiskPercent    = 1.0;            // Risk Per Trade (%)
20|extern double     InpMaxDailyLoss   = 3.0;            // Max Daily Loss (%)
21|extern int        InpMaxOpenTrades  = 3;              // Max Open Trades
22|extern int        InpMagicNumber    = 789012;         // Magic Number
23|extern int        InpSlippage       = 30;             // Slippage (points)
24|
25|extern string     Section3          = "=== SIGNAL SETTINGS ===";
26|extern bool       InpRequireAPISignal = true;         // Require API Confirmation
27|extern bool       InpUseLocalRSI    = true;           // Use Local RSI Check
28|extern int        InpRSIPeriod      = 14;             // RSI Period
29|extern int        InpRSIOversold    = 30;             // RSI Oversold
30|extern int        InpRSIOverbought  = 70;             // RSI Overbought
31|
32|extern string     Section4          = "=== RISK MANAGEMENT ===";
33|extern int        InpATRPeriod      = 14;             // ATR Period
34|extern double     InpATRMultSL      = 2.0;            // ATR Multiplier SL
35|extern double     InpATRMultTP      = 4.0;            // ATR Multiplier TP
36|extern bool       InpUseTrailingSL  = true;           // Use Trailing Stop
37|extern bool       InpUseBreakeven   = true;           // Use Break-Even
38|
39|//+------------------------------------------------------------------+
40|//| Global Variables                                                  |
41|//+------------------------------------------------------------------+
42|datetime lastAPICall;
43|string lastAPISignal;
44|double lastAPIConfidence;
45|double lastAPISL;
46|double lastAPITP;
47|datetime lastTradeTime;
48|
49|//+------------------------------------------------------------------+
50|//| Expert initialization                                             |
51|//+------------------------------------------------------------------+
52|int OnInit()
53|{
54|   lastAPICall = 0;
55|   lastAPISignal = "NONE";
56|   lastAPIConfidence = 0;
57|   lastAPISL = 0;
58|   lastAPITP = 0;
59|   lastTradeTime = 0;
60|   
61|   Print("XAUUSD AI EA WebSignals MT4 initialized!");
62|   Print("API URL: ", InpAPIBaseUrl);
63|   Print("IMPORTANT: Add URL to Tools->Options->Expert Advisors->Allow WebRequest");
64|   
65|   return(INIT_SUCCEEDED);
66|}
67|
68|//+------------------------------------------------------------------+
69|//| Expert deinitialization                                           |
70|//+------------------------------------------------------------------+
71|void OnDeinit(const int reason)
72|{
73|   Comment("");
74|   Print("XAUUSD AI EA WebSignals MT4 stopped.");
75|}
76|
77|//+------------------------------------------------------------------+
78|//| Expert tick function                                              |
79|//+------------------------------------------------------------------+
80|void OnTick()
81|{
82|   // Manage existing positions
83|   ManagePositions();
84|   
85|   // Check max trades
86|   if(CountOpenTrades() >= InpMaxOpenTrades)
87|      return;
88|   
89|   // Check for new M5 bar
90|   static datetime lastBar = 0;
91|   datetime currentBar = iTime(Symbol(), PERIOD_M5, 0);
92|   if(currentBar == lastBar)
93|      return;
94|   lastBar = currentBar;
95|   
96|   // Fetch API signal
97|   FetchAPISignal();
98|   
99|   // Get local indicators
100|   double rsi = iRSI(Symbol(), PERIOD_M5, InpRSIPeriod, PRICE_CLOSE, 0);
101|   double atr = iATR(Symbol(), PERIOD_M5, InpATRPeriod, 0);
102|   
103|   // Get final signal
104|   int signal = GetFinalSignal(rsi);
105|   
106|   // Update display
107|   UpdateComment(rsi, signal);
108|   
109|   if(signal == 0)
110|      return;
111|   
112|   // Calculate lot size
113|   double lotSize = CalculateLotSize(atr);
114|   if(lotSize <= 0)
115|      return;
116|   
117|   // Execute trade
118|   int digits = (int)MarketInfo(Symbol(), MODE_DIGITS);
119|   int ticket = -1;
120|   
121|   if(signal == 1) // BUY
122|   {
123|      double sl = (lastAPISL > 0) ? lastAPISL : NormalizeDouble(Bid - atr * InpATRMultSL, digits);
124|      double tp = (lastAPITP > 0) ? lastAPITP : NormalizeDouble(Bid + atr * InpATRMultTP, digits);
125|      
126|      ticket = OrderSend(Symbol(), OP_BUY, lotSize, Ask, InpSlippage, sl, tp,
127|                         "AI Signal BUY", InpMagicNumber, 0, clrGreen);
128|      
129|      if(ticket > 0)
130|      {
131|         Print("BUY #", ticket, " | Confidence: ", lastAPIConfidence);
132|         lastTradeTime = TimeCurrent();
133|      }
134|   }
135|   else if(signal == -1) // SELL
136|   {
137|      double sl = (lastAPISL > 0) ? lastAPISL : NormalizeDouble(Ask + atr * InpATRMultSL, digits);
138|      double tp = (lastAPITP > 0) ? lastAPITP : NormalizeDouble(Ask - atr * InpATRMultTP, digits);
139|      
140|      ticket = OrderSend(Symbol(), OP_SELL, lotSize, Bid, InpSlippage, sl, tp,
141|                         "AI Signal SELL", InpMagicNumber, 0, clrRed);
142|      
143|      if(ticket > 0)
144|      {
145|         Print("SELL #", ticket, " | Confidence: ", lastAPIConfidence);
146|         lastTradeTime = TimeCurrent();
147|      }
148|   }
149|}
150|
151|//+------------------------------------------------------------------+
152|//| Fetch signal from API                                             |
153|//+------------------------------------------------------------------+
154|void FetchAPISignal()
155|{
156|   // Throttle API calls (30 seconds minimum)
157|   if(TimeCurrent() - lastAPICall < 30)
158|      return;
159|   
160|   string url = InpAPIBaseUrl + "/api/signals/generate";
161|   string headers = "Content-Type: application/json\r\n";
162|   char post[];
163|   char result[];
164|   string resultHeaders;
165|   
166|   ResetLastError();
167|   
168|   int res = WebRequest("GET", url, headers, InpAPITimeout, post, result, resultHeaders);
169|   
170|   lastAPICall = TimeCurrent();
171|   
172|   if(res == -1)
173|   {
174|      int err = GetLastError();
175|      Print("API Error: ", err);
176|      if(err == 4060)
177|         Print("Add URL to: Tools->Options->Expert Advisors->Allow WebRequest");
178|      return;
179|   }
180|   
181|   if(res != 200)
182|   {
183|      Print("API Status: ", res);
184|      return;
185|   }
186|   
187|   // Parse response
188|   string response = CharArrayToString(result);
189|   
190|   lastAPISignal = ExtractJSONString(response, "signal_type");
191|   lastAPIConfidence = ExtractJSONDouble(response, "confidence");
192|   lastAPISL = ExtractJSONDouble(response, "stop_loss");
193|   lastAPITP = ExtractJSONDouble(response, "take_profit");
194|   
195|   Print("API Signal: ", lastAPISignal, " | Conf: ", DoubleToStr(lastAPIConfidence * 100, 1), "%");
196|}
197|
198|//+------------------------------------------------------------------+
199|//| Extract string from JSON                                          |
200|//+------------------------------------------------------------------+
201|string ExtractJSONString(string json, string key)
202|{
203|   string search = "\"" + key + "\":\"";
204|   int start = StringFind(json, search);
205|   if(start == -1) return "";
206|   
207|   start += StringLen(search);
208|   int end = StringFind(json, "\"", start);
209|   if(end == -1) return "";
210|   
211|   return StringSubstr(json, start, end - start);
212|}
213|
214|//+------------------------------------------------------------------+
215|//| Extract double from JSON                                          |
216|//+------------------------------------------------------------------+
217|double ExtractJSONDouble(string json, string key)
218|{
219|   string search = "\"" + key + "\":";
220|   int start = StringFind(json, search);
221|   if(start == -1) return 0;
222|   
223|   start += StringLen(search);
224|   
225|   int end = start;
226|   int len = StringLen(json);
227|   while(end < len)
228|   {
229|      int ch = StringGetChar(json, end);
230|      if(ch != '.' && ch != '-' && (ch < '0' || ch > '9'))
231|         break;
232|      end++;
233|   }
234|   
235|   return StrToDouble(StringSubstr(json, start, end - start));
236|}
237|
238|//+------------------------------------------------------------------+
239|//| Get final trading signal                                          |
240|//+------------------------------------------------------------------+
241|int GetFinalSignal(double rsi)
242|{
243|   int apiDir = 0;
244|   int localDir = 0;
245|   
246|   // API signal
247|   if(lastAPIConfidence >= InpMinConfidence)
248|   {
249|      if(lastAPISignal == "BUY") apiDir = 1;
250|      else if(lastAPISignal == "SELL") apiDir = -1;
251|   }
252|   
253|   // Local RSI
254|   if(InpUseLocalRSI)
255|   {
256|      if(rsi < InpRSIOversold) localDir = 1;
257|      else if(rsi > InpRSIOverbought) localDir = -1;
258|   }
259|   
260|   // Combine signals
261|   if(InpRequireAPISignal)
262|   {
263|      if(apiDir != 0 && apiDir == localDir)
264|         return apiDir;
265|      if(!InpUseLocalRSI && apiDir != 0)
266|         return apiDir;
267|   }
268|   else
269|   {
270|      return localDir;
271|   }
272|   
273|   return 0;
274|}
275|
276|//+------------------------------------------------------------------+
277|//| Count open trades                                                 |
278|//+------------------------------------------------------------------+
279|int CountOpenTrades()
280|{
281|   int count = 0;
282|   for(int i = OrdersTotal() - 1; i >= 0; i--)
283|   {
284|      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
285|      {
286|         if(OrderSymbol() == Symbol() && OrderMagicNumber() == InpMagicNumber)
287|         {
288|            if(OrderType() == OP_BUY || OrderType() == OP_SELL)
289|               count++;
290|         }
291|      }
292|   }
293|   return count;
294|}
295|
296|//+------------------------------------------------------------------+
297|//| Calculate lot size                                                |
298|//+------------------------------------------------------------------+
299|double CalculateLotSize(double atr)
300|{
301|   double balance = AccountBalance();
302|   double risk = balance * InpRiskPercent / 100;
303|   
304|   double tickVal = MarketInfo(Symbol(), MODE_TICKVALUE);
305|   double tickSize = MarketInfo(Symbol(), MODE_TICKSIZE);
306|   double pipVal = tickVal / tickSize;
307|   
308|   double slDist = atr * InpATRMultSL;
309|   double lots = risk / (slDist * pipVal);
310|   
311|   double minLot = MarketInfo(Symbol(), MODE_MINLOT);
312|   double maxLot = MarketInfo(Symbol(), MODE_MAXLOT);
313|   double lotStep = MarketInfo(Symbol(), MODE_LOTSTEP);
314|   
315|   lots = MathFloor(lots / lotStep) * lotStep;
316|   lots = MathMax(minLot, MathMin(maxLot, lots));
317|   
318|   return NormalizeDouble(lots, 2);
319|}
320|
321|//+------------------------------------------------------------------+
322|//| Manage positions                                                  |
323|//+------------------------------------------------------------------+
324|void ManagePositions()
325|{
326|   double atr = iATR(Symbol(), PERIOD_M5, InpATRPeriod, 0);
327|   int digits = (int)MarketInfo(Symbol(), MODE_DIGITS);
328|   
329|   for(int i = OrdersTotal() - 1; i >= 0; i--)
330|   {
331|      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
332|         continue;
333|      if(OrderSymbol() != Symbol() || OrderMagicNumber() != InpMagicNumber)
334|         continue;
335|      
336|      int type = OrderType();
337|      if(type != OP_BUY && type != OP_SELL)
338|         continue;
339|      
340|      double open = OrderOpenPrice();
341|      double sl = OrderStopLoss();
342|      double tp = OrderTakeProfit();
343|      
344|      // Break-even
345|      if(InpUseBreakeven)
346|      {
347|         double beDist = atr * 1.0;
348|         
349|         if(type == OP_BUY && Bid >= open + beDist && sl < open)
350|         {
351|            double newSL = NormalizeDouble(open + atr * 0.1, digits);
352|            OrderModify(OrderTicket(), open, newSL, tp, 0, clrBlue);
353|         }
354|         else if(type == OP_SELL && Ask <= open - beDist && sl > open)
355|         {
356|            double newSL = NormalizeDouble(open - atr * 0.1, digits);
357|            OrderModify(OrderTicket(), open, newSL, tp, 0, clrBlue);
358|         }
359|      }
360|      
361|      // Trailing stop
362|      if(InpUseTrailingSL)
363|      {
364|         double trailDist = atr * 1.5;
365|         double trailStep = atr * 0.5;
366|         
367|         if(type == OP_BUY && Bid >= open + trailDist)
368|         {
369|            double newSL = NormalizeDouble(Bid - trailStep, digits);
370|            if(newSL > sl)
371|               OrderModify(OrderTicket(), open, newSL, tp, 0, clrGreen);
372|         }
373|         else if(type == OP_SELL && Ask <= open - trailDist)
374|         {
375|            double newSL = NormalizeDouble(Ask + trailStep, digits);
376|            if(newSL < sl)
377|               OrderModify(OrderTicket(), open, newSL, tp, 0, clrRed);
378|         }
379|      }
380|   }
381|}
382|
383|//+------------------------------------------------------------------+
384|//| Update chart comment                                              |
385|//+------------------------------------------------------------------+
386|void UpdateComment(double rsi, int signal)
387|{
388|   string sigStr = (signal == 1) ? "BUY" : (signal == -1) ? "SELL" : "WAIT";
389|   
390|   Comment(
391|      "\n",
392|      "═══════════════════════════════════\n",
393|      "  XAUUSD AI EA - Web Signals MT4\n",
394|      "═══════════════════════════════════\n",
395|      "API Signal: ", lastAPISignal, " (", DoubleToStr(lastAPIConfidence * 100, 1), "%)\n",
396|      "Local RSI: ", DoubleToStr(rsi, 2), "\n",
397|      "Final: ", sigStr, "\n",
398|      "───────────────────────────────────\n",
399|      "Open: ", CountOpenTrades(), " / ", InpMaxOpenTrades, "\n",
400|      "Last API: ", TimeToStr(lastAPICall, TIME_MINUTES), "\n",
401|      "═══════════════════════════════════"
402|   );
403|}
404|//+------------------------------------------------------------------+
405|