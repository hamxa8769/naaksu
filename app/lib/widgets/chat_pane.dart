import 'package:material_ui/material_ui.dart';

/// On a wide screen (a computer), chats open in the right-hand pane instead
/// of covering the list, as in WhatsApp Desktop.
class ChatPaneScope extends InheritedNotifier<ValueNotifier<String?>> {
  final bool alone; // the window is too small for both: list or chat, not side by side
  const ChatPaneScope({super.key, required ValueNotifier<String?> current, this.alone = false, required super.child}) : super(notifier: current);

  static ValueNotifier<String?>? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ChatPaneScope>()?.notifier;

  static bool isAlone(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ChatPaneScope>()?.alone ?? false;

  @override
  bool updateShouldNotify(ChatPaneScope oldWidget) => alone != oldWidget.alone || super.updateShouldNotify(oldWidget);

  /// Same, without rebuilding when the open chat changes.
  static ValueNotifier<String?>? read(BuildContext context) => context.getInheritedWidgetOfExactType<ChatPaneScope>()?.notifier;
}
