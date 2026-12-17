import 'package:flutter/material.dart';

import '../theme/mixgo_theme.dart';

enum MixGoNavItem { controller, library, assistant }

class MixGoBottomNav extends StatelessWidget {
  const MixGoBottomNav({
    super.key,
    required this.selected,
    this.onController,
    this.onLibrary,
    this.onAssistant,
    this.disabled = const {},
    this.selectedColor,
  });

  final MixGoNavItem selected;
  final VoidCallback? onController;
  final VoidCallback? onLibrary;
  final VoidCallback? onAssistant;
  final Set<MixGoNavItem> disabled;
  final Color? selectedColor;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final activeColor = selectedColor ?? palette.green;
    return Container(
      height: 55,
      decoration: BoxDecoration(
        color: palette.navigation,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Expanded(
            child: _NavItem(
              icon: Icons.tune_rounded,
              label: 'Controlador',
              selected: selected == MixGoNavItem.controller,
              selectedColor: activeColor,
              disabled: disabled.contains(MixGoNavItem.controller),
              onPressed: onController,
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.folder_open_outlined,
              label: 'Biblioteca',
              selected: selected == MixGoNavItem.library,
              selectedColor: activeColor,
              disabled: disabled.contains(MixGoNavItem.library),
              onPressed: onLibrary,
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.auto_awesome_outlined,
              label: 'Assistente',
              selected: selected == MixGoNavItem.assistant,
              selectedColor: activeColor,
              disabled: disabled.contains(MixGoNavItem.assistant),
              onPressed: onAssistant,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.disabled,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color selectedColor;
  final bool disabled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = MixGoPalette.of(context);
    final color = selected
        ? selectedColor
        : disabled
        ? palette.faintText
        : palette.mutedText;
    return InkWell(
      onTap: disabled ? null : onPressed,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: double.infinity, //largura flexivel
        height: 55,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 17),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 6,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
