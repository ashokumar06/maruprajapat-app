import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/blood_request_model.dart';
import '../../providers/blood_request_provider.dart';
import '../forms/form_validation.dart';
import '../widgets/route_owner.dart';
import 'blood_phone.dart';

class CreateBloodRequestScreen extends StatefulWidget {
  const CreateBloodRequestScreen({super.key, this.request});

  /// Request to edit; null adds a new one.
  final BloodRequestModel? request;

  @override
  State<CreateBloodRequestScreen> createState() => _CreateBloodRequestScreenState();
}

class _CreateBloodRequestScreenState extends State<CreateBloodRequestScreen> with RouteOwner<CreateBloodRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _request = widget.request;
  late final _cityController = TextEditingController(text: _request?.city);
  late final _hospitalController = TextEditingController(text: _request?.hospital);
  late final _phoneController = TextEditingController(text: _request?.contactPhone);
  late String? _bloodGroup = _request?.bloodGroup;
  late DateTime? _neededBy = _request?.neededBy;
  bool _submitting = false;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  String _text(String english, String hindi) => _english ? english : hindi;

  bool _hasText = false;

  void _onTextChanged(String _) {
    final hasText = _cityController.text.trim() != (_request?.city ?? '') ||
        _hospitalController.text.trim() != (_request?.hospital ?? '') ||
        _phoneController.text.trim() != (_request?.contactPhone ?? '');
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (!isOwner || didPop || _submitting || ModalRoute.of(context)?.isCurrent != true) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(_request == null
            ? _text('Discard this blood request?', 'यह रक्तदान अनुरोध छोड़ें?')
            : _text('Discard changes?', 'बदलाव छोड़ें?')),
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
    final request = _request;
    final dateChanged = _neededBy != request?.neededBy;
    // The server decides whether an unchanged date has passed.
    final datePassed = dateChanged
        ? _neededBy?.isBefore(DateUtils.dateOnly(DateTime.now())) ?? false
        : request?.isExpired ?? false;
    if (datePassed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_text('The selected date has passed. Choose another date or clear it.', 'आवश्यकता तिथि बीत चुकी है। नई तिथि चुनें या तिथि हटाएँ।'))),
      );
      return;
    }
    setState(() => _submitting = true);
    final provider = context.read<BloodRequestProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = request == null
        ? await provider.createRequest(
            uid: ownerUid!,
            bloodGroup: _bloodGroup!,
            city: _cityController.text,
            hospital: _hospitalController.text,
            contactPhone: normalizeBloodPhone(_phoneController.text),
            neededBy: _neededBy,
            isEnglish: _english,
          )
        : await provider.updateRequest(
            request.id,
            uid: ownerUid!,
            city: _cityController.text,
            hospital: _hospitalController.text,
            contactPhone: normalizeBloodPhone(_phoneController.text),
            dateChanged: dateChanged,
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
    final title = _request == null
        ? _text('Add blood donation request', 'रक्तदान अनुरोध जोड़ें')
        : _text('Edit blood donation request', 'रक्तदान अनुरोध बदलें');
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    final scaffold = Scaffold(
      appBar: AppBar(
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: title,
          excludeFromSemantics: true,
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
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
                decoration: InputDecoration(errorMaxLines: 12, labelText: _text('Blood group', 'रक्त समूह'), border: const OutlineInputBorder()),
                items: [for (final g in bloodGroups) DropdownMenuItem(value: g, child: Text(g))],
                onChanged: _submitting || _request != null
                    ? null
                    : (v) => setState(() => _bloodGroup = v),
                validator: (v) => v == null ? _text('Select a blood group', 'रक्त समूह चुनें') : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _cityController,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                enabled: !_submitting,
                onChanged: _onTextChanged,
                decoration: InputDecoration(errorMaxLines: 12, labelText: _text('City', 'शहर'), border: const OutlineInputBorder()),
                textInputAction: TextInputAction.next,
                validator: (v) => _lengthValidator(v, 2, 100),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _hospitalController,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                enabled: !_submitting,
                onChanged: _onTextChanged,
                decoration: InputDecoration(errorMaxLines: 12, labelText: _text('Hospital', 'अस्पताल'), border: const OutlineInputBorder()),
                textInputAction: TextInputAction.next,
                validator: (v) => _lengthValidator(v, 2, 200),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                enabled: !_submitting,
                onChanged: _onTextChanged,
                decoration: InputDecoration(errorMaxLines: 12, labelText: _text('Contact number', 'संपर्क नंबर'), border: const OutlineInputBorder()),
                keyboardType: TextInputType.phone,
                minLines: 1,
                maxLines: 6,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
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
                    : Text(_request == null
                        ? _text('Submit request', 'अनुरोध भेजें')
                        : _text('Save changes', 'बदलाव सहेजें')),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope<bool>(
      canPop: !_submitting && !_hasText && _bloodGroup == _request?.bloodGroup && _neededBy == _request?.neededBy,
      onPopInvokedWithResult: _onPop,
      child: scaffold,
    );
  }
}
