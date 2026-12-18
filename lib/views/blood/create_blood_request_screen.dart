import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/blood_request_provider.dart';
import '../forms/form_validation.dart';
import '../widgets/route_owner.dart';
import 'blood_phone.dart';

class CreateBloodRequestScreen extends StatefulWidget {
  const CreateBloodRequestScreen({super.key});

  @override
  State<CreateBloodRequestScreen> createState() => _CreateBloodRequestScreenState();
}

class _CreateBloodRequestScreenState extends State<CreateBloodRequestScreen> with RouteOwner<CreateBloodRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _cityController = TextEditingController();
  final _hospitalController = TextEditingController();
  final _phoneController = TextEditingController();
  String? _bloodGroup;
  DateTime? _neededBy;
  bool _submitting = false;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  String _text(String english, String hindi) => _english ? english : hindi;

  bool _hasText = false;

  void _onTextChanged(String _) {
    final hasText = _cityController.text.trim().isNotEmpty ||
        _hospitalController.text.trim().isNotEmpty ||
        _phoneController.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (!isOwner || didPop || _submitting || ModalRoute.of(context)?.isCurrent != true) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(_text('Discard this blood request?', 'यह रक्तदान अनुरोध छोड़ें?')),
        content: Text(_text('Your changes will be lost.', 'आपके बदलाव मिट जाएंगे।')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_text('Keep editing', 'बदलाव जारी रखें')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_text('Discard', 'छोड़ें')),
          ),
        ],
      ),
    );
    if (mounted && isOwner && discard == true && !_submitting && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _cityController.dispose();
    _hospitalController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final lastDate = DateUtils.addDaysToDate(today, 90);
    final selected = _neededBy;
    final picked = await showDatePicker(
      context: context,
      initialDate: selected == null || selected.isBefore(today) || selected.isAfter(lastDate)
          ? today
          : selected,
      firstDate: today,
      lastDate: lastDate,
    );
    if (picked != null && isOwner) setState(() => _neededBy = picked);
  }

  Future<void> _submit() async {
    if (!isOwner || _submitting || !validateAndRevealError(_formKey.currentState!)) return;
    if (_neededBy?.isBefore(DateUtils.dateOnly(DateTime.now())) ?? false) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_text('The selected date has passed. Choose another date or clear it.', 'आवश्यकता तिथि बीत चुकी है। नई तिथि चुनें या तिथि हटाएँ।'))),
      );
      return;
    }
    setState(() => _submitting = true);
    final provider = context.read<BloodRequestProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = await provider.createRequest(
      uid: ownerUid!,
      bloodGroup: _bloodGroup!,
      city: _cityController.text,
      hospital: _hospitalController.text,
      contactPhone: normalizeBloodPhone(_phoneController.text),
      neededBy: _neededBy,
      isEnglish: _english,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (!isOwner) return;
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    navigator.pop(true);
  }

  String? _lengthValidator(String? v, int min, int max) {
    final length = v?.trim().runes.length ?? 0;
    if (length < min) return _text('Enter at least $min characters', 'कम से कम $min अक्षर लिखें');
    if (length > max) return _text('Maximum $max characters', 'अधिकतम $max अक्षर');
    return null;
  }

  @override
  Widget buildOwnerView(BuildContext context) {
    final neededBy = _neededBy;
    final dateLabel = _text('Needed by', 'आवश्यकता तिथि');
    final scaffold = Scaffold(
      appBar: AppBar(title: Text(_text('Add blood donation request', 'रक्तदान अनुरोध जोड़ें'))),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                initialValue: _bloodGroup,
                decoration: InputDecoration(labelText: _text('Blood group', 'रक्त समूह'), border: const OutlineInputBorder()),
                items: [for (final g in bloodGroups) DropdownMenuItem(value: g, child: Text(g))],
                onChanged: _submitting
                    ? null
                    : (v) => setState(() => _bloodGroup = v),
                validator: (v) => v == null ? _text('Select a blood group', 'रक्त समूह चुनें') : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cityController,
                enabled: !_submitting,
                onChanged: _onTextChanged,
                decoration: InputDecoration(labelText: _text('City', 'शहर'), border: const OutlineInputBorder()),
                textInputAction: TextInputAction.next,
                validator: (v) => _lengthValidator(v, 2, 100),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _hospitalController,
                enabled: !_submitting,
                onChanged: _onTextChanged,
                decoration: InputDecoration(labelText: _text('Hospital', 'अस्पताल'), border: const OutlineInputBorder()),
                textInputAction: TextInputAction.next,
                validator: (v) => _lengthValidator(v, 2, 200),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                enabled: !_submitting,
                onChanged: _onTextChanged,
                decoration: InputDecoration(labelText: _text('Contact number', 'संपर्क नंबर'), border: const OutlineInputBorder()),
                keyboardType: TextInputType.phone,
                validator: (v) => isValidBloodPhone(v)
                    ? null
                    : _text('Enter a valid phone number', 'मान्य मोबाइल नंबर लिखें'),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today),
                title: Text(neededBy == null
                    ? _text('Needed by (optional)', 'आवश्यकता तिथि (वैकल्पिक)')
                    : '$dateLabel: ${MaterialLocalizations.of(context).formatShortDate(neededBy)}'),
                trailing: neededBy == null
                    ? null
                    : IconButton(
                        tooltip: _text('Clear needed-by date', 'आवश्यकता तिथि हटाएँ'),
                        icon: const Icon(Icons.clear),
                        onPressed: _submitting
                            ? null
                            : () => setState(() => _neededBy = null),
                      ),
                onTap: _submitting ? null : _pickDate,
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(_text('Submit request', 'अनुरोध भेजें')),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope<bool>(
      canPop: !_submitting && !_hasText && _bloodGroup == null && _neededBy == null,
      onPopInvokedWithResult: _onPop,
      child: scaffold,
    );
  }
}
