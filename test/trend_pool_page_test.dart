import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_stock_picker/pages/trend_pool_page.dart';
import 'package:voice_stock_picker/services/api_service.dart';

void main() {
  testWidgets('选择历史日期更新入选名单，全部恢复最新', (tester) async {
    const latest = '2026-12-09';
    const historical = '2026-12-07';
    final requests = <String?>[];
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final requested = options.queryParameters['day'] as String?;
          requests.add(requested);
          final date = requested ?? latest;
          handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'date': date,
                'history': [
                  {'trade_date': latest, 'eligible_count': 100},
                  {'trade_date': historical, 'eligible_count': 100},
                ],
                'members': [
                  {
                    'symbol': '300308.SZ',
                    'industry': date == latest ? '最新测试行业' : '历史测试行业',
                  },
                ],
              },
            ),
          );
        },
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: TrendPoolPage(apiService: ApiService(dio: dio))),
    );
    await tester.pumpAndSettle();
    expect(find.text('最新测试行业'), findsOneWidget);
    await tester.tap(find.text('最新 $latest'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('7', matchRichText: true));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('历史测试行业'), findsOneWidget);
    expect(find.text('最新测试行业'), findsNothing);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(find.text('最新测试行业'), findsOneWidget);
    expect(requests, [null, historical, null]);
  });
}
