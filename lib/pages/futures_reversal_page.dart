import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'kline_page.dart';

class FuturesReversalPage extends StatefulWidget {
  const FuturesReversalPage({super.key});

  @override
  State<FuturesReversalPage> createState() => _FuturesReversalPageState();
}

class _FuturesReversalPageState extends State<FuturesReversalPage> {
  static const _periods = {
    '30m': '30 分钟', '60m': '60 分钟', '120m': '120 分钟', '1d': '日线', '1w': '周线',
  };
  final _api = ApiService();
  String _period = '1d';
  late Future<Map<String, dynamic>> _data = _api.getFuturesReversal(_period);

  void _select(String period) => setState(() {
    _period = period;
    _data = _api.getFuturesReversal(period);
  });

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('期货趋势反转'),
        bottom: const TabBar(isScrollable: true, tabs: [
          Tab(text: 'DIF 底背离'),
          Tab(text: 'DIF 顶背离'),
          Tab(text: '金叉底背离'),
          Tab(text: '死叉顶背离'),
        ]),
      ),
      body: Column(
        children: [
          DropdownButton<String>(
            value: _period,
            items: _periods.entries.map((p) => DropdownMenuItem(
              value: p.key,
              child: Text(p.value),
            )).toList(),
            onChanged: (value) {
              if (value != null) _select(value);
            },
          ),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final data = snapshot.data;
                if (data == null || data.isEmpty) {
                  return Center(child: TextButton(
                    onPressed: () => _select(_period),
                    child: const Text('本周期数据暂不可用，点击重试'),
                  ));
                }
                return Column(
                  children: [
                    Text("${data['updated_at'].toString().replaceFirst('T', ' ')} · ${data['eligible']} 个品种"),
                    Expanded(child: TabBarView(children: [
                      _rows(data['dif_bottom'] as List<dynamic>? ?? const [], reference: '金叉'),
                      _rows(data['dif_top'] as List<dynamic>? ?? const [], reference: '死叉'),
                      _rows(data['bottom'] as List<dynamic>),
                      _rows(data['top'] as List<dynamic>),
                    ])),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );

  Widget _rows(List<dynamic> rows, {String? reference}) {
    if (rows.isEmpty) return const Center(child: Text('暂无符合条件的信号'));
    return ListView.builder(
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final row = rows[index] as Map<String, dynamic>;
        String number(String key) => (row[key] as num).toStringAsFixed(3);
        String date(String key) => row[key].toString().replaceFirst('T', ' ');
        final priceDate = row['reference_price_date'];
        return ListTile(
          title: Text("${row['name']} · ${row['symbol']}"),
          subtitle: Text(
            "${reference != null && priceDate != null ? '参照$reference ${date('previous_cross')}\n前波极值 ${date('reference_price_date')}\n' : ''}"
            "${date('cross')}\n"
            "价格 ${number('previous_price')} → ${number('price')} · DIF ${number('previous_dif')} → ${number('dif')}",
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => KlinePage(
              stockCode: row['symbol'] as String,
              stockName: row['name'] as String,
              futuresPeriod: _period,
            ),
          )),
        );
      },
    );
  }
}
