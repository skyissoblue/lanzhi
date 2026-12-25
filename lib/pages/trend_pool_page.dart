import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'kline_page.dart';
import 'trend_pool_sectors.dart';

class TrendPoolPage extends StatefulWidget {
  const TrendPoolPage({super.key, this.apiService});

  final ApiService? apiService;

  @override
  State<TrendPoolPage> createState() => _TrendPoolPageState();
}

class _TrendPoolPageState extends State<TrendPoolPage> {
  late final _api = widget.apiService ?? ApiService();
  late Future<Map<String, dynamic>> _request = _api.getTrendPool();
  int _filter = 0;
  bool _byConcept = false;
  Future<Map<String, List<String>>>? _memberships;
  String? _selectedDay;

  void _load([String? date]) {
    setState(() {
      _selectedDay = date;
      _filter = 0;
      _request = _api.getTrendPool(date);
    });
  }

  List<Map<String, dynamic>> _rows(Map<String, dynamic> data, String key) =>
      (data[key] as List? ?? const []).cast<Map<String, dynamic>>();

  Future<void> _pickDate(String day, List<Map<String, dynamic>> history) async {
    final dates = history
        .map((row) => DateTime.parse(row['trade_date'] as String))
        .toSet();
    final selected = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(day),
      firstDate: dates.last,
      lastDate: dates.first,
      selectableDayPredicate: dates.contains,
    );
    if (mounted && selected != null) {
      _load(selected.toIso8601String().split('T').first);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('趋势股票池'),
      actions: [
        IconButton(
          tooltip: '刷新最新交易日',
          onPressed: () => _load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<Map<String, List<String>>>(
      future: _memberships,
      builder: (context, concepts) => FutureBuilder<Map<String, dynamic>>(
        future: _request,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: () => _load(_selectedDay),
                child: const Text('股票池加载失败，重试'),
              ),
            );
          }
          final data = snapshot.data ?? const <String, dynamic>{};
          final history = _rows(data, 'history');
          if (history.isEmpty) return const Center(child: Text('暂无股票池记录'));
          final date = data['date'] as String;
          final current = _rows(data, 'members');
          final added = current.where((row) => row['is_new'] == true).toList();
          final exited = _rows(data, 'exited');
          final rows = [current, added, exited][_filter];
          final groups = <String, List<Map<String, dynamic>>>{};
          for (final row in rows) {
            final symbol = row['symbol'] as String;
            final code =
                RegExp(r'\d{6}').firstMatch(symbol)?.group(0) ?? symbol;
            final names = concepts.data?[code]?.toSet();
            final sectors = _byConcept
                ? (names == null || names.isEmpty ? {'未分类'} : names)
                : {trendPoolSector(symbol, row['industry'])};
            for (final sector in sectors) {
              (groups[sector] ??= []).add(row);
            }
          }
          final sectors = groups.entries.toList()
            ..sort((a, b) {
              if (a.key == '未分类') return 1;
              if (b.key == '未分类') return -1;
              final count = b.value.length.compareTo(a.value.length);
              return count == 0 ? a.key.compareTo(b.key) : count;
            });
          final stats = history.firstWhere((row) => row['trade_date'] == date);
          final eligible = stats['eligible_count'] as num;
          final rate = eligible > 0 ? current.length * 100 / eligible : 0;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today_outlined),
                      title: Text(_selectedDay == null ? '最新 $date' : date),
                      onTap: () => _pickDate(date, history),
                      trailing: TextButton(
                        onPressed: () => _load(),
                        child: const Text('全部'),
                      ),
                    ),
                    Text('参评 $eligible 只 · 入选率 ${rate.toStringAsFixed(2)}%'),
                    Text(
                      data['previous'] == null
                          ? '首个快照'
                          : '对比 ${data['previous']}，净增 ${added.length - exited.length} 只',
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (index, label) in [
                          '当日入选 ${current.length}',
                          '新进 ${added.length}',
                          '退出 ${exited.length}',
                        ].indexed)
                          ChoiceChip(
                            label: Text(label),
                            selected: _filter == index,
                            onSelected: (_) => setState(() => _filter = index),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_filter == 2 && exited.isNotEmpty)
                const Text('退出列表按所选交易日显示指标，缺失项以 — 标记'),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('行业板块')),
                  ButtonSegment(value: true, label: Text('概念板块')),
                ],
                selected: {_byConcept},
                onSelectionChanged: (values) => setState(() {
                  _byConcept = values.single;
                  if (_byConcept) _memberships ??= _api.getConceptMemberships();
                }),
              ),
              if (_byConcept && concepts.hasData)
                const Text('按入选数排序 · 一只股票可属于多个概念 · 使用最新概念归属'),
              Expanded(
                child: _byConcept && concepts.hasError
                    ? Center(
                        child: TextButton(
                          onPressed: () => setState(() {
                            _memberships = _api.getConceptMemberships();
                          }),
                          child: const Text('概念板块加载失败，重试'),
                        ),
                      )
                    : _byConcept && !concepts.hasData
                    ? const Center(child: CircularProgressIndicator())
                    : rows.isEmpty
                    ? const Center(child: Text('暂无标的'))
                    : ListView.builder(
                        key: ValueKey('$date-$_filter'),
                        itemCount: sectors.length,
                        itemBuilder: (context, index) {
                          final sector = sectors[index];
                          return ListTile(
                            title: Text(sector.key),
                            trailing: Text('${sector.value.length} 只 ›'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => _SectorStocksPage(
                                  sector: sector.key,
                                  date: date,
                                  through: _selectedDay,
                                  rows: sector.value,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _SectorStocksPage extends StatelessWidget {
  const _SectorStocksPage({
    required this.sector,
    required this.date,
    required this.rows,
    this.through,
  });

  final String sector;
  final String date;
  final List<Map<String, dynamic>> rows;
  final String? through;

  String _number(Object? value) =>
      value is num ? value.toStringAsFixed(2) : '—';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('$sector · ${rows.length} 只')),
    body: ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index];
        final symbol = row['symbol'] as String;
        final name = row['name'] as String;
        return ListTile(
          title: Text('$name  $symbol'),
          subtitle: Text(
            'RPS20 ${_number(row['rps20'])} · RPS60 ${_number(row['rps60'])}\n'
            '5周 ${_number(row['ma5w'])} · '
            '10周 ${_number(row['ma10w'])} · 20周 ${_number(row['ma20w'])}'
            '${row.containsKey('ma60w') ? '\n60周 ${_number(row['ma60w'])} · 120周 ${_number(row['ma120w'])} · 200周 ${_number(row['ma200w'])}' : ''}'
            '${row['trade_date'] != date ? ' · ${row['trade_date']}' : ''}',
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => KlinePage(
                stockCode: symbol.split('.').first,
                stockName: name,
                through: through,
                stockSequence: [
                  for (final item in rows)
                    (
                      code: (item['symbol'] as String).split('.').first,
                      name: item['name'] as String?,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
