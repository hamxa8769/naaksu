import 'package:material_ui/material_ui.dart';

/// On a wide screen (a computer), chats open in the right-hand pane instead
/// of covering the list, as in WhatsApp Desktop.
class ChatPaneScope extends InheritedNotifier<ValueNotifier<String?>> {
  const ChatPaneScope({super.key, required ValueNotifier<String?> current, required super.child}) : super(notifier: current);

  static ValueNotifier<String?>? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ChatPaneScope>()?.notifier;

  /// Same, without rebuilding when the open chat changes.
  static ValueNotifier<String?>? read(BuildContext context) => context.getInheritedWidgetOfExactType<ChatPaneScope>()?.notifier;
}
