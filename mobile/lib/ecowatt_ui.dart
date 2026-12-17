import 'package:flutter/material.dart';

const ecoGreen = Color(0xFF167D57);
const ecoInk = Color(0xFF182F25);
const ecoMuted = Color(0xFF536D61);
const ecoMint = Color(0xFFE0F3E9);
const ecoLine = Color(0xFFD1E5DA);
const ecoBlue = Color(0xFF2864A0);

const regionLabels = {
  'north': 'Miền Bắc',
  'central': 'Miền Trung',
  'south': 'Miền Nam',
};

class EcoPanel extends StatelessWidget {
  const EcoPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.tint = Colors.white,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color tint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: ecoInk.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: tint,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: ecoLine),
        ),
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

class EcoBadge extends StatelessWidget {
  const EcoBadge(
    this.label, {
    super.key,
    this.tint = ecoMint,
    this.foreground = ecoGreen,
  });
  final String label;
  final Color tint;
  final Color foreground;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: tint,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class EcoIcon extends StatelessWidget {
  const EcoIcon(this.icon, {super.key, this.color = ecoGreen, this.size = 36});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color == ecoGreen ? ecoMint : color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Icon(icon, color: color, size: size * .52),
  );
}

class EcoSectionLabel extends StatelessWidget {
  const EcoSectionLabel(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 5, bottom: 7),
    child: Text(
      label,
      style: const TextStyle(
        color: ecoMuted,
        fontWeight: FontWeight.w700,
        fontSize: 11,
        letterSpacing: .4,
      ),
    ),
  );
}
