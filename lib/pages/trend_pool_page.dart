import 'package:flutter/material.dart';

import '../services/api_service.dart';

class TrendPoolPage extends StatefulWidget {
  const TrendPoolPage({super.key});

  @override
  State<TrendPoolPage> createState() => _TrendPoolPageState();
}

class _TrendPoolPageState extends State<TrendPoolPage> {
  final _api = ApiService();
  late Future<Map<String, dynamic>> _request = _api.getTrendPool();
  int _filter = 0;

  void _load([String? date]) {
    setState(() => _request = _api.getTrendPool(date));
  }

  List<Map<String, dynamic>> _rows(Map<String, dynamic> data, String key) =>
      (data[key] as List? ?? const []).cast<Map<String, dynamic>>();

  String _number(dynamic value) =>
      value is num ? value.toStringAsFixed(2) : '—';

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
    body: FutureBuilder<Map<String, dynamic>>(
      future: _request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: OutlinedButton(
              onPressed: () => _load(),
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
                  DropdownButton<String>(
                    isExpanded: true,
                    value: date,
                    items: history.map((row) {
                      final day = row['trade_date'] as String;
                      return DropdownMenuItem(
                        value: day,
                        child: Text('$day · ${row['matched_count']} 只'),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) _load(value);
                    },
                  ),
                  Text('参评 $eligible 只 · 入选率 ${rate.toStringAsFixed(2)}%'),
                  Text(data['previous'] == null
                      ? '首个快照'
                      : '对比 ${data['previous']}，净增 ${added.length - exited.length} 只'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (index, label) in [
                        '全部 ${current.length}',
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
              const Text('退出列表显示上一交易日入选时的指标'),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('暂无标的'))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        return ListTile(
                          title: Text('${row['name']}  ${row['symbol']}'),
                          subtitle: Text(
                            'RPS60 ${_number(row['rps60'])} · '
                            '120 ${_number(row['rps120'])} · '
                            '200 ${_number(row['rps200'])}\n'
                            '收盘 ${_number(row['close_price'])} · '
                            '5周 ${_number(row['ma5w'])} · '
                            '10周 ${_number(row['ma10w'])}',
                          ),
                          isThreeLine: true,
                          trailing: row['is_new'] == true ? const Text('新进') : null,
                        );
                      },
                    ),
            ),
          ],
        );
      },
    ),
  );
}
