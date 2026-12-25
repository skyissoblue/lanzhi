import 'package:flutter/material.dart';
import '../services/api_service.dart';
import 'kline_page.dart';

enum _Asset {
  stock('股票'),
  etf('ETF'),
  futures('期货');

  const _Asset(this.label);
  final String label;
}

class WatchlistPage extends StatefulWidget {
  const WatchlistPage({super.key});
  @override
  State<WatchlistPage> createState() => _WatchlistPageState();
}

class _WatchlistPageState extends State<WatchlistPage> {
  final api = ApiService();
  late Future<List<Map<String, dynamic>>> future;
  @override
  void initState() {
    super.initState();
    future = api.groupedWatchlist();
  }

  Future<void> reload() async {
    if (!mounted) return;
    setState(() => future = api.groupedWatchlist());
    try {
      await future;
    } catch (_) {
      // The FutureBuilder shows the error and lets the user retry.
    }
  }

  _Asset _asset(String code) {
    if (RegExp(r'\.(DCE|CZC|SHF|CFF|GFE|INE)$', caseSensitive: false).hasMatch(code)) {
      return _Asset.futures;
    }
    return code.startsWith('5') || code.startsWith('15') ? _Asset.etf : _Asset.stock;
  }

  Future<void> _remove(String code) async {
    try {
      await api.removeWatchlist(code);
      await reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('移出自选失败，请重试')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: _Asset.values.length,
    child: Column(
      children: [
        Material(
          color: Colors.white,
          child: TabBar(
            tabs: [
              for (final asset in _Asset.values) Tab(text: asset.label),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: TextButton(onPressed: reload, child: const Text('自选加载失败，点击重试')));
              }
              final groups = snapshot.data ?? [];
              return TabBarView(
                children: [for (final asset in _Asset.values) _groups(groups, asset)],
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _groups(List<Map<String, dynamic>> groups, _Asset asset) {
    final filtered = <Map<String, dynamic>>[];
    for (final group in groups) {
      final stocks = (group['stocks'] as List? ?? const [])
          .whereType<Map>()
          .where((stock) => _asset('${stock['code']}') == asset)
          .toList();
      if (stocks.isNotEmpty) {
        filtered.add({...group, 'stocks': stocks});
      }
    }
    if (filtered.isEmpty) {
      return Center(child: Text('还没有${asset.label}自选'));
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          for (final group in filtered)
            ExpansionTile(
              initiallyExpanded: true,
              title: Text(
                '来自：${group['combo_name']} · ${(group['stocks'] as List).length}',
              ),
              children: [
                for (final stock in group['stocks'] as List)
                  Dismissible(
                    key: ValueKey('${stock['code']}-$asset'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: Colors.red,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      child: const Icon(Icons.delete, color: Colors.white),
                    ),
                    confirmDismiss: (_) async {
                      await _remove('${stock['code']}');
                      return false;
                    },
                    child: ListTile(
                      title: Text('${stock['name'] ?? ''}'),
                      subtitle: Text('${stock['code']}'),
                      onTap: () {
                        final code = '${stock['code']}';
                        Navigator.push(context, MaterialPageRoute(
                          builder: (_) => KlinePage(
                            stockCode: asset == _Asset.futures ? code : code.split('.').first,
                            stockName: stock['name'] as String?,
                            futuresPeriod: asset == _Asset.futures ? '1d' : null,
                            stockSequence: [
                              for (final item in group['stocks'] as List)
                                (
                                  code: asset == _Asset.futures
                                      ? '${item['code']}'
                                      : '${item['code']}'.split('.').first,
                                  name: item['name'] as String?,
                                ),
                            ],
                          ),
                        )).then((_) => reload());
                      },
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _remove('${stock['code']}'),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
