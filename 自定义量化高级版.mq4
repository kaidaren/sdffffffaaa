#property strict
// 新手注释：这是 MT4 EA 源码，真正会下单/平仓的是 OrderSend / OrderClose
#property version   "2.0"
#property description "电话13733217922"
#property description "微信13733217922"
#property description "QQ1124141173"

//==================== 输入参数（对应“输入参数”页） ====================//
//input string 授权码 = "";
//string 泡椒云AppKey = "d6nuv5rdqusqoeotpk1g";                 // 内部配置：不显示到前端
//string 泡椒云AppSecret = "ykg22CLkbqvgfDkj6tsekQrq90oXjS8a";              // 内部配置：不显示到前端
//string 泡椒云API域名 = "api.paojiaoyun.com"; // 内部配置：不显示到前端
//string 设备ID = "";                       // 内部配置：留空则自动用账号+服务器+品种生成
//int    心跳间隔秒 = 600;                   // 内部配置：默认 10 分钟
//input bool   鉴权失败立即平仓 = false;

string 授权码 = "";

enum ENUM_OPEN_DIRECTION
{
   DIR_BOTH = 0,   // 多空都开
   DIR_BUY  = 1,   // 只做多
   DIR_SELL = 2    // 只做空
};

input string 参数分组_基础设置 = "======== 基础设置 ========";
input ENUM_OPEN_DIRECTION 开仓方向 = DIR_BOTH;

input string 参数分组_模式开关 = "======== 模式开关 ========";
input bool   启用网格模式   = true;   // 开：(网格模式)马丁网格加仓  关：不自动加仓
input bool   启用一单一结   = false;  // 开：(一单一结)每次只持一单，挂SL/TP，平仓后再开新单
input bool   启用趋势过滤   = true;  // 开：(趋势过滤)按均线方向决定开仓方向
input bool   启用列表手数   = true;  // 开：(列表手数)用手数列表  关：用倍数模式

input string 参数分组_仓位网格 = "======== 仓位/网格设置 ========";
input double 下单手数 = 0.01;
input double 加仓倍数 = 1.2;                                    // 倍数模式生效
input string 手数列表 = "0.01,0.01,0.01,0.02,0.02,0.03";      // 与加仓次数一致；末档不过度放大，利于小资金控风险
input int    加仓距离 = 900;      // 加仓距离(点)：略宽于常见XAU点差，减少无效加仓（BTC等需自己在属性里加大）
input int    加仓次数 = 6;        // 最大总单数（含首单）

input string 参数分组_风控止盈 = "======== 风控止盈 ========";
input int    平均止盈点数 = 1700; // 平均止盈(点)：约为加仓距离的1.8～2倍，留空间覆盖点差与费用
input double 亏损平仓金额 = -200.0;  // 例：余额约2000时约10%全篮止损

input string 参数分组_金额结算 = "======== 金手指式金额结算 ========";
input bool   启用金额结算 = true;          // 开：用金额结算替代“均价±点数止盈”
input double 总体盈利平仓金额 = 0.5;        // CloseAll：总浮盈>=该值 => 全平（更频繁结算）
input double 单边盈利平仓金额 = 2.0;        // StopProfit：单边浮盈>=该值 => 仅平该方向
input bool   单边盈利按单数倍增 = true;      // Profit：阈值=单边盈利平仓金额*该方向持仓单数
input double 单边亏损限制金额 = -50.0;       // MaxLossCloseAll(内部取负)：单边浮亏 <= 该值 时，禁止“单边止盈平仓”
input double 单边浮亏停止加仓金额 = -100000.0; // MaxLoss(内部取负)：单边浮亏 <= 该值 时，该方向停止加仓（默认极大，等同关闭）
input double 总体止损金额 = 0.0;            // StopLoss：总浮亏<=该值 => 全平（0=关闭）
input bool   盈利结算后全平重开 = true;      // 达到止盈后直接全平并进入新局（配合平仓后冷却秒）

// 内置参数（不在界面显示）
int    趋势快线周期   = 30;
int    趋势慢线周期   = 60;
bool   趋势为0禁止开仓 = false;
int    单单止损点数 = 500;
int    平仓后冷却秒 = 5;
int    最小K线数量 = 10;
int    允许滑点点数 = 50;

input string A = "魔术码用于区分不同EA之间的单";
input int    魔术码 = 123451;


//==================== 全局参数 ====================//
datetime lastTradeTime = 0;
datetime g_nextStartTime = 0;

double   g_下单手数 = 0;
double   g_加仓倍数 = 0;
int      g_加仓距离 = 0;
int      g_加仓次数 = 0;
int      g_平均止盈点数 = 0;
double   g_亏损平仓金额 = 0;

// 金手指式金额结算/执行相关（运行时参数；input 只是默认值）
bool     g_启用金额结算 = false;
double   g_总体盈利平仓金额 = 0;
double   g_单边盈利平仓金额 = 0;
bool     g_单边盈利按单数倍增 = false;
double   g_单边亏损限制金额 = 0;
double   g_单边浮亏停止加仓金额 = 0;
double   g_总体止损金额 = 0;
int      g_平仓后冷却秒 = 0;
int      g_允许滑点点数 = 0;
bool     g_盈利结算后全平重开 = true;

// 列表模式手数数组
double   g_手数列表[]   = {};
int      g_手数列表长度 = 0;

// 锁仓状态
bool     g_锁仓多       = false;
bool     g_锁仓空       = false;
int      g_锁仓多Ticket = -1;
int      g_锁仓空Ticket = -1;

const datetime g_author_expire = D'2026.04.30 19:32:00';

//==================== 工具函数 ====================//
double Pt()
{
   return MarketInfo(Symbol(), MODE_POINT);
}

int Dig()
{
   return (int)MarketInfo(Symbol(), MODE_DIGITS);
}

int Slippage(); // forward declaration (used by lock/close helpers)

string Trim(string s)
{
   string t = s;
   StringTrimLeft(t);
   StringTrimRight(t);
   return t;
}

void ResetRuntimeParams()
{
   Print("[PARAMS] ========== 参数初始化 ==========");
   g_下单手数 = 下单手数;
   g_加仓倍数 = 加仓倍数;
   g_加仓距离 = 加仓距离;
   g_加仓次数 = 加仓次数;
   g_平均止盈点数 = 平均止盈点数;
   g_亏损平仓金额 = 亏损平仓金额;

   g_启用金额结算 = 启用金额结算;
   g_总体盈利平仓金额 = 总体盈利平仓金额;
   g_单边盈利平仓金额 = 单边盈利平仓金额;
   g_单边盈利按单数倍增 = 单边盈利按单数倍增;
   g_单边亏损限制金额 = 单边亏损限制金额;
   g_单边浮亏停止加仓金额 = 单边浮亏停止加仓金额;
   g_总体止损金额 = 总体止损金额;
   g_平仓后冷却秒 = 平仓后冷却秒;
   g_允许滑点点数 = 允许滑点点数;
   g_盈利结算后全平重开 = 盈利结算后全平重开;
   
   Print("[PARAMS] 下单手数=", g_下单手数, " 加仓倍数=", g_加仓倍数, " 加仓距离=", g_加仓距离, " 加仓次数=", g_加仓次数);
   Print("[PARAMS] 平均止盈点数=", g_平均止盈点数, " 亏损平仓金额=", g_亏损平仓金额);
   Print("[PARAMS] 启用金额结算=", g_启用金额结算, " 总体盈利平仓金额=", g_总体盈利平仓金额);
   Print("[PARAMS] 单边盈利平仓金额=", g_单边盈利平仓金额, " 单边盈利按单数倍增=", g_单边盈利按单数倍增);
   Print("[PARAMS] 单边亏损限制金额=", g_单边亏损限制金额, " 单边浮亏停止加仓金额=", g_单边浮亏停止加仓金额);
   Print("[PARAMS] 总体止损金额=", g_总体止损金额, " 盈利结算后全平重开=", g_盈利结算后全平重开);
   Print("[PARAMS] ========== 参数初始化完成 ==========");
}

// 解析手数列表字符串到全局数组
void ParseLotList(string raw)
{
   Print("[LOTLIST] 开始解析手数列表: ", raw);
   g_手数列表长度 = 0;
   ArrayResize(g_手数列表, 0);
   string parts[];
   int n = StringSplit(Trim(raw), ',', parts);
   for (int i = 0; i < n; i++)
   {
      double v = StringToDouble(Trim(parts[i]));
      if (v > 0)
      {
         ArrayResize(g_手数列表, g_手数列表长度 + 1);
         g_手数列表[g_手数列表长度] = v;
         Print("[LOTLIST] 第", g_手数列表长度, "档手数=", v);
         g_手数列表长度++;
      }
   }
   Print("[LOTLIST] 解析完成，共", g_手数列表长度, "档手数");
}

// 根据第N单（0-based）计算手数
double CalcLots(int orderIndex)
{
   if (orderIndex <= 0) return g_下单手数;
   if (启用列表手数)
   {
      if (g_手数列表长度 <= 0) return g_下单手数;
      int idx = orderIndex;
      if (idx >= g_手数列表长度) idx = g_手数列表长度 - 1;
      return g_手数列表[idx];
   }
   return g_下单手数 * MathPow(g_加仓倍数, orderIndex);
}

//==================== 趋势判断 ====================//
// 返回 1=多头, -1=空头, 0=不过滤
int GetTrendDirection()
{
   if (!启用趋势过滤) 
   {
      Print("[TREND] 趋势过滤未启用，返回0");
      return 0;
   }
   double fast = iMA(Symbol(), 0, 趋势快线周期, 0, MODE_EMA, PRICE_CLOSE, 1);
   double slow = iMA(Symbol(), 0, 趋势慢线周期, 0, MODE_EMA, PRICE_CLOSE, 1);
   int result = 0;
   if (fast > slow) result = 1;
   else if (fast < slow) result = -1;
   Print("[TREND] 快线=", DoubleToString(fast, Dig()), " 慢线=", DoubleToString(slow, Dig()), " 趋势方向=", result);
   return result;
}

bool IsTrendAllow(int orderType)
{
   int trend = GetTrendDirection();
   bool allow = true;
   if (trend == 0) 
   {
      allow = !趋势为0禁止开仓;
      Print("[TREND_ALLOW] 趋势=0, 趋势为0禁止开仓=", 趋势为0禁止开仓, " orderType=", orderType, " 允许=", allow);
   }
   else if (orderType == OP_BUY  && trend != 1)  
   {
      allow = false;
      Print("[TREND_ALLOW] 多单不允许: 趋势=", trend, " != 1");
   }
   else if (orderType == OP_SELL && trend != -1) 
   {
      allow = false;
      Print("[TREND_ALLOW] 空单不允许: 趋势=", trend, " != -1");
   }
   else
   {
      Print("[TREND_ALLOW] orderType=", orderType, " 趋势=", trend, " 允许开仓");
   }
   return allow;
}

//==================== 锁仓功能 ====================//
void CheckLockOrderExists()
{
   if (g_锁仓多 && g_锁仓多Ticket > 0)
   {
      if (!OrderSelect(g_锁仓多Ticket, SELECT_BY_TICKET) || OrderCloseTime() > 0)
      { 
         Print("[LOCK_CHECK] 多单锁仓单已不存在或已平仓，清除锁仓状态 ticket=", g_锁仓多Ticket);
         g_锁仓多 = false; g_锁仓多Ticket = -1; 
      }
   }
   if (g_锁仓空 && g_锁仓空Ticket > 0)
   {
      if (!OrderSelect(g_锁仓空Ticket, SELECT_BY_TICKET) || OrderCloseTime() > 0)
      { 
         Print("[LOCK_CHECK] 空单锁仓单已不存在或已平仓，清除锁仓状态 ticket=", g_锁仓空Ticket);
         g_锁仓空 = false; g_锁仓空Ticket = -1; 
      }
   }
}

void LockBuy()
{
   if (g_锁仓多) { Print("[LOCK] 多单已锁仓"); return; }
   double lots = SideLots(OP_BUY);
   if (lots <= 0) { Print("[LOCK] 无多单可锁"); return; }
   lots = NormalizeLot(lots);
   RefreshRates();
   int ticket = OrderSend(Symbol(), OP_SELL, lots, Bid, Slippage(), 0, 0, "Lock_Buy", 魔术码, 0, clrOrange);
   if (ticket > 0) { g_锁仓多 = true; g_锁仓多Ticket = ticket; Print("[LOCK] 多单锁仓成功 ticket=", ticket); }
   else Print("[LOCK] 多单锁仓失败 err=", GetLastError());
}

void LockSell()
{
   if (g_锁仓空) { Print("[LOCK] 空单已锁仓"); return; }
   double lots = SideLots(OP_SELL);
   if (lots <= 0) { Print("[LOCK] 无空单可锁"); return; }
   lots = NormalizeLot(lots);
   RefreshRates();
   int ticket = OrderSend(Symbol(), OP_BUY, lots, Ask, Slippage(), 0, 0, "Lock_Sell", 魔术码, 0, clrOrange);
   if (ticket > 0) { g_锁仓空 = true; g_锁仓空Ticket = ticket; Print("[LOCK] 空单锁仓成功 ticket=", ticket); }
   else Print("[LOCK] 空单锁仓失败 err=", GetLastError());
}

void UnlockBuy()
{
   if (!g_锁仓多 || g_锁仓多Ticket <= 0) { Print("[LOCK] 多单未锁仓"); return; }
   if (OrderSelect(g_锁仓多Ticket, SELECT_BY_TICKET) && OrderCloseTime() == 0)
   {
      RefreshRates();
      bool closed = false;
      for (int k = 0; k < 5 && !closed; k++)
      {
         RefreshRates();
         ResetLastError();
         closed = OrderClose(g_锁仓多Ticket, OrderLots(), Ask, Slippage(), clrGreen);
         if (!closed) { Print("[LOCK] 多单解锁失败 err=", GetLastError()); Sleep(200); }
      }
      if (closed)
      { g_锁仓多 = false; g_锁仓多Ticket = -1; Print("[LOCK] 多单解锁成功"); }
      else Print("[LOCK] 多单解锁失败 err=", GetLastError());
   }
   else { g_锁仓多 = false; g_锁仓多Ticket = -1; }
}

void UnlockSell()
{
   if (!g_锁仓空 || g_锁仓空Ticket <= 0) { Print("[LOCK] 空单未锁仓"); return; }
   if (OrderSelect(g_锁仓空Ticket, SELECT_BY_TICKET) && OrderCloseTime() == 0)
   {
      RefreshRates();
      bool closed2 = false;
      for (int k2 = 0; k2 < 5 && !closed2; k2++)
      {
         RefreshRates();
         ResetLastError();
         closed2 = OrderClose(g_锁仓空Ticket, OrderLots(), Bid, Slippage(), clrGreen);
         if (!closed2) { Print("[LOCK] 空单解锁失败 err=", GetLastError()); Sleep(200); }
      }
      if (closed2)
      { g_锁仓空 = false; g_锁仓空Ticket = -1; Print("[LOCK] 空单解锁成功"); }
      else Print("[LOCK] 空单解锁失败 err=", GetLastError());
   }
   else { g_锁仓空 = false; g_锁仓空Ticket = -1; }
}

double NormalizeLot(double lots)
{
   double minLot  = MarketInfo(Symbol(), MODE_MINLOT);
   double maxLot  = MarketInfo(Symbol(), MODE_MAXLOT);
   double lotStep = MarketInfo(Symbol(), MODE_LOTSTEP);

   // 先对齐到lotStep，再确保不低于minLot
   if (lotStep > 0) lots = MathFloor(lots / lotStep) * lotStep;
   lots = MathMax(minLot, MathMin(maxLot, lots));
   return NormalizeDouble(lots, 2);
}

int Slippage()
{
   if (g_允许滑点点数 <= 0) return 0;
   return g_允许滑点点数;
}

bool IsMyOrder()
{
   return OrderSymbol() == Symbol() && OrderMagicNumber() == 魔术码;
}

// 普通交易单（排除锁仓单）
bool IsMyNormalOrder()
{
   return IsMyOrder() && StringFind(OrderComment(), "Lock") < 0;
}

int CountOrders(int type)
{
   int c = 0;
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyNormalOrder()) continue;
      if (OrderType() == type) c++;
   }
   return c;
}

double LastOpenPrice(int type)
{
   double price = 0.0;
   datetime t = 0;
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyNormalOrder()) continue;
      if (OrderType() != type) continue;
      if (OrderOpenTime() > t)
      {
         t = OrderOpenTime();
         price = OrderOpenPrice();
      }
   }
   return price;
}

double SideLots(int type)
{
   double lots = 0;
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyNormalOrder()) continue;
      if (OrderType() == type) lots += OrderLots();
   }
   return lots;
}

double SideWeightedPrice(int type)
{
   double lotSum = 0.0, pxLot = 0.0;
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyNormalOrder()) continue;
      if (OrderType() != type) continue;

      lotSum += OrderLots();
      pxLot  += OrderOpenPrice() * OrderLots();
   }
   if (lotSum <= 0) return 0;
   return pxLot / lotSum;
}

double BasketProfit()
{
   double p = 0;
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyNormalOrder()) continue;
      p += (OrderProfit() + OrderSwap() + OrderCommission());
   }
   return p;
}

double BasketProfitAll()
{
   double p = 0;
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyOrder()) continue;
      p += (OrderProfit() + OrderSwap() + OrderCommission());
   }
   return p;
}

double SideProfit(int type)
{
   double p = 0;
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyNormalOrder()) continue;
      if (OrderType() != type) continue;
      p += (OrderProfit() + OrderSwap() + OrderCommission());
   }
   return p;
}

double SideProfitAll(int type)
{
   double p = 0;
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyOrder()) continue;
      if (OrderType() != type) continue;
      p += (OrderProfit() + OrderSwap() + OrderCommission());
   }
   return p;
}

bool CloseSideNormal(int type)
{
   int direction = (type == OP_BUY) ? 1 : -1;
   return CloseAll_GoldenFinger(direction);
}

void ApplyCooldownAfterSettle()
{
   if (g_平仓后冷却秒 > 0)
   {
      g_nextStartTime = TimeCurrent() + g_平仓后冷却秒;
      Print("[COOLDOWN] 设置冷却时间 ", g_平仓后冷却秒, "秒，下次可开仓时间=", TimeToString(g_nextStartTime, TIME_DATE|TIME_SECONDS));
   }
   lastTradeTime = TimeCurrent();
}

void ManageMoneySettle()
{
   bool hasLock = (g_锁仓多 || g_锁仓空);
   // 由于 CloseAll() 会平掉锁仓单，如果启用了锁仓，金额结算必须按“全体订单盈亏”口径判断才不会乱套
   double total = hasLock ? BasketProfitAll() : BasketProfit();

   // 总体止损（可选）
   if (g_总体止损金额 != 0.0 && total <= g_总体止损金额)
   {
      Print("[MONEY_SETTLE] 触发总体止损 total=", DoubleToString(total, 2), " <= ", DoubleToString(g_总体止损金额, 2));
      CloseAll();
      ApplyCooldownAfterSettle();
      return;
   }

   // 总体盈利全平（CloseAll）- 金手指式：净值高于余额立即平仓
   double accountFloatProfit = AccountEquity() - AccountBalance();
   Print("[CHECK] 账户浮盈=", DoubleToString(accountFloatProfit, 2), " 净值=", DoubleToString(AccountEquity(), 2), " 余额=", DoubleToString(AccountBalance(), 2));
   if (accountFloatProfit > 0.0)
   {
      Print("[MONEY_SETTLE] 触发总体盈利平仓 净值>余额 accountFloatProfit=", DoubleToString(accountFloatProfit, 2));
      CloseAll();
      ApplyCooldownAfterSettle();
      return;
   }

   // 锁仓状态下不做“单边止盈平仓”，避免平掉一边后留下裸露锁仓单
   if (hasLock) return;

   // 单边盈利平仓（StopProfit）
   int buyCnt   = CountOrders(OP_BUY);
   int sellCnt  = CountOrders(OP_SELL);
   double buyP  = (buyCnt  > 0) ? SideProfit(OP_BUY)  : 0.0;
   double sellP = (sellCnt > 0) ? SideProfit(OP_SELL) : 0.0;

   // 金手指逻辑：只有在两边都未达到“单边亏损限制”时，才允许单边止盈
   bool allowSideSettle = true;
   if (g_单边亏损限制金额 != 0.0)
      allowSideSettle = (buyP > g_单边亏损限制金额 && sellP > g_单边亏损限制金额);

   double buyTh  = g_单边盈利平仓金额;
   double sellTh = g_单边盈利平仓金额;
   if (g_单边盈利按单数倍增)
   {
      if (buyCnt  > 0) buyTh  = g_单边盈利平仓金额 * buyCnt;
      if (sellCnt > 0) sellTh = g_单边盈利平仓金额 * sellCnt;
   }

   if (allowSideSettle && buyCnt > 0 && g_单边盈利平仓金额 > 0.0 && buyP >= buyTh)
   {
      Print("[MONEY_SETTLE] 多单盈利平仓 buyP=", DoubleToString(buyP, 2), " >= ", DoubleToString(buyTh, 2), " (cnt=", buyCnt, ")");
      if (g_盈利结算后全平重开) CloseAll();
      else                      CloseSideNormal(OP_BUY);
      ApplyCooldownAfterSettle();
      return;
   }
   if (allowSideSettle && sellCnt > 0 && g_单边盈利平仓金额 > 0.0 && sellP >= sellTh)
   {
      Print("[MONEY_SETTLE] 空单盈利平仓 sellP=", DoubleToString(sellP, 2), " >= ", DoubleToString(sellTh, 2), " (cnt=", sellCnt, ")");
      if (g_盈利结算后全平重开) CloseAll();
      else                      CloseSideNormal(OP_SELL);
      ApplyCooldownAfterSettle();
      return;
   }
}

// 金手指式平仓函数：参数 0=全平, 1=只平多, -1=只平空
bool CloseAll_GoldenFinger(int direction)
{
   int attempts = 0;
   int maxAttempts = 10;
   
   Print("[GF_CLOSE] 开始平仓 direction=", direction, " (0=全平,1=多,-1=空)");
   
   while (attempts < maxAttempts)
   {
      attempts++;
      
      // 平仓循环
      for (int i = OrdersTotal() - 1; i >= 0; i--)
      {
         if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
         if (!IsMyOrder()) continue;
         
         int type = OrderType();
         bool shouldClose = false;
         
         // 判断是否需要平这个订单
         if (type == OP_BUY && (direction == 1 || direction == 0)) shouldClose = true;
         if (type == OP_SELL && (direction == -1 || direction == 0)) shouldClose = true;
         if (type == OP_BUYLIMIT && (direction == 1 || direction == 0)) shouldClose = true;
         if (type == OP_SELLLIMIT && (direction == -1 || direction == 0)) shouldClose = true;
         if (type == OP_BUYSTOP && (direction == 1 || direction == 0)) shouldClose = true;
         if (type == OP_SELLSTOP && (direction == -1 || direction == 0)) shouldClose = true;
         
         if (!shouldClose) continue;
         
         int ticket = OrderTicket();
         double lots = OrderLots();
         bool closed = false;
         
         // 挂单直接删除
         if (type == OP_BUYLIMIT || type == OP_SELLLIMIT || type == OP_BUYSTOP || type == OP_SELLSTOP)
         {
            ResetLastError();
            closed = OrderDelete(ticket, clrRed);
            if (!closed)
            {
               int err = GetLastError();
               if (err == 129) { RefreshRates(); continue; }
               if (err == 146) { Sleep(2000); continue; }
               Print("[GF_CLOSE] 删除挂单失败 ticket=", ticket, " err=", err);
            }
            else
            {
               Print("[GF_CLOSE] 删除挂单成功 ticket=", ticket);
            }
            continue;
         }
         
         // 市价单平仓
         RefreshRates();
         double price = (type == OP_BUY) ? Bid : Ask;
         ResetLastError();
         closed = OrderClose(ticket, lots, NormalizeDouble(price, Digits()), Slippage(), clrGreen);
         
         if (!closed)
         {
            int err2 = GetLastError();
            if (err2 == 129) { RefreshRates(); continue; }
            if (err2 == 146) { Sleep(2000); continue; }
            Print("[GF_CLOSE] 平仓失败 ticket=", ticket, " type=", type, " err=", err2);
         }
         else
         {
            Print("[GF_CLOSE] 平仓成功 ticket=", ticket, " profit=", OrderProfit());
         }
      }
      
      // 检查是否还有未平仓的订单
      int remaining = 0;
      for (int j = 0; j < OrdersTotal(); j++)
      {
         if (!OrderSelect(j, SELECT_BY_POS, MODE_TRADES)) continue;
         if (!IsMyOrder()) continue;
         
         int type2 = OrderType();
         if ((type2 == OP_BUY || type2 == OP_BUYLIMIT || type2 == OP_BUYSTOP) && (direction == 1 || direction == 0)) remaining++;
         if ((type2 == OP_SELL || type2 == OP_SELLLIMIT || type2 == OP_SELLSTOP) && (direction == -1 || direction == 0)) remaining++;
      }
      
      if (remaining == 0)
      {
         Print("[GF_CLOSE] 平仓完成");
         return true;
      }
      
      Print("[GF_CLOSE] 第", attempts, "轮完成，剩余", remaining, "单");
      Sleep(1000);
      RefreshRates();
   }
   
   Print("[GF_CLOSE] 平仓超过10次，可能有订单未平完");
   return false;
}

// 简化的CloseAll包装函数
bool CloseAll()
{
   bool result = CloseAll_GoldenFinger(0);
   // 清理锁仓状态
   g_锁仓多 = false;
   g_锁仓多Ticket = -1;
   g_锁仓空 = false;
   g_锁仓空Ticket = -1;
   return result;
}

bool CloseByType(int type)
{
   int direction = (type == OP_BUY) ? 1 : -1;
   return CloseAll_GoldenFinger(direction);
}

bool CloseByProfit(bool profitOnly)
{
   bool allOk = true;
   int attempts = 0;
   int maxAttempts = 10;
   
   Print("[CloseByProfit] 开始平仓 profitOnly=", profitOnly);
   
   while (attempts < maxAttempts)
   {
      attempts++;
      bool foundOrder = false;
      
      for (int i = OrdersTotal() - 1; i >= 0; i--)
      {
         if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
         if (!IsMyOrder()) continue;

         double p = OrderProfit() + OrderSwap() + OrderCommission();
         if (profitOnly && p <= 0) continue;
         if (!profitOnly && p >= 0) continue;

         foundOrder = true;
         int type = OrderType();
         int ticket = OrderTicket();
         double lots = OrderLots();
         
         bool closed = false;
         for (int k = 0; k < 5 && !closed; k++)
         {
            RefreshRates();
            double price = (type == OP_BUY) ? Bid : Ask;
            ResetLastError();
            closed = OrderClose(ticket, lots, price, Slippage(), clrRed);
            if (!closed)
            {
               int err = GetLastError();
               Print("CloseByProfit失败 ticket=", ticket, " err=", err, " 尝试=", k+1);
               Sleep(300);
            }
            else
            {
               Print("CloseByProfit成功 ticket=", ticket, " profit=", DoubleToString(p,2));
               break;
            }
         }
         if (!closed) allOk = false;
      }
      
      if (!foundOrder)
      {
         Print("[CloseByProfit] 符合条件的订单已全部平仓");
         break;
      }
      
      Sleep(100);
   }
   
   return allOk;
}

//==================== 开单函数 ====================//
bool OpenOrder(int type, double lots, string comment, double sl=0, double tp=0)
{
   lots = NormalizeLot(lots);
   double minLot = MarketInfo(Symbol(), MODE_MINLOT);
   if (lots < minLot)
   {
      Print("[ORDER_SKIP] 手数 ", DoubleToString(lots,2), " 低于最小手数 ", DoubleToString(minLot,2), "，跳过");
      lastTradeTime = TimeCurrent();
      return false;
   }
   RefreshRates();
   double price = (type == OP_BUY) ? Ask : Bid;
   Print("[TRY_ORDER] symbol=", Symbol(), ", type=", type, ", lots=", DoubleToString(lots,2),
         ", price=", DoubleToString(price, Dig()), ", comment=", comment, ", magic=", 魔术码);
   int ticket = OrderSend(Symbol(), type, lots, price, Slippage(), sl, tp, comment, 魔术码, 0, clrBlue);
   if (ticket < 0)
   {
      int err = GetLastError();
      Print("OrderSend失败 type=", type, " err=", err);
      // 不管什么失败原因，都做一次短冷却，避免在同一秒内疯狂重复触发（尤其是点差大/跳价/上下文忙时）
      lastTradeTime = TimeCurrent();
      return false;
   }
   lastTradeTime = TimeCurrent();
   return true;
}

//==================== 止盈线更新 ====================//
void UpdateSideTakeProfitLines(int type)
{
   double lots = SideLots(type);
   if (lots <= 0)
   {
      if (type == OP_BUY)  ObjectDelete(0, "TP_LINE_BUY");
      if (type == OP_SELL) ObjectDelete(0, "TP_LINE_SELL");
      return;
   }
   double avg = SideWeightedPrice(type);
   if (avg <= 0) return;

   double pt = Pt(); int dg = Dig();
   double tp = (type == OP_BUY) ? NormalizeDouble(avg + g_平均止盈点数*pt, dg)
                                 : NormalizeDouble(avg - g_平均止盈点数*pt, dg);

   double stopLevel = MarketInfo(Symbol(), MODE_STOPLEVEL) * pt;
   if (stopLevel < pt) stopLevel = pt;
   if (type == OP_BUY)  { double minTp = Bid + stopLevel; if (tp < minTp) tp = NormalizeDouble(minTp, dg); }
   else                 { double maxTp = Ask - stopLevel; if (tp > maxTp) tp = NormalizeDouble(maxTp, dg); }

   string lineName = (type == OP_BUY) ? "TP_LINE_BUY" : "TP_LINE_SELL";
   if (ObjectFind(0, lineName) < 0)
   {
      ObjectCreate(0, lineName, OBJ_HLINE, 0, 0, tp);
      ObjectSetInteger(0, lineName, OBJPROP_COLOR,     clrRed);
      ObjectSetInteger(0, lineName, OBJPROP_STYLE,     STYLE_SOLID);
      ObjectSetInteger(0, lineName, OBJPROP_WIDTH,     1);
      ObjectSetInteger(0, lineName, OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0, lineName, OBJPROP_HIDDEN,    false);
      ObjectSetInteger(0, lineName, OBJPROP_BACK,      true);  // 画在K线和界面对象后面
      ObjectSetInteger(0, lineName, OBJPROP_ZORDER,    0);
   }
   ObjectSetDouble(0, lineName, OBJPROP_PRICE, tp);

   for (int i = OrdersTotal()-1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyNormalOrder() || OrderType() != type) continue;
      if (MathAbs(OrderTakeProfit() - tp) <= pt/2.0) continue;
      if (!OrderModify(OrderTicket(), OrderOpenPrice(), 0, tp, 0, clrGreen))
         Print("OrderModify(TP)失败 ticket=", OrderTicket(), " err=", GetLastError());
   }
}

void UpdateTakeProfitLines()
{
   UpdateSideTakeProfitLines(OP_BUY);
   UpdateSideTakeProfitLines(OP_SELL);
}

//==================== 核心逻辑 ====================//
void ManageRiskAndTP()
{
   if (g_启用金额结算)
   {
      ManageMoneySettle();
      return;
   }

   double total = BasketProfit();
   if (total <= g_亏损平仓金额)
   {
      Print("触发亏损平仓: ", total);
      CloseAll();
      ApplyCooldownAfterSettle();
      return;
   }

   double pt = Pt();
   
   // 检查多单止盈
   if (SideLots(OP_BUY) > 0)
   {
      double avgBuy = SideWeightedPrice(OP_BUY);
      RefreshRates();
      if (Bid >= avgBuy + g_平均止盈点数*pt)
      {
         Print("[TP] 多单触发止盈 avgBuy=", DoubleToString(avgBuy,Dig()), " Bid=", DoubleToString(Bid,Dig()));
         if (g_盈利结算后全平重开)
         {
            Print("[TP] 多单触发止盈 -> 全平重开");
            CloseAll();
            ApplyCooldownAfterSettle();
            return;
         }
         // 平掉所有多单
         bool allClosed = CloseSideNormal(OP_BUY);
         if (allClosed)
         {
            Print("[TP] 多单止盈平仓完成");
            ApplyCooldownAfterSettle();
         }
         return;
      }
   }
   
   // 检查空单止盈
   if (SideLots(OP_SELL) > 0)
   {
      double avgSell = SideWeightedPrice(OP_SELL);
      RefreshRates();
      if (Ask <= avgSell - g_平均止盈点数*pt)
      {
         Print("[TP] 空单触发止盈 avgSell=", DoubleToString(avgSell,Dig()), " Ask=", DoubleToString(Ask,Dig()));
         if (g_盈利结算后全平重开)
         {
            Print("[TP] 空单触发止盈 -> 全平重开");
            CloseAll();
            ApplyCooldownAfterSettle();
            return;
         }
         // 平掉所有空单
         bool allClosed = CloseSideNormal(OP_SELL);
         if (allClosed)
         {
            Print("[TP] 空单止盈平仓完成");
            ApplyCooldownAfterSettle();
         }
         return;
      }
   }
}

void ManageGrid()
{
   // 同一秒内只允许触发一次，用>=1秒间隔防止重复
   if (TimeCurrent() - lastTradeTime < 1) 
   {
      Print("[GRID] 距离上次交易不足1秒，跳过");
      return;
   }
   if (g_nextStartTime > 0 && TimeCurrent() < g_nextStartTime) 
   {
      Print("[GRID] 冷却期内，下次可开仓时间=", TimeToString(g_nextStartTime, TIME_DATE|TIME_SECONDS));
      return;
   }
   
   double pt = Pt();
   int buyCount  = CountOrders(OP_BUY);
   int sellCount = CountOrders(OP_SELL);
   Print("[GRID] 当前持仓: 多单=", buyCount, " 空单=", sellCount);
   
   bool allowBuy  = (开仓方向==DIR_BOTH||开仓方向==DIR_BUY)  && IsTrendAllow(OP_BUY);
   bool allowSell = (开仓方向==DIR_BOTH||开仓方向==DIR_SELL) && IsTrendAllow(OP_SELL);
   Print("[GRID] 开仓权限: 多单=", allowBuy, " 空单=", allowSell, " 锁仓多=", g_锁仓多, " 锁仓空=", g_锁仓空);

   if (allowBuy  && buyCount==0  && !g_锁仓多) 
   {
      Print("[GRID] 准备开首单多单");
      OpenOrder(OP_BUY,  CalcLots(0), "InitBuy");
   }
   if (allowSell && sellCount==0 && !g_锁仓空) 
   {
      Print("[GRID] 准备开首单空单");
      OpenOrder(OP_SELL, CalcLots(0), "InitSell");
   }

   if (allowBuy && buyCount>0 && buyCount<g_加仓次数 && !g_锁仓多)
   {
      bool canGridBuy = true;
      if (g_启用金额结算 && g_单边浮亏停止加仓金额 != 0.0)
      {
         double buyP = SideProfit(OP_BUY);
         if (buyP <= g_单边浮亏停止加仓金额) 
         {
            canGridBuy = false;
            Print("[GRID] 多单浮亏=", DoubleToString(buyP, 2), " <= 限制=", g_单边浮亏停止加仓金额, " 停止加仓");
         }
      }
      if (canGridBuy)
      {
         double lastBuy = LastOpenPrice(OP_BUY);
         Print("[GRID] 多单加仓检查: Bid=", DoubleToString(Bid, Dig()), " 最后开仓价=", DoubleToString(lastBuy, Dig()), " 加仓距离=", g_加仓距离);
         if (Bid <= lastBuy - g_加仓距离*pt) 
         {
            Print("[GRID] 触发多单加仓");
            OpenOrder(OP_BUY, CalcLots(buyCount), "GridBuy");
         }
      }
   }
   if (allowSell && sellCount>0 && sellCount<g_加仓次数 && !g_锁仓空)
   {
      bool canGridSell = true;
      if (g_启用金额结算 && g_单边浮亏停止加仓金额 != 0.0)
      {
         double sellP = SideProfit(OP_SELL);
         if (sellP <= g_单边浮亏停止加仓金额) 
         {
            canGridSell = false;
            Print("[GRID] 空单浮亏=", DoubleToString(sellP, 2), " <= 限制=", g_单边浮亏停止加仓金额, " 停止加仓");
         }
      }
      if (canGridSell)
      {
         double lastSell = LastOpenPrice(OP_SELL);
         Print("[GRID] 空单加仓检查: Ask=", DoubleToString(Ask, Dig()), " 最后开仓价=", DoubleToString(lastSell, Dig()), " 加仓距离=", g_加仓距离);
         if (Ask >= lastSell + g_加仓距离*pt) 
         {
            Print("[GRID] 触发空单加仓");
            OpenOrder(OP_SELL, CalcLots(sellCount), "GridSell");
         }
      }
   }
}

void ManageSingleTrade()
{
   if (TimeCurrent() - lastTradeTime < 1) return;
   if (g_nextStartTime > 0 && TimeCurrent() < g_nextStartTime) return;
   if (CountOrders(OP_BUY)>0 || CountOrders(OP_SELL)>0) return;

   double pt = Pt(); int dg = Dig();
   double stopLevel = MarketInfo(Symbol(), MODE_STOPLEVEL)*pt;
   if (stopLevel < pt) stopLevel = pt;

   bool allowBuy  = (开仓方向==DIR_BOTH||开仓方向==DIR_BUY)  && IsTrendAllow(OP_BUY);
   bool allowSell = (开仓方向==DIR_BOTH||开仓方向==DIR_SELL) && IsTrendAllow(OP_SELL);

   if (allowBuy)
   {
      double sl = NormalizeDouble(Ask - 单单止损点数*pt, dg);
      double tp = NormalizeDouble(Ask + g_平均止盈点数*pt, dg);
      if (Ask-sl < stopLevel) sl = NormalizeDouble(Ask-stopLevel, dg);
      if (tp-Ask < stopLevel) tp = NormalizeDouble(Ask+stopLevel, dg);
      OpenOrder(OP_BUY, g_下单手数, "SingleBuy", sl, tp);
   }
   else if (allowSell)
   {
      double sl = NormalizeDouble(Bid + 单单止损点数*pt, dg);
      double tp = NormalizeDouble(Bid - g_平均止盈点数*pt, dg);
      if (sl-Bid < stopLevel) sl = NormalizeDouble(Bid+stopLevel, dg);
      if (Bid-tp < stopLevel) tp = NormalizeDouble(Bid-stopLevel, dg);
      OpenOrder(OP_SELL, g_下单手数, "SingleSell", sl, tp);
   }
}


//==================== 仪表盘 UI（金手指风格）====================//
// 黑底金边，Microsoft YaHei字体，左上角固定
// 面板常量
#define PANEL_X       10
#define PANEL_Y       30
#define PANEL_W       360
#define PANEL_FONT    "Microsoft YaHei"
#define PANEL_FS      10
#define PANEL_CORNER  CORNER_LEFT_UPPER

bool g_dashOpen  = true;
bool g_menuOpen  = false;
bool g_dashShowBuySection  = false;
bool g_dashShowSellSection = false;

// ---- 创建/更新 OBJ_LABEL ----
void PL(string name, string text, int x, int y, color clr, int fs=PANEL_FS)
{
   if (ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER,     PANEL_CORNER);
      ObjectSetInteger(0, name, OBJPROP_BACK,       false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
      ObjectSetString(0,  name, OBJPROP_FONT,       PANEL_FONT);
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE,  fs);
   ObjectSetInteger(0, name, OBJPROP_COLOR,     clr);
   ObjectSetString(0,  name, OBJPROP_TEXT,      text);
}

// ---- 创建/更新 OBJ_RECTANGLE_LABEL（色块/背景）----
void PR(string name, int x, int y, int w, int h, color bg, color border=clrNONE)
{
   if (ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER,      PANEL_CORNER);
      ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, name, OBJPROP_BACK,        false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE,  false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,      true);
      ObjectSetInteger(0, name, OBJPROP_ZORDER,      0);
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE,     w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE,     h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR,   bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR,     (border==clrNONE ? bg : border));
}

// ---- 创建/更新按钮 ----
void PB(string name, string text, int x, int y, int w, int h, color bg, color fg)
{
   if (ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER,     PANEL_CORNER);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
      ObjectSetString(0,  name, OBJPROP_FONT,       PANEL_FONT);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE,   PANEL_FS);
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE,   x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE,   y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE,       w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE,       h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR,     bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR,       fg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR,clrGoldenrod);
   ObjectSetString(0,  name, OBJPROP_TEXT,        text);
   ObjectSetInteger(0, name, OBJPROP_STATE,       false);
}

// ---- 删除对象（含文字标签）----
void PD(string name) { ObjectDelete(0, name); }

// ---- 行Y坐标 ----
int PY(int row) { return PANEL_Y + row * 20; }

// 与 Dashboard_Create 行计数一致，用于背景高度（无仓侧不展开多空区块、已去掉底部「持仓」汇总行）
int Dashboard_CalcLastRow(bool menuOpen)
{
   int buyCnt  = CountOrders(OP_BUY);
   int sellCnt = CountOrders(OP_SELL);
   int row = 2 + 5;
   if (buyCnt  > 0) row += 3;
   if (sellCnt > 0) row += 3;
   row += 2;
   row += 1;
   if (menuOpen) row += 5;
   return row;
}

int PanelHeight(bool menuOpen)
{
   return (Dashboard_CalcLastRow(menuOpen) * 20) + 30;
}

// ---- 创建整个仪表盘 ----
void Dashboard_Create()
{
   int bgH = g_dashOpen ? PanelHeight(g_menuOpen) : 26; // 收起时只显示标题行
   PR("DP_BG", PANEL_X, PANEL_Y, PANEL_W, bgH, Black, clrGoldenrod);

   PL("DP_TITLE",  "  量化仪表盘", PANEL_X + 8, PANEL_Y + 5, clrGoldenrod, 11);
   PB("DP_TOGGLE", g_dashOpen ? "▼" : "▶",
      PANEL_X + PANEL_W - 28, PANEL_Y + 3, 24, 18, C'40,40,40', clrGoldenrod);

   if (!g_dashOpen) return;

   PR("DP_SEP0", PANEL_X + 8, PY(1) + 18, PANEL_W - 16, 1, clrGoldenrod);

   int dg  = Dig();
   int row = 2;
   int lx  = PANEL_X + 12;
   int vx  = PANEL_X + 100;

   // 账户信息
   double balance    = AccountBalance();
   double equity     = AccountEquity();
   double margin     = AccountMargin();
   double freeMargin = AccountFreeMargin();
   int    sprPts     = (int)MarketInfo(Symbol(), MODE_SPREAD);

   PL("DP_BAL_L", "余额:",   lx, PY(row)+2, clrGoldenrod);
   PL("DP_BAL_V", DoubleToString(balance,2) + " " + AccountCurrency(), vx, PY(row)+2, clrWhite); row++;

   PL("DP_EQU_L", "净值:",   lx, PY(row)+2, clrGoldenrod);
   PL("DP_EQU_V", DoubleToString(equity,2) + " " + AccountCurrency(),  vx, PY(row)+2, (equity>balance)?clrLime:(equity<balance?clrTomato:clrWhite)); row++;

   PL("DP_MAR_L", "保证金:", lx, PY(row)+2, clrGoldenrod);
   PL("DP_MAR_V", "用:" + DoubleToString(margin,2) + "  余:" + DoubleToString(freeMargin,2), vx, PY(row)+2, clrSilver); row++;

   string modeStr  = 启用一单一结 ? "一单一结" : (启用网格模式 ? "网格" : "手动");
   string trendStr = 启用趋势过滤 ? "开" : "关";
   PL("DP_SYM_L", "品种:",   lx, PY(row)+2, clrGoldenrod);
   PL("DP_SYM_V", Symbol() + "  " + modeStr + "  趋势:" + trendStr, vx, PY(row)+2, clrAquamarine); row++;

   PL("DP_SPR_L", "点差:",   lx, PY(row)+2, clrGoldenrod);
   PL("DP_SPR_V", IntegerToString(sprPts) + "点  买:" + DoubleToString(Bid,dg) + " 卖:" + DoubleToString(Ask,dg),
      vx, PY(row)+2, (sprPts<=30)?clrLime:(sprPts<=80?clrOrange:clrTomato)); row++;

   PR("DP_SEP1", PANEL_X + 8, PY(row)-2, PANEL_W - 16, 1, clrGoldenrod);

   int    buyCnt   = CountOrders(OP_BUY);
   double buyLots  = SideLots(OP_BUY);
   double buyAvg   = SideWeightedPrice(OP_BUY);
   double buyProfit = 0;
   for (int i = OrdersTotal()-1; i >= 0; i--)
   { if (!OrderSelect(i,SELECT_BY_POS,MODE_TRADES)) continue; if (!IsMyNormalOrder()||OrderType()!=OP_BUY) continue; buyProfit += OrderProfit()+OrderSwap()+OrderCommission(); }
   double buyTP = (buyCnt>0) ? NormalizeDouble(buyAvg + g_平均止盈点数*Pt(), dg) : 0;

   if (buyCnt > 0)
   {
      PL("DP_BUY_L",  "多▲:",    lx, PY(row)+2, clrAquamarine);
      PL("DP_BUY_V",  IntegerToString(buyCnt) + "单  " + DoubleToString(buyLots,2) + "手" + (g_锁仓多?" [锁]":""),
         vx, PY(row)+2, clrWhite); row++;
      PL("DP_BUY2_L", "  均价:", lx, PY(row)+2, clrAquamarine);
      PL("DP_BUY2_V", DoubleToString(buyAvg,dg) + "  止盈:" + DoubleToString(buyTP,dg),
         vx, PY(row)+2, clrWhite); row++;
      PL("DP_BUY3_L", "  浮盈:", lx, PY(row)+2, clrAquamarine);
      PL("DP_BUY3_V", (buyProfit>=0?"+":"") + DoubleToString(buyProfit,2) + "美元",
         vx, PY(row)+2, (buyProfit>=0)?clrLime:clrTomato); row++;
   }

   int    sellCnt   = CountOrders(OP_SELL);
   double sellLots  = SideLots(OP_SELL);
   double sellAvg   = SideWeightedPrice(OP_SELL);
   double sellProfit = 0;
   for (int j = OrdersTotal()-1; j >= 0; j--)
   { if (!OrderSelect(j,SELECT_BY_POS,MODE_TRADES)) continue; if (!IsMyNormalOrder()||OrderType()!=OP_SELL) continue; sellProfit += OrderProfit()+OrderSwap()+OrderCommission(); }
   double sellTP = (sellCnt>0) ? NormalizeDouble(sellAvg - g_平均止盈点数*Pt(), dg) : 0;

   if (sellCnt > 0)
   {
      PL("DP_SELL_L",  "空▼:",    lx, PY(row)+2, clrTomato);
      PL("DP_SELL_V",  IntegerToString(sellCnt) + "单  " + DoubleToString(sellLots,2) + "手" + (g_锁仓空?" [锁]":""),
         vx, PY(row)+2, clrWhite); row++;
      PL("DP_SELL2_L", "  均价:", lx, PY(row)+2, clrTomato);
      PL("DP_SELL2_V", DoubleToString(sellAvg,dg) + "  止盈:" + DoubleToString(sellTP,dg),
         vx, PY(row)+2, clrWhite); row++;
      PL("DP_SELL3_L", "  浮盈:", lx, PY(row)+2, clrTomato);
      PL("DP_SELL3_V", (sellProfit>=0?"+":"") + DoubleToString(sellProfit,2) + "美元",
         vx, PY(row)+2, (sellProfit>=0)?clrLime:clrTomato); row++;
   }

   PR("DP_SEP2", PANEL_X + 8, PY(row)-2, PANEL_W - 16, 1, clrGoldenrod);

   bool hasLock = (g_锁仓多 || g_锁仓空);
   double totalProfit = hasLock ? BasketProfitAll() : BasketProfit();
   string totalSign = (totalProfit>=0) ? "+" : "";
   PL("DP_PNL_L",  "EA浮盈:", lx, PY(row)+2, clrGoldenrod);
   PL("DP_PNL_V",  totalSign + DoubleToString(totalProfit,2) + "美元",
      vx, PY(row)+2, (totalProfit>=0)?clrLime:clrTomato); row++;

   double acctP = AccountEquity() - AccountBalance();
   PL("DP_ACCTPNL_L", "账户浮盈:", lx, PY(row)+2, clrGoldenrod);
   PL("DP_ACCTPNL_V", (acctP>=0?"+":"") + DoubleToString(acctP,2) + "美元",
      vx, PY(row)+2, (acctP>=0)?clrLime:clrTomato); row++;

   double pct = (g_亏损平仓金额!=0) ? MathAbs(totalProfit/g_亏损平仓金额)*100 : 0;
   if (pct > 100) pct = 100;
   PL("DP_RISK_L", "风控:",   lx, PY(row)+2, clrGoldenrod);
   PL("DP_RISK_V", "限:" + DoubleToString(g_亏损平仓金额,0) + "  已用:" + DoubleToString(pct,1) + "%",
      vx, PY(row)+2, (pct<50)?clrLime:(pct<80?clrOrange:clrTomato)); row++;

   PR("DP_SEP3", PANEL_X + 8, PY(row)-2, PANEL_W - 16, 1, clrGoldenrod);

   string menuLabel = g_menuOpen ? "▲  平仓操作  ▲" : "▼  平仓操作  ▼";
   PB("DP_MENU_BTN", menuLabel, PANEL_X + 8, PY(row)+2, PANEL_W - 16, 20, C'80,20,20', clrGoldenrod); row++;

   g_dashShowBuySection  = (buyCnt > 0);
   g_dashShowSellSection = (sellCnt > 0);

   if (!g_menuOpen) return;

   int bw = (PANEL_W - 18) / 2;
   int bh = 20;
   int x1 = PANEL_X + 8;
   int x2 = x1 + bw + 2;

   PB("BTN_CLOSE_ALL",      "全部平仓", x1, PY(row)+2, bw, bh, C'120,20,20',  clrWhite);
   PB("BTN_CLOSE_ONECLICK", "一键全平", x2, PY(row)+2, bw, bh, C'120,100,0',  clrWhite); row++;
   PB("BTN_CLOSE_BUY",      "平仓多单", x1, PY(row)+2, bw, bh, C'0,80,80',    clrWhite);
   PB("BTN_CLOSE_SELL",     "平仓空单", x2, PY(row)+2, bw, bh, C'80,0,80',    clrWhite); row++;
   PB("BTN_CLOSE_PROFIT",   "平盈利单", x1, PY(row)+2, bw, bh, C'0,100,40',   clrWhite);
   PB("BTN_CLOSE_LOSS",     "平亏损单", x2, PY(row)+2, bw, bh, C'100,40,0',   clrWhite); row++;
   PB("BTN_LOCK_BUY",       "锁多单",   x1, PY(row)+2, bw, bh, C'0,60,100',   clrWhite);
   PB("BTN_LOCK_SELL",      "锁空单",   x2, PY(row)+2, bw, bh, C'100,60,0',   clrWhite); row++;
   PB("BTN_UNLOCK_BUY",     "解锁多单", x1, PY(row)+2, bw, bh, C'20,80,80',   clrWhite);
   PB("BTN_UNLOCK_SELL",    "解锁空单", x2, PY(row)+2, bw, bh, C'20,80,80',   clrWhite);
}

void Dashboard_Delete()
{
   string objs[] = {
      "DP_BG","DP_TITLE","DP_TOGGLE","DP_SEP0",
      "DP_BAL_L","DP_BAL_V","DP_EQU_L","DP_EQU_V",
      "DP_MAR_L","DP_MAR_V","DP_SYM_L","DP_SYM_V",
      "DP_SPR_L","DP_SPR_V","DP_SEP1",
      "DP_BUY_L","DP_BUY_V","DP_BUY2_L","DP_BUY2_V","DP_BUY3_L","DP_BUY3_V",
      "DP_SELL_L","DP_SELL_V","DP_SELL2_L","DP_SELL2_V","DP_SELL3_L","DP_SELL3_V",
      "DP_SEP2",
      "DP_PNL_L","DP_PNL_V","DP_RISK_L","DP_RISK_V",
      "DP_ACCTPNL_L","DP_ACCTPNL_V",
      "DP_SEP3","DP_MENU_BTN",
      "BTN_CLOSE_ALL","BTN_CLOSE_ONECLICK",
      "BTN_CLOSE_BUY","BTN_CLOSE_SELL",
      "BTN_CLOSE_PROFIT","BTN_CLOSE_LOSS",
      "BTN_LOCK_BUY","BTN_LOCK_SELL",
      "BTN_UNLOCK_BUY","BTN_UNLOCK_SELL"
   };
   for (int i = 0; i < ArraySize(objs); i++) PD(objs[i]);
}

void Dashboard_Refresh()
{
   if (!g_dashOpen) return;
   int bcFast = CountOrders(OP_BUY);
   int scFast = CountOrders(OP_SELL);
   if ((bcFast > 0) != g_dashShowBuySection || (scFast > 0) != g_dashShowSellSection)
   {
      Dashboard_Delete();
      Dashboard_Create();
      ChartRedraw(0);
      return;
   }

   int dg = Dig();

   double balance = AccountBalance();
   double equity  = AccountEquity();
   double margin  = AccountMargin();
   double freeM   = AccountFreeMargin();
   int    sprPts  = (int)MarketInfo(Symbol(), MODE_SPREAD);

   ObjectSetString(0,  "DP_BAL_V", OBJPROP_TEXT, DoubleToString(balance,2) + " " + AccountCurrency());
   ObjectSetString(0,  "DP_EQU_V", OBJPROP_TEXT, DoubleToString(equity,2) + " " + AccountCurrency());
   ObjectSetInteger(0, "DP_EQU_V", OBJPROP_COLOR, (equity>balance)?clrLime:(equity<balance?clrTomato:clrWhite));
   ObjectSetString(0,  "DP_MAR_V", OBJPROP_TEXT, "用:" + DoubleToString(margin,2) + "  余:" + DoubleToString(freeM,2));

   string modeStr  = 启用一单一结 ? "一单一结" : (启用网格模式 ? "网格" : "手动");
   string trendStr = 启用趋势过滤 ? "开" : "关";
   ObjectSetString(0,  "DP_SYM_V", OBJPROP_TEXT, Symbol() + "  " + modeStr + "  趋势:" + trendStr);
   ObjectSetString(0,  "DP_SPR_V", OBJPROP_TEXT,
      IntegerToString(sprPts) + "点  买:" + DoubleToString(Bid,dg) + " 卖:" + DoubleToString(Ask,dg));
   ObjectSetInteger(0, "DP_SPR_V", OBJPROP_COLOR, (sprPts<=30)?clrLime:(sprPts<=80?clrOrange:clrTomato));

   // 一次遍历计算多空浮盈，避免重复循环
   int    buyCnt = 0, sellCnt = 0;
   double buyLots = 0, sellLots = 0;
   double buyAvg = 0, sellAvg = 0;
   double buyProfit = 0, sellProfit = 0;
   double buyPxLot = 0, sellPxLot = 0;

   for (int i = OrdersTotal()-1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyNormalOrder()) continue;
      double p = OrderProfit() + OrderSwap() + OrderCommission();
      if (OrderType() == OP_BUY)
      {
         buyCnt++;
         buyLots   += OrderLots();
         buyPxLot  += OrderOpenPrice() * OrderLots();
         buyProfit += p;
      }
      else if (OrderType() == OP_SELL)
      {
         sellCnt++;
         sellLots   += OrderLots();
         sellPxLot  += OrderOpenPrice() * OrderLots();
         sellProfit += p;
      }
   }
   if (buyLots  > 0) buyAvg  = buyPxLot  / buyLots;
   if (sellLots > 0) sellAvg = sellPxLot / sellLots;

   double buyTP  = (buyCnt>0)  ? NormalizeDouble(buyAvg  + g_平均止盈点数*Pt(), dg) : 0;
   double sellTP = (sellCnt>0) ? NormalizeDouble(sellAvg - g_平均止盈点数*Pt(), dg) : 0;

   if (buyCnt > 0)
   {
      ObjectSetString(0, "DP_BUY_V",  OBJPROP_TEXT,
         IntegerToString(buyCnt) + "单  " + DoubleToString(buyLots,2) + "手" + (g_锁仓多?" [锁]":""));
      ObjectSetString(0, "DP_BUY2_V", OBJPROP_TEXT,
         DoubleToString(buyAvg,dg) + "  止盈:" + DoubleToString(buyTP,dg));
      ObjectSetString(0,  "DP_BUY3_V", OBJPROP_TEXT,
         (buyProfit>=0?"+":"") + DoubleToString(buyProfit,2) + "美元");
      ObjectSetInteger(0, "DP_BUY3_V", OBJPROP_COLOR, (buyProfit>=0)?clrLime:clrTomato);
   }

   if (sellCnt > 0)
   {
      ObjectSetString(0, "DP_SELL_V",  OBJPROP_TEXT,
         IntegerToString(sellCnt) + "单  " + DoubleToString(sellLots,2) + "手" + (g_锁仓空?" [锁]":""));
      ObjectSetString(0, "DP_SELL2_V", OBJPROP_TEXT,
         DoubleToString(sellAvg,dg) + "  止盈:" + DoubleToString(sellTP,dg));
      ObjectSetString(0,  "DP_SELL3_V", OBJPROP_TEXT,
         (sellProfit>=0?"+":"") + DoubleToString(sellProfit,2) + "美元");
      ObjectSetInteger(0, "DP_SELL3_V", OBJPROP_COLOR, (sellProfit>=0)?clrLime:clrTomato);
   }

   bool hasLock = (g_锁仓多 || g_锁仓空);
   double totalProfit = hasLock ? BasketProfitAll() : (buyProfit + sellProfit);
   ObjectSetString(0,  "DP_PNL_V", OBJPROP_TEXT,
      (totalProfit>=0?"+":"") + DoubleToString(totalProfit,2) + "美元");
   ObjectSetInteger(0, "DP_PNL_V", OBJPROP_COLOR, (totalProfit>=0)?clrLime:clrTomato);

   double pct = (g_亏损平仓金额!=0) ? MathAbs(totalProfit/g_亏损平仓金额)*100 : 0;
   if (pct > 100) pct = 100;
   ObjectSetString(0,  "DP_RISK_V", OBJPROP_TEXT,
      "限:" + DoubleToString(g_亏损平仓金额,0) + "  已用:" + DoubleToString(pct,1) + "%");
   ObjectSetInteger(0, "DP_RISK_V", OBJPROP_COLOR, (pct<50)?clrLime:(pct<80?clrOrange:clrTomato));

   ChartRedraw(0);
}

bool ShowConfirmDialog(string btnName, string actionDesc)
{
   string msg = "你确定要执行【" + btnName + "】吗？\n\n操作说明：" + actionDesc;
   return (MessageBox(msg, "操作确认", MB_OKCANCEL) == 1);
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if (id != CHARTEVENT_OBJECT_CLICK) return;

   if (sparam == "DP_TOGGLE")
   {
      g_dashOpen = !g_dashOpen;
      Dashboard_Delete();
      Dashboard_Create();
      ChartRedraw(0);
      return;
   }
   if (sparam == "DP_MENU_BTN")
   {
      g_menuOpen = !g_menuOpen;
      Dashboard_Delete();
      Dashboard_Create();
      ChartRedraw(0);
      return;
   }

   if (ObjectFind(0, sparam) >= 0)
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);

   if      (sparam == "BTN_CLOSE_ALL")      { if(ShowConfirmDialog("全部平仓",  "平掉本EA所有多单/空单"))          CloseAll(); }
   else if (sparam == "BTN_CLOSE_BUY")      { if(ShowConfirmDialog("平仓多单",  "仅平掉本EA所有多单"))             CloseByType(OP_BUY); }
   else if (sparam == "BTN_CLOSE_SELL")     { if(ShowConfirmDialog("平仓空单",  "仅平掉本EA所有空单"))             CloseByType(OP_SELL); }
   else if (sparam == "BTN_CLOSE_PROFIT")   { if(ShowConfirmDialog("平盈利单",  "仅平掉浮盈为正的订单"))           CloseByProfit(true); }
   else if (sparam == "BTN_CLOSE_LOSS")     { if(ShowConfirmDialog("平亏损单",  "仅平掉浮亏为负的订单"))           CloseByProfit(false); }
   else if (sparam == "BTN_CLOSE_ONECLICK") { if(ShowConfirmDialog("一键全平",  "平掉本EA所有多单/空单"))          CloseAll(); }
   else if (sparam == "BTN_LOCK_BUY")       { if(ShowConfirmDialog("锁多单",    "对多单开等量空单锁仓，暂停多单加仓")) LockBuy(); }
   else if (sparam == "BTN_LOCK_SELL")      { if(ShowConfirmDialog("锁空单",    "对空单开等量多单锁仓，暂停空单加仓")) LockSell(); }
   else if (sparam == "BTN_UNLOCK_BUY")     { if(ShowConfirmDialog("解锁多单",  "平掉多单锁仓单，恢复多单加仓"))   UnlockBuy(); }
   else if (sparam == "BTN_UNLOCK_SELL")    { if(ShowConfirmDialog("解锁空单",  "平掉空单锁仓单，恢复空单加仓"))   UnlockSell(); }
}

//==================== 标准入口 ====================//
int OnInit()
{
   Print("[INIT] ========== EA初始化开始 ==========");
   Print("[INIT] 版本: v2.0");
   Print("[INIT] 品种: ", Symbol());
   Print("[INIT] 魔术码: ", 魔术码);
   
   MathSrand((int)GetTickCount());
   ResetRuntimeParams();
   ParseLotList(手数列表);
   Comment("授权状态: 正常");

   // 启动时扫描已有锁仓单，恢复锁仓状态（防止重启后状态丢失）
   Print("[INIT] 扫描已有订单，恢复锁仓状态");
   int totalOrders = 0;
   for (int i = OrdersTotal()-1; i >= 0; i--)
   {
      if (!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;
      if (!IsMyOrder()) continue;
      totalOrders++;
      string cmt = OrderComment();
      if (StringFind(cmt, "Lock_Buy") >= 0 && !g_锁仓多)
      { 
         g_锁仓多 = true; 
         g_锁仓多Ticket = OrderTicket(); 
         Print("[INIT] 发现多单锁仓单 ticket=", g_锁仓多Ticket);
      }
      if (StringFind(cmt, "Lock_Sell") >= 0 && !g_锁仓空)
      { 
         g_锁仓空 = true; 
         g_锁仓空Ticket = OrderTicket(); 
         Print("[INIT] 发现空单锁仓单 ticket=", g_锁仓空Ticket);
      }
   }
   Print("[INIT] 已有订单数量: ", totalOrders);

   datetime nowInit = TimeLocal();
   Print("[INIT] 授权检查: 当前时间=", TimeToString(nowInit, TIME_DATE|TIME_SECONDS),
         " 到期时间=", TimeToString(g_author_expire, TIME_DATE|TIME_SECONDS));
   if (nowInit >= g_author_expire) 
   { 
      Print("[INIT] *** 授权已过期 ***");
      Alert("请联系作者授权"); 
      return(INIT_FAILED); 
   }
   Print("[INIT] 授权验证通过");

   Print("[INIT] 模式配置:");
   Print("[INIT]   网格模式=", (启用网格模式?"开":"关"));
   Print("[INIT]   一单一结=", (启用一单一结?"开":"关"));
   Print("[INIT]   趋势过滤=", (启用趋势过滤?"开":"关"));
   Print("[INIT]   列表手数=", (启用列表手数?"开":"关"));
   Print("[INIT]   金额结算=", (g_启用金额结算?"开":"关"));
   Print("[INIT]   开仓方向=", 开仓方向);

   Dashboard_Create();
   
   // EA启动时立即检查一次平仓条件（重要：接管已有持仓时立即判断是否需要平仓）
   Print("[INIT] EA启动，立即检查平仓条件");
   ManageRiskAndTP();
   
   Print("[INIT] ========== EA初始化完成 ==========");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   Dashboard_Delete();
   ObjectDelete(0, "TP_LINE_BUY");
   ObjectDelete(0, "TP_LINE_SELL");
   Print("EA停止 reason=", reason);
}

void OnTick()
{
   if (!IsTradeAllowed()) 
   {
      Print("[TICK] 交易未允许，跳过");
      return;
   }
   if (Bars < 最小K线数量) 
   {
      Print("[TICK] K线数量不足，当前=", Bars, " 需要=", 最小K线数量);
      return;
   }

   // 每30秒输出一次状态
   static datetime lastStatusTime = 0;
   if (TimeCurrent() - lastStatusTime >= 30)
   {
      lastStatusTime = TimeCurrent();
      double accProfit = AccountEquity() - AccountBalance();
      int buyCnt = CountOrders(OP_BUY);
      int sellCnt = CountOrders(OP_SELL);
      Print("[TICK] ========== 状态报告 ==========");
      Print("[TICK] 时间=", TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS));
      Print("[TICK] 账户: 余额=", DoubleToString(AccountBalance(), 2), 
            " 净值=", DoubleToString(AccountEquity(), 2),
            " 浮盈=", DoubleToString(accProfit, 2));
      Print("[TICK] 持仓: 多单=", buyCnt, " 空单=", sellCnt);
      Print("[TICK] 模式: 网格=", 启用网格模式, " 一单一结=", 启用一单一结, " 金额结算=", g_启用金额结算);
      Print("[TICK] 锁仓: 多=", g_锁仓多, " 空=", g_锁仓空);
      Print("[TICK] ========== 状态报告结束 ==========");
   }

   datetime nowTick = TimeLocal();
   if (nowTick >= g_author_expire)
   {
      Print("[AUTHOR] 已超过授权截止时间，停止运行");
      CloseAll(); Alert("请联系作者授权"); ExpertRemove(); return;
   }

   CheckLockOrderExists();

   Dashboard_Refresh();

   // 先检查风控和止盈（无论什么模式都要检查）
   Print("[TICK] 开始检查风控和止盈");
   ManageRiskAndTP();

   if (启用一单一结)
   {
      Print("[TICK] 执行一单一结模式");
      ManageSingleTrade();
   }
   else if (启用网格模式)
   {
      Print("[TICK] 执行网格模式");
      if (!g_启用金额结算)
         UpdateTakeProfitLines();
      ManageGrid();
   }
   else
   {
      Print("[TICK] 无交易模式启用");
   }
}
