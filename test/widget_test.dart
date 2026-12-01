import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:orderflow/main.dart';
import 'package:orderflow/config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});

    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseAnonKey,
    );
  });

  testWidgets('OrderFlow app launches successfully',
      (WidgetTester tester) async {
    await tester.pumpWidget(const OrderFlowApp());

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
