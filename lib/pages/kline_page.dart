import 'dart:math';

import 'package:flutter/material.dart';
import 'package:k_chart_plus/k_chart_plus.dart';

import '../widgets/indicator_panel.dart';
import '../services/api_service.dart';

const _chinaRiseColor = Color(0xFFF52D3A);
const _chinaFallColor = Color(0xFF00A65A);
const _defaultVisibleCandles = 200;
const _rightChartPadding = 16.0;
const _priceChartStyle = KChartStyle.withDimensions(
  topPadding: 32,
  pointWidth: 7,
  candleWidth: 4.2,
  candleLineWidth: 0.8,
  volWidth: 4.2,
);
const _priceMAStyle = MAStyle(
  lineWidth: 1.7,
  legendFontSize: 11,
  legendFontWeight: FontWeight.w600,
  maColors: [
    Color(0xFF252938),
    Color(0xFF9C6100),
    Color(0xFF6950A1),
    Color(0xFF36733B),
    Color(0xFF216C99),
    Color(0xFF9D3C70),
  ],
);
const _chinaKChartColors = KChartColors(
  upColor: _chinaRiseColor,
  dnColor: _chinaFallColor,
  volUpColor: _chinaRiseColor,
  volDnColor: _chinaFallColor,
  nowPriceUpColor: _chinaRiseColor,
  nowPriceDnColor: _chinaFallColor,
);

enum KlinePeriod { daily, weekly, monthly, yearly }

extension on KlinePeriod {
  String get label => switch (this) {
    KlinePeriod.daily => '日',
    KlinePeriod.weekly => '周',
    KlinePeriod.monthly => '月',
    KlinePeriod.yearly => '年',
  };
}

class _Bar {
  const _Bar({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
    required this.amount,
  });

  final DateTime time;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;
  final double amount;
}

class KlinePage extends StatefulWidget {
  const KlinePage({
    super.key,
    required this.stockCode,
    this.stockName,
    this.apiService,
    this.through,
    this.futuresPeriod,
    this.stockSequence = const [],
  });

  final String stockCode;
  final String? stockName;
  final ApiService? apiService;
  final String? through;
  final String? futuresPeriod;
  final List<({String code, String? name})> stockSequence;

  @override
  State<KlinePage> createState() => _KlinePageState();
}

class _KlinePageState extends State<KlinePage> {
  late final IndicatorController _indicators;
  List<_Bar> _dailyBars = [];
  List<KLineEntity> _data = [];
  bool _loading = true;
  bool _loadFailed = false;
  KlinePeriod _period = KlinePeriod.daily;
  late String? _futuresPeriod = widget.futuresPeriod;
  int _request = 0;
  bool? _favorite;
  late Future<void> _initialFavorite;
  late int _stockIndex = widget.stockSequence.indexWhere(
    (stock) => stock.code == widget.stockCode,
  );
  String get _stockCode => _stockIndex < 0
      ? widget.stockCode
      : widget.stockSequence[_stockIndex].code;
  String? get _stockName => _stockIndex < 0
      ? widget.stockName
      : widget.stockSequence[_stockIndex].name;
  int _stockRevision = 0;
  bool _savingFavorite = false;
  static const _futuresPeriods = {
    '30m': '30分钟', '60m': '60分钟', '120m': '120分钟', '1d': '日K', '1w': '周K',
  };

  @override
  void initState() {
    super.initState();
    _indicators = IndicatorController()..addListener(_refreshIndicators);
    _loadAdjustedBars();
    _initialFavorite = _loadFavorite();
  }

  Future<void> _loadFavorite() async {
    final revision = _stockRevision;
    try {
      final groups = await (widget.apiService ?? ApiService()).groupedWatchlist();
      if (!mounted || revision != _stockRevision) return;
      setState(() {
        _favorite = groups.any((group) =>
            (group['stocks'] as List? ?? const [])
                .whereType<Map>()
                .any((row) => row['code'] == _stockCode));
      });
    } catch (_) {
      // A tap can retry loading the collection state.
    }
  }

  Future<void> _toggleFavorite() async {
    setState(() => _savingFavorite = true);
    try {
      await _initialFavorite;
      if (!mounted) return;
      if (_favorite == null) await _loadFavorite();
      if (!mounted) return;
      final favorite = _favorite;
      if (favorite == null) throw StateError('Watchlist unavailable');
      final api = widget.apiService ?? ApiService();
      if (favorite) {
        await api.removeWatchlist(_stockCode);
      } else {
        await api.addWatchlist(_stockCode, _stockName ?? _stockCode);
      }
      if (!mounted) return;
      setState(() => _favorite = !favorite);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(favorite ? '已移出自选' : '已加入自选')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('自选更新失败，请重试')),
      );
    } finally {
      if (mounted) setState(() => _savingFavorite = false);
    }
  }

  Future<void> _loadAdjustedBars() async {
    final request = ++_request;
    final api = widget.apiService ?? ApiService();
    final futuresPeriod = _futuresPeriod;
    try {
      final rows = await (futuresPeriod == null
          ? api.getKline(_stockCode, through: widget.through)
          : api.getFuturesKline(_stockCode, futuresPeriod));
      if (!mounted || request != _request) return;
      final through = widget.through;
      final bars = rows
          .map(
            (row) => _Bar(
              time: DateTime.parse('${row['date']}'),
              open: (row['open'] as num).toDouble(),
              high: (row['high'] as num).toDouble(),
              low: (row['low'] as num).toDouble(),
              close: (row['close'] as num).toDouble(),
              volume: (row['volume'] as num?)?.toDouble() ?? 0,
              amount: (row['amount'] as num?)?.toDouble() ?? 0,
            ),
          )
          .where(
            (bar) =>
                through == null ||
                bar.time.toIso8601String().split('T').first.compareTo(through) <=
                    0,
          )
          .toList()
        ..sort((a, b) => a.time.compareTo(b.time));
      setState(() {
        _dailyBars = bars;
        _data = _entitiesFor(_period);
        _calculate();
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loadFailed = true;
        _loading = false;
      });
    }
  }

  void _switchStock(int step) {
    final next = _stockIndex + step;
    if (_savingFavorite || next < 0 || next >= widget.stockSequence.length) {
      return;
    }
    setState(() {
      _stockIndex = next;
      _stockRevision++;
      _favorite = null;
      _dailyBars = [];
      _data = [];
      _loading = true;
      _loadFailed = false;
    });
    _initialFavorite = _loadFavorite();
    _loadAdjustedBars();
  }

  void _setFuturesPeriod(String period) {
    if (period == _futuresPeriod && !_loadFailed) return;
    setState(() {
      _futuresPeriod = period;
      _data = [];
      _loading = true;
      _loadFailed = false;
    });
    _loadAdjustedBars();
  }

  @override
  void dispose() {
    _indicators
      ..removeListener(_refreshIndicators)
      ..dispose();
    super.dispose();
  }

  List<MainIndicator> get _mainIndicators => [
    MAIndicator(
      calcParams: const [5, 10, 20, 60, 120, 200],
      indicatorStyle: _priceMAStyle,
    ),
  ];

  List<SecondaryIndicator> get _secondaryIndicators => [
    if (_indicators.macd)
      MACDIndicator(
        indicatorStyle: const MACDStyle(
          upColor: _chinaRiseColor,
          dnColor: _chinaFallColor,
          macdWidth: 4.2,
        ),
      ),
    if (_indicators.kdj) KDJIndicator(),
    if (_indicators.rsi) RSIIndicator(),
  ];

  void _calculate() =>
      DataUtil.calculateAll(_data, _mainIndicators, _secondaryIndicators);

  void _refreshIndicators() {
    _calculate();
    if (mounted) setState(() {});
  }

  void _setPeriod(KlinePeriod period) {
    if (_period == period) return;
    setState(() {
      _period = period;
      _data = _entitiesFor(period);
      _calculate();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${_stockName ?? '股票'} $_stockCode${_futuresPeriod == null ? ' · 前复权' : ''}'),
      actions: [
        IconButton(
          tooltip: _favorite == true ? '移出自选' : '加入自选',
          icon: Icon(_favorite == true ? Icons.star : Icons.star_border),
          onPressed: _savingFavorite ? null : _toggleFavorite,
        ),
        PopupMenuButton<String>(
          tooltip: '指标菜单',
          onSelected: (value) {
            switch (value) {
              case 'volume':
                _indicators.setVolume(!_indicators.volume);
              case 'macd':
                _indicators.setMacd(!_indicators.macd);
              case 'kdj':
                _indicators.setKdj(!_indicators.kdj);
              case 'rsi':
                _indicators.setRsi(!_indicators.rsi);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'volume', child: Text('显示/隐藏成交量')),
            PopupMenuItem(value: 'macd', child: Text('添加/移除 MACD')),
            PopupMenuItem(value: 'kdj', child: Text('添加/移除 KDJ')),
            PopupMenuItem(value: 'rsi', child: Text('添加/移除 RSI')),
          ],
        ),
      ],
    ),
    body: Column(
      children: [
        if (_stockIndex >= 0 && widget.stockSequence.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              TextButton(
                onPressed: _stockIndex > 0 && !_savingFavorite
                    ? () => _switchStock(-1)
                    : null,
                child: const Text('上一只'),
              ),
              Text('${_stockIndex + 1} / ${widget.stockSequence.length}'),
              TextButton(
                onPressed: _stockIndex + 1 < widget.stockSequence.length &&
                        !_savingFavorite
                    ? () => _switchStock(1)
                    : null,
                child: const Text('下一只'),
              ),
            ],
          ),
        Material(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
              children: [
                const Text('周期'),
                const SizedBox(width: 12),
                if (_futuresPeriod != null)
                  for (final period in _futuresPeriods.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(period.value),
                        selected: _futuresPeriod == period.key,
                        onSelected: (_) => _setFuturesPeriod(period.key),
                      ),
                    )
                else for (final period in KlinePeriod.values) ...[
                  ChoiceChip(
                    key: ValueKey('period-${period.name}'),
                    label: Text('${period.label}K'),
                    selected: _period == period,
                    onSelected: (_) => _setPeriod(period),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
            ),
          ),
        ),
        IndicatorPanel(controller: _indicators),
        Expanded(
          child: _data.isEmpty ? _buildEmptyChart() : _buildChart(),
        ),
      ],
    ),
  );

  Widget _buildChart() => ColoredBox(
    key: ValueKey('kline-chart-${_futuresPeriod ?? _period.name}'),
    color: Colors.white,
    child: LayoutBuilder(
      builder: (context, constraints) {
        // Keep the first candle body inside the left edge.
        final defaultSpan =
            _priceChartStyle.pointWidth * _defaultVisibleCandles +
            _priceChartStyle.candleWidth / 2 +
            _rightChartPadding;
        return KChartWidget(
          _data,
          _priceChartStyle,
          _chinaKChartColors,
          initialScaleX: constraints.maxWidth / defaultSpan,
          xFrontPadding: _rightChartPadding,
          minScaleX: 0.12,
          maxScaleX: 3.0,
          isTrendLine: false,
          showNowPrice: false,
          mainIndicators: _mainIndicators,
          secondaryIndicators: _secondaryIndicators,
          volHidden: !_indicators.volume,
          mBaseHeight: 330,
          mSecondaryHeight: 90,
          isTapShowInfoDialog: true,
          detailBuilder: (entity) => Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '开 ${entity.open.toStringAsFixed(2)}  高 ${entity.high.toStringAsFixed(2)}  低 ${entity.low.toStringAsFixed(2)}  收 ${entity.close.toStringAsFixed(2)}',
            ),
          ),
        );
      },
    ),
  );

  Widget _buildEmptyChart() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_futuresPeriod != null
              ? (_loadFailed ? '期货 K 线加载失败' : '暂无期货 K 线')
              : (_loadFailed ? '前复权行情加载失败' : '暂无前复权行情')),
          TextButton(
            onPressed: () {
              setState(() {
                _loading = true;
                _loadFailed = false;
              });
              _loadAdjustedBars();
            },
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }

  List<KLineEntity> _entitiesFor(KlinePeriod period) =>
      _aggregate(_dailyBars, period)
          .map(
            (bar) => KLineEntity.fromCustom(
              open: bar.open,
              close: bar.close,
              high: bar.high,
              low: bar.low,
              vol: bar.volume,
              amount: bar.amount,
              time: bar.time.millisecondsSinceEpoch,
            ),
          )
          .toList();

  List<_Bar> _aggregate(List<_Bar> daily, KlinePeriod period) {
    if (period == KlinePeriod.daily) return daily;
    final result = <_Bar>[];
    for (final bar in daily) {
      final key = switch (period) {
        KlinePeriod.daily =>
          '${bar.time.year}-${bar.time.month}-${bar.time.day}',
        KlinePeriod.weekly =>
          '${bar.time.year}-${bar.time.subtract(Duration(days: bar.time.weekday - 1)).month}-${bar.time.subtract(Duration(days: bar.time.weekday - 1)).day}',
        KlinePeriod.monthly => '${bar.time.year}-${bar.time.month}',
        KlinePeriod.yearly => '${bar.time.year}',
      };
      final previous = result.isEmpty ? null : result.last;
      final previousKey = previous == null
          ? null
          : switch (period) {
              KlinePeriod.daily =>
                '${previous.time.year}-${previous.time.month}-${previous.time.day}',
              KlinePeriod.weekly =>
                '${previous.time.year}-${previous.time.subtract(Duration(days: previous.time.weekday - 1)).month}-${previous.time.subtract(Duration(days: previous.time.weekday - 1)).day}',
              KlinePeriod.monthly =>
                '${previous.time.year}-${previous.time.month}',
              KlinePeriod.yearly => '${previous.time.year}',
            };
      if (previous == null || key != previousKey) {
        result.add(bar);
      } else {
        result[result.length - 1] = _Bar(
          time: bar.time,
          open: previous.open,
          high: max(previous.high, bar.high),
          low: min(previous.low, bar.low),
          close: bar.close,
          volume: previous.volume + bar.volume,
          amount: previous.amount + bar.amount,
        );
      }
    }
    return result;
  }
}
