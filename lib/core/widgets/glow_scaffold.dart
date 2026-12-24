import 'package:material_ui/material_ui.dart';

import 'glow_background.dart';

/// The frame of every phone screen: a Scaffold on the blue glow
/// (Allen, 2026-12-24). The Web Admin does not use it and stays black.
class GlowScaffold extends StatelessWidget {
  const GlowScaffold({
    super.key,
    required this.body,
    this.cardOutlines = false,
  });

  final Widget body;

  /// True on the five main tabs only: a thin outline around the cards.
  final bool cardOutlines;

  @override
  Widget build(BuildContext context) => GlowBackground(
    cardOutlines: cardOutlines,
    child: Scaffold(backgroundColor: Colors.transparent, body: body),
  );
}
