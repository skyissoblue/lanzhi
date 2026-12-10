import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'kline_page.dart';

class EtfTrendPage extends StatefulWidget {
  const EtfTrendPage({super.key});

  @override
  State<EtfTrendPage> createState() => _EtfTrendPageState();
}

class _EtfTrendPageState extends State<EtfTrendPage> {
  final _api = ApiService();
  String? _day;
  late var _request = _api.getEtfTrend();

  void _load(String? day) => setState(() {
    _day = day;
    _request = _api.getEtfTrend(day);
  });

  Future<void> _pickDate(String current, List<String> dates) async {
    final available = dates.map(DateTime.parse).toSet();
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(current),
      firstDate: DateTime.parse(dates.first),
      lastDate: DateTime.parse(dates.last),
      selectableDayPredicate: available.contains,
    );
    if (mounted && date != null) _load(date.toIso8601String().split('T').first);
  }

  String _format(Object? value, int digits) =>
      value is num ? value.toStringAsFixed(digits) : '—';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('ETF 趋势筛选'),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).appBarTheme.foregroundColor,
          ),
          onPressed: () => _load(null),
          child: const Text('全部'),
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
              onPressed: () => _load(_day),
              child: const Text('ETF 筛选加载失败，重试'),
            ),
          );
        }
        final data = snapshot.data;
        final day = data?['date'] as String?;
        if (day == null) return const Center(child: Text('暂无 ETF 行情'));
        final dates = (data!['dates'] as List).cast<String>();
        final members = (data['members'] as List).cast<Map<String, dynamic>>();
        return Column(
          children: [
            ListTile(
              leading: const Icon(Icons.calendar_today_outlined),
              title: Text(_day == null ? '全部 · 最新 $day' : day),
              subtitle: Text('参评 ${data['eligible_count']} 只 · 入选 ${members.length} 只'),
              trailing: const Icon(Icons.expand_more),
              onTap: () => _pickDate(day, dates),
            ),
            Expanded(
              child: members.isEmpty
                  ? const Center(child: Text('当日没有符合条件的 ETF'))
                  : ListView.builder(
                      key: ValueKey(day),
                      itemCount: members.length,
                      itemBuilder: (context, index) {
                        final row = members[index];
                        final symbol = row['symbol'] as String;
                        final name = row['name'] as String;
                        return ListTile(
                          title: Text('$name  $symbol'),
                          subtitle: Text(
                            'RPS20 ${_format(row['rps20'], 2)} · '
                            'RPS60 ${_format(row['rps60'], 2)}\n'
                            '5周 ${_format(row['ma5w'], 4)} · '
                            '10周 ${_format(row['ma10w'], 4)} · '
                            '20周 ${_format(row['ma20w'], 4)}',
                          ),
                          isThreeLine: true,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => KlinePage(
                                stockCode: symbol.split('.').first,
                                stockName: name,
                                through: _day,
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
  );
}
