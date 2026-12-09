import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// Dark backdrop with a red glow and faint knotwork lines.
class GameBackground extends StatelessWidget {
  final Widget child;
  const GameBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -1.1),
              radius: 1.4,
              colors: [Color(0xFF3A0508), RK.black],
              stops: [0, 0.75],
            ),
          ),
        ),
        CustomPaint(painter: _PatternPainter()),
        child,
      ],
    );
  }
}

class _PatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x0DFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const step = 64.0;
    for (var x = -step; x < size.width + step; x += step) {
      for (var y = -step; y < size.height + step; y += step) {
        final path = Path()
          ..moveTo(x, y + step / 2)
          ..lineTo(x + step / 2, y)
          ..lineTo(x + step, y + step / 2)
          ..lineTo(x + step / 2, y + step)
          ..close();
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A framed panel with red corner brackets, like a game UI window.
class GamePanel extends StatelessWidget {
  final Widget child;
  final String? title;
  final Widget? trailing;
  final EdgeInsets padding;
  final bool highlight;
  const GamePanel({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.padding = const EdgeInsets.all(14),
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [RK.panelHigh, RK.panel],
        ),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: highlight ? RK.red : RK.line, width: highlight ? 1.5 : 1),
        boxShadow: [
          if (highlight) const BoxShadow(color: RK.redGlow, blurRadius: 18, spreadRadius: 1),
          const BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: CustomPaint(
        painter: _CornerPainter(),
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null) ...[
                Row(
                  children: [
                    Container(width: 4, height: 18, color: RK.red),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(title!.toUpperCase(),
                          style: theme.textTheme.titleMedium?.copyWith(letterSpacing: 1.6)),
                    ),
                    if (trailing != null) trailing!,
                  ],
                ),
                const SizedBox(height: 10),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _CornerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = RK.red
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const l = 14.0;
    canvas.drawPath(Path()..moveTo(0, l)..lineTo(0, 0)..lineTo(l, 0), p);
    canvas.drawPath(Path()..moveTo(size.width - l, 0)..lineTo(size.width, 0)..lineTo(size.width, l), p);
    canvas.drawPath(Path()..moveTo(0, size.height - l)..lineTo(0, size.height)..lineTo(l, size.height), p);
    canvas.drawPath(
        Path()
          ..moveTo(size.width - l, size.height)
          ..lineTo(size.width, size.height)
          ..lineTo(size.width, size.height - l),
        p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A shield-shaped badge for a big number (AC, HP, level...).
class StatBadge extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool accent;
  const StatBadge({super.key, required this.label, required this.value, this.onTap, this.accent = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 86,
        height: 96,
        child: CustomPaint(
          painter: _ShieldPainter(accent),
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              children: [
                Text(value,
                    style: theme.textTheme.headlineSmall?.copyWith(color: RK.white, height: 1.1)),
                const SizedBox(height: 2),
                Text(label.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(fontFamily: titleFont, color: RK.grey, letterSpacing: 1)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShieldPainter extends CustomPainter {
  final bool accent;
  _ShieldPainter(this.accent);
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(4, 4)
      ..lineTo(s.width - 4, 4)
      ..lineTo(s.width - 4, s.height * 0.55)
      ..quadraticBezierTo(s.width - 6, s.height * 0.85, s.width / 2, s.height - 3)
      ..quadraticBezierTo(6, s.height * 0.85, 4, s.height * 0.55)
      ..close();
    canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: accent ? [RK.redDark, const Color(0xFF3A0508)] : [RK.panelHigh, RK.coal],
          ).createShader(Offset.zero & s));
    canvas.drawPath(
        path,
        Paint()
          ..color = accent ? RK.red : RK.line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(covariant _ShieldPainter old) => old.accent != accent;
}

/// Filled/empty pips for limited uses.
class Pips extends StatelessWidget {
  final int left;
  final int max;
  const Pips({super.key, required this.left, required this.max});

  @override
  Widget build(BuildContext context) {
    if (max > 12) {
      return Text('$left / $max', style: const TextStyle(fontWeight: FontWeight.bold));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < max; i++)
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(right: 4),
            transform: Matrix4.rotationZ(pi / 4),
            transformAlignment: Alignment.center,
            decoration: BoxDecoration(
              color: i < left ? RK.red : Colors.transparent,
              border: Border.all(color: i < left ? RK.red : RK.grey),
            ),
          ),
      ],
    );
  }
}

/// A health bar in red with the numbers on top.
class HealthBar extends StatelessWidget {
  final int current;
  final int max;
  final int temp;
  const HealthBar({super.key, required this.current, required this.max, this.temp = 0});

  @override
  Widget build(BuildContext context) {
    final frac = max <= 0 ? 0.0 : (current / max).clamp(0.0, 1.0);
    return Container(
      height: 26,
      decoration: BoxDecoration(
        color: RK.coal,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: RK.line),
      ),
      child: Stack(
        children: [
          FractionallySizedBox(
            widthFactor: frac,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: const LinearGradient(colors: [RK.redDark, RK.red]),
              ),
            ),
          ),
          Center(
            child: Text(
              temp > 0 ? '$current / $max  (+$temp)' : '$current / $max',
              style: const TextStyle(fontFamily: titleFont, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Big menu button for the start screen.
class MenuButton extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const MenuButton(
      {super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  State<MenuButton> createState() => _MenuButtonState();
}

class _MenuButtonState extends State<MenuButton> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 300,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: hover ? [RK.redDark, const Color(0xFF2A0306)] : [RK.panelHigh, RK.panel],
            ),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: hover ? RK.red : RK.line, width: 1.5),
            boxShadow: [
              if (hover) const BoxShadow(color: RK.redGlow, blurRadius: 24, spreadRadius: 2),
            ],
          ),
          child: Column(
            children: [
              Icon(widget.icon, size: 52, color: hover ? RK.white : RK.red),
              const SizedBox(height: 12),
              Text(widget.title.toUpperCase(),
                  style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 2)),
              const SizedBox(height: 8),
              Text(widget.subtitle,
                  textAlign: TextAlign.center, style: const TextStyle(color: RK.grey)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Scaffold with the game background behind everything.
class GameScaffold extends StatelessWidget {
  final String? title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final PreferredSizeWidget? bottom;
  const GameScaffold(
      {super.key, this.title, required this.body, this.actions, this.floatingActionButton, this.bottom});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: title == null
          ? null
          : AppBar(title: Text(title!.toUpperCase()), actions: actions, bottom: bottom),
      floatingActionButton: floatingActionButton,
      body: GameBackground(child: body),
    );
  }
}
