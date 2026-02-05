
Action: file_editor view /app/mt5_ea/XAUUSD_AI_EA_WebSignals.mq5
Observation: /app/mt5_ea/XAUUSD_AI_EA_WebSignals.mq5:
1|//+------------------------------------------------------------------+
2|//|                                XAUUSD_AI_EA_WebSignals.mq5       |
3|//|            AI-Powered EA with Web API Signal Integration          |
4|//+------------------------------------------------------------------+
5|#property copyright "XAUUSD AI Trading Platform"
6|#property version   "1.10"
7|#property description "Fetches ML signals from web API for trade confirmation"
8|
9|#include <Trade\Trade.mqh>
10|#include <Trade\PositionInfo.mqh>
11|#include <Trade\AccountInfo.mqh>
12|
13|//+------------------------------------------------------------------+
14|//| Input Parameters                                                  |
15|//+------------------------------------------------------------------+
16|input group "=== API SETTINGS ==="
17|input string            InpAPIBaseUrl       = "https://smart-mt5-ea.preview.emergentagent.com"; // API Base URL
18|input int               InpAPITimeout       = 5000;           // API Timeout (ms)
19|input double            InpMinConfidence    = 0.65;           // Minimum Signal Confidence
20|
21|input group "=== TRADING SETTINGS ==="
22|input double            InpRiskPercent      = 1.0;            // Risk Per Trade (%)
23|input double            InpMaxDailyLoss     = 3.0;            // Max Daily Loss (%)
24|input int               InpMaxOpenTrades    = 3;              // Max Open Trades
25|input int               InpMagicNumber      = 789012;         // Magic Number
26|
27|input group "=== SIGNAL CONFIRMATION ==="
28|input bool              InpRequireAPISignal = true;           // Require API Signal Confirmation
29|input bool              InpUseLocalRSI      = true;           // Also Check Local RSI
30|input int               InpRSIPeriod        = 14;             // RSI Period
31|input int               InpRSIOversold      = 30;             // RSI Oversold
32|input int               InpRSIOverbought    = 70;             // RSI Overbought
33|
34|input group "=== RISK MANAGEMENT ==="
35|input int               InpATRPeriod        = 14;             // ATR Period
36|input double            InpATRMultSL        = 2.0;            // ATR Multiplier for SL
37|input double            InpATRMultTP        = 4.0;            // ATR Multiplier for TP
38|input bool              InpUseTrailingSL    = true;           // Use Trailing Stop
39|input bool              InpUseBreakeven     = true;           // Use Break-Even
40|
41|//+------------------------------------------------------------------+
42|//| Global Variables                                                  |
43|//+------------------------------------------------------------------+
44|CTrade         trade;
45|CPositionInfo  positionInfo;
46|CAccountInfo   accountInfo;
47|
48|int handleRSI;
49|int handleATR;
50|
51|datetime lastAPICall;
52|string lastAPISignal;
53|double lastAPIConfidence;
54|datetime lastSignalTime;
55|
56|//+------------------------------------------------------------------+
57|//| Struct for API Signal                                             |
58|//+------------------------------------------------------------------+
59|struct APISignal
60|{
61|   string direction;      // BUY, SELL, HOLD
62|   double confidence;
63|   double entryPrice;
64|   double stopLoss;
65|   double takeProfit;
66|   bool   isValid;
67|};
68|
69|//+------------------------------------------------------------------+
70|//| Expert initialization                                             |
71|//+------------------------------------------------------------------+
72|int OnInit()
73|{
74|   trade.SetExpertMagicNumber(InpMagicNumber);
75|   trade.SetDeviationInPoints(30);
76|   
77|   handleRSI = iRSI(_Symbol, PERIOD_M5, InpRSIPeriod, PRICE_CLOSE);
78|   handleATR = iATR(_Symbol, PERIOD_M5, InpATRPeriod);
79|   
80|   if(handleRSI == INVALID_HANDLE || handleATR == INVALID_HANDLE)
81|   {
82|      Print("Error creating indicators!");
83|      return INIT_FAILED;
84|   }
85|   
86|   lastAPICall = 0;
87|   lastAPISignal = "NONE";
88|   lastAPIConfidence = 0;
89|   
90|   Print("XAUUSD AI EA with Web Signals initialized!");
91|   Print("API URL: ", InpAPIBaseUrl);
92|   
93|   return INIT_SUCCEEDED;
94|}
95|
96|//+------------------------------------------------------------------+
97|//| Expert deinitialization                                           |
98|//+------------------------------------------------------------------+
99|void OnDeinit(const int reason)
100|{
101|   IndicatorRelease(handleRSI);
102|   IndicatorRelease(handleATR);
103|}
104|
105|//+------------------------------------------------------------------+
106|//| Expert tick function                                              |
107|//+------------------------------------------------------------------+
108|void OnTick()
109|{
110|   // Manage existing positions
111|   ManagePositions();
112|   
113|   // Check if we can trade
114|   if(CountOpenTrades() >= InpMaxOpenTrades)
115|      return;
116|   
117|   // Check for new bar (M5)
118|   static datetime lastBar = 0;
119|   datetime currentBar = iTime(_Symbol, PERIOD_M5, 0);
120|   if(currentBar == lastBar)
121|      return;
122|   lastBar = currentBar;
123|   
124|   // Fetch API signal (every new bar)
125|   APISignal apiSignal = FetchAPISignal();
126|   
127|   // Get local indicators
128|   double rsi[], atr[];
129|   ArraySetAsSeries(rsi, true);
130|   ArraySetAsSeries(atr, true);
131|   
132|   if(CopyBuffer(handleRSI, 0, 0, 2, rsi) < 2) return;
133|   if(CopyBuffer(handleATR, 0, 0, 2, atr) < 2) return;
134|   
135|   // Determine final signal
136|   int finalSignal = GetFinalSignal(apiSignal, rsi[0]);
137|   
138|   if(finalSignal == 0)
139|   {
140|      UpdateComment(apiSignal, rsi[0], 0);
141|      return;
142|   }
143|   
144|   // Calculate lot size
145|   double lotSize = CalculateLotSize(atr[0]);
146|   if(lotSize <= 0) return;
147|   
148|   // Execute trade
149|   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
150|   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
151|   
152|   if(finalSignal == 1) // BUY
153|   {
154|      double sl = apiSignal.isValid ? apiSignal.stopLoss : bid - (atr[0] * InpATRMultSL);
155|      double tp = apiSignal.isValid ? apiSignal.takeProfit : bid + (atr[0] * InpATRMultTP);
156|      
157|      if(trade.Buy(lotSize, _Symbol, ask, sl, tp, "AI Signal BUY"))
158|      {
159|         Print("BUY executed. Confidence: ", apiSignal.confidence);
160|         lastSignalTime = TimeCurrent();
161|      }
162|   }
163|   else if(finalSignal == -1) // SELL
164|   {
165|      double sl = apiSignal.isValid ? apiSignal.stopLoss : ask + (atr[0] * InpATRMultSL);
166|      double tp = apiSignal.isValid ? apiSignal.takeProfit : ask - (atr[0] * InpATRMultTP);
167|      
168|      if(trade.Sell(lotSize, _Symbol, bid, sl, tp, "AI Signal SELL"))
169|      {
170|         Print("SELL executed. Confidence: ", apiSignal.confidence);
171|         lastSignalTime = TimeCurrent();
172|      }
173|   }
174|   
175|   UpdateComment(apiSignal, rsi[0], finalSignal);
176|}
177|
178|//+------------------------------------------------------------------+
179|//| Fetch signal from web API                                         |
180|//+------------------------------------------------------------------+
181|APISignal FetchAPISignal()
182|{
183|   APISignal signal;
184|   signal.direction = "HOLD";
185|   signal.confidence = 0;
186|   signal.isValid = false;
187|   
188|   // Throttle API calls (minimum 30 seconds between calls)
189|   if(TimeCurrent() - lastAPICall < 30)
190|   {
191|      signal.direction = lastAPISignal;
192|      signal.confidence = lastAPIConfidence;
193|      signal.isValid = (lastAPIConfidence >= InpMinConfidence);
194|      return signal;
195|   }
196|   
197|   string url = InpAPIBaseUrl + "/api/signals/generate";
198|   string headers = "Content-Type: application/json\r\n";
199|   char post[];
200|   char result[];
201|   string resultHeaders;
202|   
203|   int timeout = InpAPITimeout;
204|   
205|   int res = WebRequest("GET", url, headers, timeout, post, result, resultHeaders);
206|   
207|   lastAPICall = TimeCurrent();
208|   
209|   if(res == -1)
210|   {
211|      int errorCode = GetLastError();
212|      Print("API Error: ", errorCode, " - Make sure URL is in Tools->Options->Expert Advisors->Allow WebRequest");
213|      return signal;
214|   }
215|   
216|   if(res != 200)
217|   {
218|      Print("API returned status: ", res);
219|      return signal;
220|   }
221|   
222|   // Parse JSON response
223|   string response = CharArrayToString(result);
224|   
225|   // Simple JSON parsing (extract key values)
226|   signal.direction = ExtractJSONString(response, "signal_type");
227|   signal.confidence = ExtractJSONDouble(response, "confidence");
228|   signal.entryPrice = ExtractJSONDouble(response, "entry_price");
229|   signal.stopLoss = ExtractJSONDouble(response, "stop_loss");
230|   signal.takeProfit = ExtractJSONDouble(response, "take_profit");
231|   
232|   signal.isValid = (signal.confidence >= InpMinConfidence);
233|   
234|   // Cache the signal
235|   lastAPISignal = signal.direction;
236|   lastAPIConfidence = signal.confidence;
237|   
238|   Print("API Signal: ", signal.direction, " | Confidence: ", signal.confidence);
239|   
240|   return signal;
241|}
242|
243|//+------------------------------------------------------------------+
244|//| Extract string value from JSON                                    |
245|//+------------------------------------------------------------------+
246|string ExtractJSONString(string json, string key)
247|{
248|   string searchKey = "\"" + key + "\":\"";
249|   int start = StringFind(json, searchKey);
250|   if(start == -1) return "";
251|   
252|   start += StringLen(searchKey);
253|   int end = StringFind(json, "\"", start);
254|   if(end == -1) return "";
255|   
256|   return StringSubstr(json, start, end - start);
257|}
258|
259|//+------------------------------------------------------------------+
260|//| Extract double value from JSON                                    |
261|//+------------------------------------------------------------------+
262|double ExtractJSONDouble(string json, string key)
263|{
264|   string searchKey = "\"" + key + "\":";
265|   int start = StringFind(json, searchKey);
266|   if(start == -1) return 0;
267|   
268|   start += StringLen(searchKey);
269|   
270|   // Find end of number
271|   int end = start;
272|   while(end < StringLen(json))
273|   {
274|      ushort ch = StringGetCharacter(json, end);
275|      if(ch != '.' && ch != '-' && (ch < '0' || ch > '9'))
276|         break;
277|      end++;
278|   }
279|   
280|   string numStr = StringSubstr(json, start, end - start);
281|   return StringToDouble(numStr);
282|}
283|
284|//+------------------------------------------------------------------+
285|//| Get final signal (combining API and local indicators)             |
286|//+------------------------------------------------------------------+
287|int GetFinalSignal(APISignal &apiSignal, double rsi)
288|{
289|   int apiDirection = 0;
290|   int localDirection = 0;
291|   
292|   // API signal
293|   if(apiSignal.isValid)
294|   {
295|      if(apiSignal.direction == "BUY") apiDirection = 1;
296|      else if(apiSignal.direction == "SELL") apiDirection = -1;
297|   }
298|   
299|   // Local RSI signal
300|   if(InpUseLocalRSI)
301|   {
302|      if(rsi < InpRSIOversold) localDirection = 1;
303|      else if(rsi > InpRSIOverbought) localDirection = -1;
304|   }
305|   
306|   // Determine final signal
307|   if(InpRequireAPISignal)
308|   {
309|      // Need both API and local to agree
310|      if(apiDirection != 0 && apiDirection == localDirection)
311|         return apiDirection;
312|      // Or just API if local RSI not required
313|      else if(!InpUseLocalRSI && apiDirection != 0)
314|         return apiDirection;
315|   }
316|   else
317|   {
318|      // Use local signal if no API requirement
319|      return localDirection;
320|   }
321|   
322|   return 0;
323|}
324|
325|//+------------------------------------------------------------------+
326|//| Count open trades                                                 |
327|//+------------------------------------------------------------------+
328|int CountOpenTrades()
329|{
330|   int count = 0;
331|   for(int i = PositionsTotal() - 1; i >= 0; i--)
332|   {
333|      if(positionInfo.SelectByIndex(i))
334|      {
335|         if(positionInfo.Symbol() == _Symbol && positionInfo.Magic() == InpMagicNumber)
336|            count++;
337|      }
338|   }
339|   return count;
340|}
341|
342|//+------------------------------------------------------------------+
343|//| Calculate lot size                                                |
344|//+------------------------------------------------------------------+
345|double CalculateLotSize(double atr)
346|{
347|   double balance = accountInfo.Balance();
348|   double riskAmount = balance * InpRiskPercent / 100;
349|   
350|   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
351|   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
352|   double pipValue = tickValue / tickSize;
353|   
354|   double slDistance = atr * InpATRMultSL;
355|   double lotSize = riskAmount / (slDistance * pipValue);
356|   
357|   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
358|   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
359|   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
360|   
361|   lotSize = MathFloor(lotSize / lotStep) * lotStep;
362|   lotSize = MathMax(minLot, MathMin(maxLot, lotSize));
363|   
364|   return NormalizeDouble(lotSize, 2);
365|}
366|
367|//+------------------------------------------------------------------+
368|//| Manage positions (trailing, breakeven)                            |
369|//+------------------------------------------------------------------+
370|void ManagePositions()
371|{
372|   double atr[];
373|   ArraySetAsSeries(atr, true);
374|   if(CopyBuffer(handleATR, 0, 0, 1, atr) < 1) return;
375|   
376|   for(int i = PositionsTotal() - 1; i >= 0; i--)
377|   {
378|      if(!positionInfo.SelectByIndex(i)) continue;
379|      if(positionInfo.Symbol() != _Symbol || positionInfo.Magic() != InpMagicNumber) continue;
380|      
381|      double openPrice = positionInfo.PriceOpen();
382|      double currentSL = positionInfo.StopLoss();
383|      double currentTP = positionInfo.TakeProfit();
384|      double currentPrice = positionInfo.PriceCurrent();
385|      
386|      // Break-even
387|      if(InpUseBreakeven)
388|      {
389|         double beDistance = atr[0] * 1.0;
390|         
391|         if(positionInfo.PositionType() == POSITION_TYPE_BUY)
392|         {
393|            if(currentPrice >= openPrice + beDistance && currentSL < openPrice)
394|            {
395|               trade.PositionModify(positionInfo.Ticket(), openPrice + atr[0] * 0.1, currentTP);
396|            }
397|         }
398|         else
399|         {
400|            if(currentPrice <= openPrice - beDistance && currentSL > openPrice)
401|            {
402|               trade.PositionModify(positionInfo.Ticket(), openPrice - atr[0] * 0.1, currentTP);
403|            }
404|         }
405|      }
406|      
407|      // Trailing stop
408|      if(InpUseTrailingSL)
409|      {
410|         double trailDistance = atr[0] * 1.5;
411|         double trailStep = atr[0] * 0.5;
412|         
413|         if(positionInfo.PositionType() == POSITION_TYPE_BUY)
414|         {
415|            if(currentPrice >= openPrice + trailDistance)
416|            {
417|               double newSL = currentPrice - trailStep;
418|               if(newSL > currentSL)
419|                  trade.PositionModify(positionInfo.Ticket(), newSL, currentTP);
420|            }
421|         }
422|         else
423|         {
424|            if(currentPrice <= openPrice - trailDistance)
425|            {
426|               double newSL = currentPrice + trailStep;
427|               if(newSL < currentSL)
428|                  trade.PositionModify(positionInfo.Ticket(), newSL, currentTP);
429|            }
430|         }
431|      }
432|   }
433|}
434|
435|//+------------------------------------------------------------------+
436|//| Update chart comment                                              |
437|//+------------------------------------------------------------------+
438|void UpdateComment(APISignal &apiSignal, double rsi, int signal)
439|{
440|   string signalStr = signal == 1 ? "BUY" : signal == -1 ? "SELL" : "WAIT";
441|   
442|   string comment = StringFormat(
443|      "═══════════════════════════════════\n"
444|      "  XAUUSD AI EA - Web Signals v1.1\n"
445|      "═══════════════════════════════════\n"
446|      "API Signal: %s (%.1f%%)\n"
447|      "Local RSI: %.2f\n"
448|      "Final Signal: %s\n"
449|      "───────────────────────────────────\n"
450|      "Open Trades: %d / %d\n"
451|      "Last API Call: %s\n"
452|      "═══════════════════════════════════",
453|      apiSignal.direction, apiSignal.confidence * 100,
454|      rsi,
455|      signalStr,
456|      CountOpenTrades(), InpMaxOpenTrades,
457|      TimeToString(lastAPICall, TIME_MINUTES)
458|   );
459|   
460|   Comment(comment);
461|}
462|//+------------------------------------------------------------------+
463|