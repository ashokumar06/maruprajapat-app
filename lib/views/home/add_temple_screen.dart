import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/temple_model.dart';
import '../../providers/temple_provider.dart';
import '../forms/form_validation.dart';

/// Admin form to add a temple, or edit [temple] when given. Pops `true` on success.
class AddTempleScreen extends StatefulWidget {
  final TempleModel? temple;

  const AddTempleScreen({super.key, this.temple});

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

  bool get _isEdit => widget.temple != null;

  @override
  void initState() {
    super.initState();
    final t = widget.temple;
    if (t != null) {
      _nameController.text = t.name;
      _cityController.text = t.city;
      _addressController.text = t.address ?? '';
      _descriptionController.text = t.description ?? '';
      _photoController.text = t.photoUrl ?? '';
      _contactController.text = t.contact ?? '';
    }
  }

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
    if (_submitting || !validateAndRevealError(_formKey.currentState!)) return;
    setState(() => _submitting = true);
    final provider = context.read<TempleProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final temple = widget.temple;
    final error = temple != null
        ? await provider.updateTemple(
            temple.id,
            name: _nameController.text,
            city: _cityController.text,
            address: _addressController.text,
            description: _descriptionController.text,
            photoUrl: _photoController.text,
            contact: _contactController.text,
          )
        : await provider.createTemple(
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
    messenger.showSnackBar(SnackBar(content: Text(_isEdit ? 'मन्दिर अपडेट किया गया।' : 'मन्दिर जोड़ा गया।')));
    navigator.pop(true);
  }

  String? _required(String? v, int max) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'यह फ़ील्ड आवश्यक है';
    if (t.runes.length > max) return 'अधिकतम $max अक्षर';
    return null;
  }

  String? _optional(String? v, int max) =>
      (v?.trim().runes.length ?? 0) > max ? 'अधिकतम $max अक्षर' : null;

  String? _photo(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    if (t.runes.length > 500) return 'अधिकतम 500 अक्षर';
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
        title: Text(_isEdit ? 'मन्दिर संपादित करें' : 'मन्दिर जोड़ें'),
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
      ),
    );
    return PopScope(canPop: !_submitting, child: scaffold);
  }
}
