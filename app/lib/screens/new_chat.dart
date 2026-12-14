import 'package:material_ui/material_ui.dart';

import '../data/api.dart';
import '../data/session.dart';
import '../theme.dart';

/// Start a chat by phone number. Pops with the other user's id.
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  final _phone = TextEditingController(); // phone number or email
  bool _busy = false;
  String? _error;

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await Services.of(context).sync.startChatWithPhone(_phone.text);
      if (mounted) Navigator.of(context).pop(id);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e, st) {
      debugPrint('new chat failed: $e\n$st');
      setState(() => _error = 'Kuch ghalat ho gaya: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New chat')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Jis se baat karni hai us ka number ya email likhein. Woh bhi Naaksu par hona chahiye.',
            style: TextStyle(color: Theme.of(context).hintColor)),
        const SizedBox(height: 16),
        TextField(
          controller: _phone,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            hintText: '+92 300 1234567  ya  naam@example.com',
            prefixIcon: Icon(Icons.person_search_rounded),
          ),
          onSubmitted: (_) => _start(),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const SizedBox(height: 20),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Brand.crimson,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: _busy ? null : _start,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.chat_rounded),
            label: const Text('Chat shuru karein'),
          ),
        ),
      ]),
    );
  }
}
