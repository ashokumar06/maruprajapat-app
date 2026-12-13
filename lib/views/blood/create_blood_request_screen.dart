import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/blood_request_provider.dart';
import '../forms/form_validation.dart';

class CreateBloodRequestScreen extends StatefulWidget {
  const CreateBloodRequestScreen({super.key});

  @override
  State<CreateBloodRequestScreen> createState() => _CreateBloodRequestScreenState();
}

class _CreateBloodRequestScreenState extends State<CreateBloodRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _cityController = TextEditingController();
  final _hospitalController = TextEditingController();
  final _phoneController = TextEditingController();
  String? _bloodGroup;
  DateTime? _neededBy;
  bool _submitting = false;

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
    if (picked != null && mounted) setState(() => _neededBy = picked);
  }

  Future<void> _submit() async {
    if (_submitting || !validateAndRevealError(_formKey.currentState!)) return;
    if (_neededBy?.isBefore(DateUtils.dateOnly(DateTime.now())) ?? false) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('आवश्यकता तिथि बीत चुकी है। नई तिथि चुनें या तिथि हटाएँ।')),
      );
      return;
    }
    setState(() => _submitting = true);
    final provider = context.read<BloodRequestProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = await provider.createRequest(
      bloodGroup: _bloodGroup!,
      city: _cityController.text,
      hospital: _hospitalController.text,
      contactPhone: _phoneController.text,
      neededBy: _neededBy,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    navigator.pop(true);
  }

  String? _lengthValidator(String? v, int min, int max) {
    final length = v?.trim().runes.length ?? 0;
    if (length < min) return 'कम से कम $min अक्षर लिखें';
    if (length > max) return 'अधिकतम $max अक्षर';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      appBar: AppBar(title: const Text('रक्तदान अनुरोध जोड़ें')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _bloodGroup,
                decoration: const InputDecoration(labelText: 'रक्त समूह', border: OutlineInputBorder()),
                items: [for (final g in bloodGroups) DropdownMenuItem(value: g, child: Text(g))],
                onChanged: _submitting
                    ? null
                    : (v) => setState(() => _bloodGroup = v),
                validator: (v) => v == null ? 'रक्त समूह चुनें' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cityController,
                enabled: !_submitting,
                decoration: const InputDecoration(labelText: 'शहर', border: OutlineInputBorder()),
                textInputAction: TextInputAction.next,
                validator: (v) => _lengthValidator(v, 2, 100),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _hospitalController,
                enabled: !_submitting,
                decoration: const InputDecoration(labelText: 'अस्पताल', border: OutlineInputBorder()),
                textInputAction: TextInputAction.next,
                validator: (v) => _lengthValidator(v, 2, 200),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                enabled: !_submitting,
                decoration: const InputDecoration(labelText: 'संपर्क नंबर', border: OutlineInputBorder()),
                keyboardType: TextInputType.phone,
                validator: (v) => RegExp(r'^\+?[0-9]{10,15}$').hasMatch(v?.trim() ?? '')
                    ? null
                    : 'मान्य मोबाइल नंबर लिखें',
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today),
                title: Text(_neededBy == null
                    ? 'आवश्यकता तिथि (वैकल्पिक)'
                    : '${_neededBy!.day.toString().padLeft(2, '0')}/${_neededBy!.month.toString().padLeft(2, '0')}/${_neededBy!.year}'),
                trailing: _neededBy == null
                    ? null
                    : IconButton(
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
                    : const Text('अनुरोध भेजें'),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope(canPop: !_submitting, child: scaffold);
  }
}
