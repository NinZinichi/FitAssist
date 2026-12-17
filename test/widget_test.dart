import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fitassist/core/router/app_router.dart';
import 'package:fitassist/core/supabase/supabase_setup.dart';
import 'package:fitassist/core/theme/app_colors.dart';
import 'package:fitassist/core/theme/app_theme.dart';
import 'package:fitassist/core/widgets/gradient_button.dart';
import 'package:fitassist/core/widgets/start_screen.dart';
import 'package:fitassist/main.dart';

/// Builds the app without a real server: the server check answer is faked.
Widget appWith({required bool isWeb, required ServerCheck answer}) {
  return ProviderScope(
    overrides: [serverCheckProvider.overrideWith((ref) async => answer)],
    child: FitAssistApp(router: buildRouter(isWeb: isWeb)),
  );
}

void main() {
  testWidgets('Android opens the FitAssist start screen', (tester) async {
    await tester.pumpWidget(
      appWith(isWeb: false, answer: ServerCheck.connectedAndProtected),
    );
    await tester.pumpAndSettle();

    expect(find.text('FitAssist'), findsOneWidget);
    expect(find.text('FitAssist Admin'), findsNothing);
    expect(find.text('Server: connected, data protected'), findsOneWidget);
  });

  testWidgets('A missing security rule shows as an error', (tester) async {
    await tester.pumpWidget(
      appWith(isWeb: false, answer: ServerCheck.dataNotProtected),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Server: connected, but data is NOT protected'),
      findsOneWidget,
    );
  });

  testWidgets('Web opens the admin start screen', (tester) async {
    await tester.pumpWidget(
      appWith(isWeb: true, answer: ServerCheck.connectedAndProtected),
    );
    await tester.pumpAndSettle();

    expect(find.text('FitAssist Admin'), findsOneWidget);
    expect(find.text('Coming in Step 3'), findsOneWidget);
  });

  testWidgets('Without env/dev.json the app explains what to do', (
    tester,
  ) async {
    await tester.pumpWidget(const MissingConfigApp());

    expect(find.textContaining('Missing app settings'), findsOneWidget);
  });

  test('Theme uses the mockup Aurora colors and the Inter font', () {
    final theme = AppTheme.dark();

    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.primary, const Color(0xFFB4E7DA)); // mint
    expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(theme.colorScheme.surface, AppColors.card);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Inter');
    expect(AppColors.buttonGradient.colors, const [
      Color(0xFF2F2464), // violet
      Color(0xFF5B92B8), // steel blue
      Color(0xFFB4E7DA), // mint
    ]);
  });

  testWidgets('Main button shows its label and can be turned off', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Column(
            children: [
              GradientButton(label: 'Continue', onPressed: () => taps++),
              const GradientButton(label: 'Off', onPressed: null),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Continue'));
    await tester.tap(find.text('Off'));
    expect(taps, 1);
  });
}
