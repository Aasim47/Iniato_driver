import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/theme.dart';

/// Iniato Driver branded button with gradient, haptic, and scale animation.
class IniatoButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final bool outlined;
  final Color? color;
  final double? width;

  const IniatoButton({
    super.key,
    required this.label,
    this.onPressed,
    this.isLoading = false,
    this.icon,
    this.outlined = false,
    this.color,
    this.width,
  });

  @override
  State<IniatoButton> createState() => _IniatoButtonState();
}

class _IniatoButtonState extends State<IniatoButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
      reverseDuration: const Duration(milliseconds: 200),
    );
    _scale = Tween(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _down(_) {
    if (widget.onPressed == null || widget.isLoading) return;
    _ctrl.forward();
    HapticFeedback.lightImpact();
  }

  void _up(_) {
    _ctrl.reverse();
    if (!widget.isLoading) widget.onPressed?.call();
  }

  void _cancel() => _ctrl.reverse();

  @override
  Widget build(BuildContext context) {
    if (widget.outlined) return _outlined();
    final bg = widget.color ?? DriverTheme.accent;
    final disabled = widget.onPressed == null || widget.isLoading;

    return GestureDetector(
      onTapDown: disabled ? null : _down,
      onTapUp: disabled ? null : _up,
      onTapCancel: _cancel,
      child: ScaleTransition(
        scale: _scale,
        child: AnimatedOpacity(
          opacity: disabled && !widget.isLoading ? 0.5 : 1.0,
          duration: const Duration(milliseconds: 200),
          child: Container(
            width: widget.width ?? double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(DriverTheme.radiusMd),
              gradient: LinearGradient(
                colors: [bg, Color.lerp(bg, Colors.black, 0.2)!],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: disabled
                  ? []
                  : [
                      BoxShadow(
                        color: bg.withValues(alpha: 0.38),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.isLoading)
                  const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white70, strokeWidth: 2.5),
                  )
                else ...[
                  if (widget.icon != null) ...[
                    Icon(widget.icon, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                  ],
                  Text(widget.label,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _outlined() {
    final c = widget.color ?? DriverTheme.accent;
    return OutlinedButton.icon(
      onPressed: widget.isLoading ? null : widget.onPressed,
      icon: widget.icon != null
          ? Icon(widget.icon, size: 18, color: c)
          : const SizedBox.shrink(),
      label: widget.isLoading
          ? SizedBox(
              height: 18,
              width: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: c))
          : Text(widget.label),
      style: OutlinedButton.styleFrom(
        foregroundColor: c,
        side: BorderSide(color: c, width: 1.5),
        minimumSize: Size(widget.width ?? double.infinity, 52),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DriverTheme.radiusMd)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
  }
}
