import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// The round button by the message box: tap it, or hold it (record a voice
/// note, schedule a message). It has no tooltip on purpose: a tooltip also
/// answers to holding, and took the hold away from the button.
class HoldButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool big; // grown under the finger while recording
  final VoidCallback onTap;
  final VoidCallback? onHold;
  final ValueChanged<Offset>? onMove; // from where the hold began
  final VoidCallback? onRelease; // the finger is up, or was taken away
  const HoldButton({super.key, required this.icon, required this.label, required this.onTap, this.onHold, this.onMove, this.onRelease, this.big = false});

  @override
  Widget build(BuildContext context) => Listener(
        onPointerUp: (_) => onRelease?.call(),
        onPointerCancel: (_) => onRelease?.call(),
        child: RawGestureDetector(
          gestures: {
            LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 250)),
              (r) => r
                ..onLongPressStart = (onHold == null ? null : (_) => onHold!())
                ..onLongPressMoveUpdate = (d) => onMove?.call(d.offsetFromOrigin),
            ),
          },
          child: AnimatedScale(
            scale: big ? 1.35 : 1,
            duration: const Duration(milliseconds: 150),
            child: SizedBox(
              width: 50,
              height: 50,
              child: Semantics(
                label: label,
                child: FloatingActionButton(
                  heroTag: null,
                  elevation: 0,
                  onPressed: onTap,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                    child: Icon(icon, key: ValueKey(icon)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
