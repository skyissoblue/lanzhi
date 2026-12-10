import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voice_stock_picker/pages/concept_rps_page.dart';
import 'package:voice_stock_picker/services/api_service.dart';

void main() {
  testWidgets('横向滚动只移动指标列，板块名称保持固定', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(Response(
          requestOptions: options,
          data: {
            'date': '2026-12-09',
            'dates': ['2026-12-09'],
            'rows': [
              {'code': '881314', 'name': '机器人', 'change': 2.0, 'rps5': 99.0},
            ],
          },
        )),
      ),
    );
    await tester.pumpWidget(MaterialApp(
      home: ConceptRpsPage(apiService: ApiService(dio: dio)),
    ));
    await tester.pumpAndSettle();
    final name = find.text('机器人');
    final score = find.text('RPS5');
    final nameBefore = tester.getTopLeft(name);
    final scoreBefore = tester.getTopLeft(score);
    await tester.drag(
      find.byKey(const ValueKey('concept-rps-numeric-scroll')),
      const Offset(-200, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(name), nameBefore);
    expect(tester.getTopLeft(score).dx, lessThan(scoreBefore.dx));
  });
}
