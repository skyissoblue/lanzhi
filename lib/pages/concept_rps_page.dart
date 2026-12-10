import 'package:flutter/material.dart';

import '../services/api_service.dart';

class ConceptRpsPage extends StatefulWidget {
  const ConceptRpsPage({super.key});

  @override
  State<ConceptRpsPage> createState() => _ConceptRpsPageState();
}

class _ConceptRpsPageState extends State<ConceptRpsPage> {
  static const _scores = ['rps5', 'rps10', 'rps20', 'rps50'];
  final _api = ApiService();
  String? _day;
  late var _request = _api.getConceptRps();
  int _sort = 0;
  int _shown = 50;
  bool _ascending = false;

  void _load(String? day) => setState(() {
    _day = day;
    _shown = 50;
    _request = _api.getConceptRps(day);
  });

  Future<void> _pickDate(String current, List<String> dates) async {
    final days = dates.map(DateTime.parse).toSet();
    final choice = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(current),
      firstDate: days.first,
      lastDate: days.last,
      selectableDayPredicate: days.contains,
    );
    if (mounted && choice != null) {
      _load(choice.toIso8601String().split('T').first);
    }
  }

  int _compare(Map<String, dynamic> a, Map<String, dynamic> b) {
    final key = _scores[_sort];
    final left = a[key] as num?;
    final right = b[key] as num?;
    if (left == null && right != null) return 1;
    if (left != null && right == null) return -1;
    if (left != null && right != null) {
      final comparison = _ascending ? left.compareTo(right) : right.compareTo(left);
      if (comparison != 0) return comparison;
    }
    return (a['code'] as String).compareTo(b['code'] as String);
  }

  String _number(Object? value, {String suffix = ''}) =>
      value is num ? '${value.toStringAsFixed(2)}$suffix' : '—';

  String _amount(Object? value) =>
      value is num ? _number(value / 100000000, suffix: ' 亿') : '—';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('概念 RPS')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: OutlinedButton(
              onPressed: () => _load(_day),
              child: const Text('加载失败，重试'),
            ),
          );
        }
        final data = snapshot.data;
        final day = data?['date'] as String?;
        if (data == null || day == null) {
          return const Center(child: Text('暂无通达信概念指数行情'));
        }
        final rows = (data['rows'] as List)
            .cast<Map<String, dynamic>>()
            .toList()
          ..sort(_compare);
        final dates = (data['dates'] as List).cast<String>();
        return Column(
          children: [
            ListTile(
              leading: const Icon(Icons.calendar_today_outlined),
              title: Text(day),
              subtitle: Text('通达信概念指数 · ${rows.length} 个'),
              onTap: () => _pickDate(day, dates),
              trailing: TextButton(onPressed: () => _load(null), child: const Text('最新')),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey(day),
                child: Column(
                  children: [
                  SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 18,
                    horizontalMargin: 12,
                    sortColumnIndex: _sort + 3,
                    sortAscending: _ascending,
                    columns: [
                      const DataColumn(label: Text('概念板块')),
                      const DataColumn(label: Text('涨跌幅'), numeric: true),
                      const DataColumn(label: Text('成交额'), numeric: true),
                      for (final (index, key) in _scores.indexed)
                        DataColumn(
                          label: Text(key.toUpperCase()),
                          numeric: true,
                          onSort: (_, ascending) => setState(() {
                            _ascending = _sort == index ? ascending : false;
                            _sort = index;
                            _shown = 50;
                          }),
                        ),
                    ],
                    rows: [
                      for (final row in rows.take(_shown))
                        DataRow(
                          key: ValueKey(row['code']),
                          cells: [
                            DataCell(Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(row['name'] as String),
                                Text(row['code'] as String, style: Theme.of(context).textTheme.bodySmall),
                              ],
                            )),
                            DataCell(Text(
                              _number(row['change'], suffix: '%'),
                              style: TextStyle(
                                color: switch (row['change']) {
                                  final num value when value > 0 => Colors.red.shade700,
                                  final num value when value < 0 => Colors.green.shade800,
                                  _ => null,
                                },
                              ),
                            )),
                            DataCell(Text(_amount(row['amount']))),
                            for (final key in _scores)
                              DataCell(Text(_number(row[key]))),
                          ],
                        ),
                    ],
                  ),
                ),
                  if (_shown < rows.length)
                    TextButton(
                      onPressed: () => setState(() => _shown += 50),
                      child: const Text('显示更多'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
