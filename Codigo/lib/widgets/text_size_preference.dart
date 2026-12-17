import 'package:flutter/material.dart';

import '../services/app_settings.dart';
import '../theme/mixgo_theme.dart';

class TextSizePreference extends StatelessWidget {
  const TextSizePreference({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String value;
  final ValueChanged<String> onChanged;

  static const _labels = <String, String>{
    'small': 'Pequeno',
    'medium': 'Médio',
    'large': 'Grande',
  };

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tamanho do texto',
            style: TextStyle(
              color: palette.text,
              fontSize: 7,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final option in AppSettings.textSizeOptions.keys)
                ChoiceChip(
                  label: Text(_labels[option]!),
                  selected: value == option,
                  onSelected: (_) => onChanged(option),
                  selectedColor: palette.green.withValues(alpha: 0.22),
                  backgroundColor: palette.surfaceAlt,
                  labelStyle: TextStyle(
                    color: value == option ? palette.green : palette.text,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(
                    color: value == option ? palette.green : palette.border,
                  ),
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
