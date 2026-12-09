import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_stock_picker/pages/kline_page.dart';
import 'package:k_chart_plus/k_chart_plus.dart';
import 'package:voice_stock_picker/services/api_service.dart';
import 'package:voice_stock_picker/widgets/indicator_panel.dart';

void main() {
  final bars = List.generate(260, (index) {
    final date = DateTime.utc(2024, 1, 1).add(Duration(days: index));
    final close = 10.0 + index / 10;
    return {
      'date': date.toIso8601String(),
      'open': close - 0.1,
      'high': close + 0.2,
      'low': close - 0.2,
      'close': close,
      'volume': 1000,
    };
  });

  ApiService apiFor(List<Map<String, Object>> response, {String? through}) {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.path, '/api/stock/000001/kline');
          expect(options.queryParameters, {
            'period': 'daily',
            'source': 'tdx_qfq',
            if (through != null) 'through': through,
          });
          handler.resolve(Response(requestOptions: options, data: response));
        },
      ),
    );
    return ApiService(dio: dio);
  }

  dynamic chartPainter(WidgetTester tester) {
    final paints = tester.widgetList<CustomPaint>(
      find.descendant(
        of: find.byType(KChartWidget),
        matching: find.byType(CustomPaint),
      ),
    );
    final chart = paints.firstWhere(
      (paint) => paint.painter.runtimeType.toString() == 'ChartPainter',
    );
    return chart.painter;
  }

  double chartScale(WidgetTester tester) =>
      chartPainter(tester).scaleX as double;

  Future<void> pinch(
    WidgetTester tester, {
    required Offset firstStart,
    required Offset secondStart,
    required Offset firstEnd,
    required Offset secondEnd,
  }) async {
    final first = await tester.startGesture(firstStart, pointer: 1);
    final second = await tester.startGesture(secondStart, pointer: 2);
    await tester.pump();
    await first.moveTo(firstEnd);
    await second.moveTo(secondEnd);
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pump();
  }

  testWidgets('K线页面渲染前复权行情和默认成交量', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: KlinePage(
          stockCode: '000001',
          stockName: '平安银行',
          apiService: apiFor(bars),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('kline-chart-daily')), findsOneWidget);
    final chart = tester.widget<KChartWidget>(find.byType(KChartWidget));
    expect(chart.datas!.last.close, bars.last['close']);
    final painter = chartPainter(tester);
    expect(painter.mStopIndex - painter.mStartIndex + 1, 200);
    expect(painter.mStopIndex, chart.datas!.length - 1);
    expect(chart.xFrontPadding, 16);
    expect(chart.showNowPrice, isFalse);
    final movingAverage = chart.mainIndicators.whereType<MAIndicator>().single;
    expect(movingAverage.calcParams, [5, 10, 20, 60, 120, 200]);
    expect(movingAverage.indicatorStyle.maColors.toSet(), hasLength(6));
    expect(chart.minScaleX, 0.12);
    expect(chart.maxScaleX, 3.0);
    expect(chart.chartColors.upColor, const Color(0xFFF52D3A));
    expect(chart.chartColors.dnColor, const Color(0xFF00A65A));
    expect(chart.chartColors.volUpColor, const Color(0xFFF52D3A));
    expect(chart.chartColors.volDnColor, const Color(0xFF00A65A));
    expect(chart.chartColors.nowPriceUpColor, const Color(0xFFF52D3A));
    expect(chart.chartColors.nowPriceDnColor, const Color(0xFF00A65A));
    expect(find.textContaining('000001'), findsOneWidget);
    final volume = tester.widget<Switch>(
      find.byKey(const ValueKey('indicator-成交量')),
    );
    expect(volume.value, isTrue);
  });

  testWidgets('K线支持日周月年周期切换', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: KlinePage(stockCode: '000001', apiService: apiFor(bars))),
    );
    await tester.pumpAndSettle();

    expect(find.text('日K'), findsOneWidget);
    expect(find.text('周K'), findsOneWidget);
    expect(find.text('月K'), findsOneWidget);
    expect(find.text('年K'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('period-monthly')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('kline-chart-monthly')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('period-yearly')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('kline-chart-yearly')), findsOneWidget);
  });

  testWidgets('任意方向向内缩小、向外放大且不依赖焦点', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: KlinePage(stockCode: '000001', apiService: apiFor(bars))),
    );
    await tester.pumpAndSettle();

    final rect = tester.getRect(
      find.byKey(const ValueKey('kline-chart-daily')),
    );
    final center = rect.center;
    final initialScale = chartScale(tester);

    await pinch(
      tester,
      firstStart: center - const Offset(100, 0),
      secondStart: center + const Offset(100, 0),
      firstEnd: center - const Offset(30, 0),
      secondEnd: center + const Offset(30, 0),
    );
    final afterHorizontalPinchIn = chartScale(tester);
    expect(afterHorizontalPinchIn, lessThan(initialScale));

    await pinch(
      tester,
      firstStart: center - const Offset(0, 30),
      secondStart: center + const Offset(0, 30),
      firstEnd: center - const Offset(0, 90),
      secondEnd: center + const Offset(0, 90),
    );
    expect(chartScale(tester), greaterThan(afterHorizontalPinchIn));
  });

  testWidgets('没有前复权行情时不绘制示例K线', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: KlinePage(stockCode: '000001', apiService: apiFor([]))),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂无前复权行情'), findsOneWidget);
    expect(find.byType(KChartWidget), findsNothing);
  });

  testWidgets('历史日期后的日线不进入图表', (tester) async {
    const through = '2024-06-15';
    await tester.pumpWidget(
      MaterialApp(
        home: KlinePage(
          stockCode: '000001',
          apiService: apiFor(bars, through: through),
          through: through,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final chart = tester.widget<KChartWidget>(find.byType(KChartWidget));
    final last = DateTime.fromMillisecondsSinceEpoch(
      chart.datas!.last.time!,
      isUtc: true,
    );
    expect(last.toIso8601String().split('T').first, through);
  });

  testWidgets('指标开关可同时启用 MACD KDJ RSI', (tester) async {
    final controller = IndicatorController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: IndicatorPanel(controller: controller)),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('indicator-MACD')));
    await tester.tap(find.byKey(const ValueKey('indicator-KDJ')));
    await tester.tap(find.byKey(const ValueKey('indicator-RSI')));
    await tester.pump();

    expect(controller.macd, isTrue);
    expect(controller.kdj, isTrue);
    expect(controller.rsi, isTrue);
    controller.dispose();
  });
}
