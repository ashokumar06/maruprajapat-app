import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/temple_provider.dart';

/// Admin form to add a temple to the directory. Pops `true` on success.
class AddTempleScreen extends StatefulWidget {
  const AddTempleScreen({super.key});

  @override
  State<AddTempleScreen> createState() => _AddTempleScreenState();
}

class _AddTempleScreenState extends State<AddTempleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _cityController = TextEditingController();
  final _addressController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _photoController = TextEditingController();
  final _contactController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    _photoController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    final provider = context.read<TempleProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = await provider.createTemple(
      name: _nameController.text,
      city: _cityController.text,
      address: _addressController.text,
      description: _descriptionController.text,
      photoUrl: _photoController.text,
      contact: _contactController.text,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(const SnackBar(content: Text('मन्दिर जोड़ा गया।')));
    navigator.pop(true);
  }

  String? _required(String? v, int max) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'यह फ़ील्ड आवश्यक है';
    if (t.length > max) return 'अधिकतम $max अक्षर';
    return null;
  }

  String? _optional(String? v, int max) =>
      (v?.trim().length ?? 0) > max ? 'अधिकतम $max अक्षर' : null;

  String? _photo(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    if (t.length > 500) return 'अधिकतम 500 अक्षर';
    final uri = Uri.tryParse(t);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return 'http:// या https:// वाला पूरा फोटो लिंक लिखें';
    }
    return null;
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String? Function(String?) validator, {
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        enabled: !_submitting,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        keyboardType: keyboardType,
        maxLines: maxLines,
        textInputAction: maxLines == 1 ? TextInputAction.next : TextInputAction.newline,
        validator: validator,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_submitting,
        title: const Text('मन्दिर जोड़ें'),
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _field(_nameController, 'मन्दिर का नाम', (v) => _required(v, 200)),
            _field(_cityController, 'शहर', (v) => _required(v, 100)),
            _field(_addressController, 'पता (वैकल्पिक)', (v) => _optional(v, 500)),
            _field(_descriptionController, 'विवरण (वैकल्पिक)', (v) => _optional(v, 1000), maxLines: 4),
            _field(_photoController, 'फोटो लिंक (वैकल्पिक)', _photo, keyboardType: TextInputType.url),
            _field(_contactController, 'संपर्क नंबर (वैकल्पिक)', (v) => _optional(v, 20),
                keyboardType: TextInputType.phone),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('सहेजें'),
            ),
          ],
        ),
      ),
    );
    return PopScope(canPop: !_submitting, child: scaffold);
  }
}
