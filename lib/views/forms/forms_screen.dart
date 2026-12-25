import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../widgets/directory_app_bar.dart';
import '../../config/theme_config.dart';
import '../../providers/forms_provider.dart';
import '../../models/form_model.dart';
import 'form_detail_screen.dart';
import 'create_form_screen.dart';
import '../../providers/auth_provider.dart';

class FormsScreen extends StatefulWidget {
  const FormsScreen({super.key});

  @override
  State<FormsScreen> createState() => _FormsScreenState();
}

class _FormsScreenState extends State<FormsScreen> with SingleTickerProviderStateMixin {
  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  String _label(String en, String hi) =>
      _isEnglish ? en : hi;

  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<FormsProvider>().fetchForms();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labelHeight = MediaQuery.textScalerOf(context).scale(16) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;
    final auth = context.watch<AuthProvider>();
    final role = (auth.currentUserModel?.role ?? 'guest').toLowerCase();
    final adminUid = role == 'admin' || role == 'superadmin'
        ? auth.firebaseUser?.uid
        : null;
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      floatingActionButton: adminUid != null
          ? FloatingActionButton(
              tooltip: _label('New form', 'नया फॉर्म'),
              onPressed: () async {
                final uid = context.read<AuthProvider>().firebaseUser?.uid;
                if (uid == null) return;
                final forms = context.read<FormsProvider>();
                final created = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => CreateFormScreen(uid: uid)),
                );
                if (created == true && context.mounted &&
                    context.read<AuthProvider>().firebaseUser?.uid == uid) {
                  await forms.fetchForms();
                }
              },
              child: const Icon(Icons.add),
            )
          : null,
      appBar: directoryAppBar(
        context,
        _label('Forms', 'फॉर्म'),
        backgroundColor: Colors.transparent,
        bottom: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          controller: _tabController,
          labelColor: ThemeConfig.primary,
          unselectedLabelColor: ThemeConfig.textSecondary,
          indicatorColor: ThemeConfig.primary,
          tabs: [
            Tab(height: tabHeight, text: _label('All forms', 'सभी फॉर्म')),
            Tab(height: tabHeight, text: _label('Active', 'सक्रिय')),
            Tab(height: tabHeight, text: _label('Closed', 'पुराने')),
          ],
        ),
      ),
      body: Consumer<FormsProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading && provider.forms.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          final activeForms = provider.forms.where((f) => f.isActive).toList();
          final inactiveForms = provider.forms.where((f) => !f.isActive).toList();

          return TabBarView(
            controller: _tabController,
            children: [
              _buildFormsList(provider.forms, provider, adminUid: adminUid),
              _buildFormsList(activeForms, provider, adminUid: adminUid),
              _buildFormsList(inactiveForms, provider, adminUid: adminUid),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFormsList(
    List<FormModel> formList,
    FormsProvider provider, {
    required String? adminUid,
  }) {
    final showFooter =
        provider.isLoading || provider.error != null || provider.hasMore;
    final showEmpty = formList.isEmpty && !showFooter;

    return RefreshIndicator(
      onRefresh: provider.fetchForms,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: formList.length + (showFooter || showEmpty ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < formList.length) {
            return _buildFormCard(formList[index], adminUid: adminUid);
          }
          if (showEmpty) {
            return Text(
              provider.forms.isEmpty
                  ? _label('No forms available.', 'कोई फॉर्म उपलब्ध नहीं है।')
                  : _label('No forms in this category.', 'इस श्रेणी में कोई फॉर्म नहीं है।'),
              textAlign: TextAlign.center,
            );
          }
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final error = provider.errorText(_isEnglish);
          return Column(
            children: [
              if (error != null) Text(error, textAlign: TextAlign.center),
              TextButton(
                onPressed: provider.loadMore,
                child: Text(error == null ? _label('Load more forms', 'और फॉर्म देखें') : _label('Retry', 'फिर से कोशिश करें')),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggleForm(FormModel form, String uid) async {
    if (context.read<AuthProvider>().firebaseUser?.uid != uid) return;
    final provider = context.read<FormsProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final error = await provider.setFormActive(
      form.id,
      !form.isActive,
      uid: uid,
      isEnglish: _isEnglish,
    );
    if (!mounted || context.read<AuthProvider>().firebaseUser?.uid != uid) return;
    messenger.showSnackBar(SnackBar(
      content: Text(error ?? (form.isActive ? _label('Form closed.', 'फॉर्म बंद किया गया।') : _label('Form reopened.', 'फॉर्म फिर से खोला गया।'))),
    ));
  }

  Widget _buildFormCard(FormModel form, {required String? adminUid}) {
    final canOpenDetails = form.isActive || adminUid != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: ThemeConfig.divider),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: ThemeConfig.primaryLight.withOpacity(0.2),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.assignment, color: ThemeConfig.primary),
        ),
        title: Text(
          form.title,
          style: const TextStyle(fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (form.description?.trim().isNotEmpty ?? false) ...[
                Text(
                  form.description ?? '',
                  style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13),
                  maxLines: canOpenDetails ? 2 : null,
                  overflow: canOpenDetails ? TextOverflow.ellipsis : TextOverflow.clip,
                ),
                const SizedBox(height: 4),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: form.isActive ? ThemeConfig.success.withOpacity(0.1) : ThemeConfig.error.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  form.isActive ? _label('Active', 'सक्रिय') : _label('Closed', 'बंद'),
                  style: TextStyle(color: form.isActive ? ThemeConfig.success : ThemeConfig.error, fontSize: 10),
                ),
              ),
            ],
          ),
        ),
        trailing: adminUid == null
            ? const Icon(Icons.chevron_right, color: ThemeConfig.textHint)
            : IconButton(
                padding: EdgeInsets.zero,
                iconSize: 20,
                tooltip: form.isActive ? _label('Close form', 'फॉर्म बंद करें') : _label('Reopen form', 'फॉर्म फिर से खोलें'),
                icon: Icon(
                  form.isActive ? Icons.lock_outline : Icons.lock_open,
                  color: ThemeConfig.textSecondary,
                ),
                onPressed: () => _toggleForm(form, adminUid),
              ),
        onTap: () {
          if (!canOpenDetails) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(_label('This form is no longer active.', 'यह फॉर्म अब सक्रिय नहीं है।'))),
            );
            return;
          }
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => FormDetailScreen(formId: form.id, title: form.title),
            ),
          );
        },
      ),
    );
  }
}
