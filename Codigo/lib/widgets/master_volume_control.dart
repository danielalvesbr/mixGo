import 'package:flutter/material.dart';

import '../theme/mixgo_theme.dart';

class MasterVolumeControl extends StatelessWidget {
  const MasterVolumeControl({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final percentage = (value * 100).round();
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 5, 9, 0),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(Icons.volume_up_rounded, color: palette.green, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'VOLUME MASTER',
                      style: TextStyle(
                        color: palette.secondaryText,
                        fontSize: 7,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$percentage%',
                      style: TextStyle(
                        color: palette.green,
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: value,
                  min: 0,
                  max: 1,
                  divisions: 100,
                  onChanged: onChanged,
                  semanticFormatterCallback: (volume) =>
                      'Volume master ${(volume * 100).round()}%',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
