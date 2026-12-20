import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'futures_reversal_page.dart';
import 'kline_page.dart';

class FuturesTrendPage extends StatefulWidget {
  const FuturesTrendPage({super.key});

  @override
  State<FuturesTrendPage> createState() => _FuturesTrendPageState();
}

class _FuturesTrendPageState extends State<FuturesTrendPage> {
  final _api = ApiService();
  late Future<Map<String, dynamic>> _data = _api.getFuturesTrend();

  void _refresh() => setState(() => _data = _api.getFuturesTrend());

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('期货趋势'),
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
        bottom: const TabBar(tabs: [Tab(text: '多头'), Tab(text: '空头')]),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => const FuturesReversalPage(),
              )),
              icon: const Icon(Icons.sync_alt),
              label: const Text('趋势反转 · MACD 背离'),
            ),
          ),
        ),
        Expanded(child: FutureBuilder<Map<String, dynamic>>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          if (data == null) {
            return Center(
              child: TextButton(onPressed: _refresh, child: const Text('期货数据暂不可用，点击重试')),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text("${data['date']} · ${data['eligible']}/${data['total']} 个品种参与筛选"),
              ),
              Expanded(
                child: TabBarView(
                  children: [_rows(data['long'] as List), _rows(data['short'] as List)],
                ),
              ),
            ],
          );
        },
        )),
      ]),
    ),
  );

  Widget _rows(List<dynamic> rows) {
    if (rows.isEmpty) return const Center(child: Text('当日暂无符合条件的品种'));
    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index] as Map<String, dynamic>;
        String average(String key) => (row[key] as num).toStringAsFixed(2);
        return ListTile(
          title: Text("${row['name']} · ${row['symbol']}"),
          subtitle: Text('5周 ${average('ma5')} · 10周 ${average('ma10')} · 20周 ${average('ma20')}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => KlinePage(
              stockCode: row['symbol'] as String,
              stockName: row['name'] as String,
              futuresPeriod: '1w',
            ),
          )),
        );
      },
    );
  }
}
