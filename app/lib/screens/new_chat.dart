import 'package:material_ui/material_ui.dart';

import '../widgets/wide_frame.dart';

import '../data/api.dart';
import '../data/session.dart';
import '../theme.dart';
import '../l10n.dart';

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
      // A group invite link: ask its admin to add me.
      if (_phone.text.contains('/join#')) {
        final name = await Services.of(context).sync.joinByLink(_phone.text);
        if (name == null) {
          setState(() => _error = tr('Ye link sahi nahi', 'This link is not valid'));
          return;
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('"$name" mein shamil hone ki darkhwast bhej di. Admin ka phone online hote hi aap add ho jayenge.',
                'Asked to join "$name". You are added as soon as the admin\'s phone is online.'))));
        Navigator.of(context).pop();
        return;
      }
      final id = await Services.of(context).sync.startChatWithPhone(_phone.text);
      if (mounted) Navigator.of(context).pop(id);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e, st) {
      debugPrint('new chat failed: $e\n$st');
      setState(() => _error = tr('Kuch ghalat ho gaya: $e', 'Something went wrong: $e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return WideFrame(child: Scaffold(
      appBar: AppBar(title: Text(tr('Nayi chat', 'New chat'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(tr('Jis se baat karni hai us ka number ya email likhein. Woh bhi Naaksu par hona chahiye. Group ka invite link bhi yahan paste kar sakte hain.', 'Enter the number or email of the person you want to talk to. They need to be on Naaksu too. You can also paste a group invite link here.'),
            style: TextStyle(color: Theme.of(context).hintColor)),
        const SizedBox(height: 16),
        TextField(
          controller: _phone,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            hintText: tr('+92 300 1234567  ya  naam@example.com', '+92 300 1234567  or  name@example.com'),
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
            label: Text(tr('Chat shuru karein', 'Start chat')),
          ),
        ),
      ]),
    ));
  }
}
