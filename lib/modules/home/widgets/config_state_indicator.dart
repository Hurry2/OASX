import 'package:flutter/material.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';

/// Displays script runtime state with high contrast and distinct shapes
/// (solid bright green for running vs hollow grey ring for stopped).
class ConfigStateIndicator extends StatelessWidget {
  const ConfigStateIndicator({
    super.key,
    required this.state,
    this.size = 18,
  });

  final HomeScriptStateFilter state;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = _paletteFor(state, context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.color.withValues(alpha: palette.bgAlpha),
        shape: BoxShape.circle,
      ),
      child: SizedBox(
        width: size + 12,
        height: size + 12,
        child: Icon(
          palette.icon,
          size: size,
          color: palette.color,
        ),
      ),
    );
  }

  _StatePalette _paletteFor(
    HomeScriptStateFilter value,
    BuildContext context,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return switch (value) {
      HomeScriptStateFilter.running => const _StatePalette(
          color: Color(0xFF00C853),
          icon: Icons.circle,
          bgAlpha: 0.18,
        ),
      HomeScriptStateFilter.abnormal => _StatePalette(
          color: Colors.orange.shade700,
          icon: Icons.circle,
          bgAlpha: 0.16,
        ),
      HomeScriptStateFilter.stopped => _StatePalette(
          color: Colors.grey.shade600,
          icon: Icons.radio_button_unchecked_rounded,
          bgAlpha: 0.08,
        ),
      HomeScriptStateFilter.offline => const _StatePalette(
          color: Colors.blue,
          icon: Icons.browser_updated_rounded,
          bgAlpha: 0.12,
        ),
      HomeScriptStateFilter.all => _StatePalette(
          color: scheme.outline,
          icon: Icons.radio_button_unchecked_rounded,
          bgAlpha: 0.08,
        ),
    };
  }
}

class _StatePalette {
  const _StatePalette({
    required this.color,
    required this.icon,
    required this.bgAlpha,
  });

  final Color color;
  final IconData icon;
  final double bgAlpha;
}
