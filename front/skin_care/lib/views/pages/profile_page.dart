// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/notifiers.dart';
import '../../data/profile_store.dart';
import '../../data/scan_repository.dart';
import '../../models/user_profile.dart';
import '../../modules/app_config.dart';
import '../../modules/app_theme.dart';
import '../../services/api_service.dart';
import '../widgets/ui_kit.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final ScanRepository _repository = ScanRepository.instance;
  final TextEditingController _name = TextEditingController();
  final TextEditingController _allergies = TextEditingController();
  final TextEditingController _url = TextEditingController();

  UserProfile _profile = const UserProfile();
  ThemeMode _mode = AppTheme.themeMode.value;
  List<String> _concerns = [];
  bool _loading = true;
  bool _saving = false;
  bool _testing = false;
  bool _showSettings = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _allergies.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final url = await AppConfig.apiBaseUrl();
    final profile = ProfileStore.profile.value;
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _name.text = profile.displayName;
      _allergies.text = profile.allergies;
      _concerns = List<String>.from(profile.concerns);
      _url.text = url;
      _mode = AppTheme.themeMode.value;
      _loading = false;
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveProfile() async {
    setState(() => _saving = true);
    final updated = _profile.copyWith(
      displayName: _name.text.trim(),
      concerns: _concerns,
      allergies: _allergies.text.trim(),
    );
    await ProfileStore.save(updated);
    if (!mounted) return;
    setState(() {
      _profile = updated;
      _saving = false;
    });
    _showMessage('Profile saved.');
  }

  Future<void> _pickReminder() async {
    final initial = TimeOfDay(
      hour: (_profile.reminderMinutes ~/ 60) % 24,
      minute: _profile.reminderMinutes % 60,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    final minutes = picked.hour * 60 + picked.minute;
    final updated = _profile.copyWith(reminderMinutes: minutes);
    await ProfileStore.save(updated);
    if (!mounted) return;
    setState(() => _profile = updated);
  }

  Future<void> _setTheme(ThemeMode mode) async {
    AppTheme.themeMode.value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConfig.keyThemeMode, mode.name);
    if (!mounted) return;
    setState(() => _mode = mode);
  }

  Future<void> _saveUrl({bool quiet = false}) async {
    final normalized = AppConfig.normalizeBaseUrl(_url.text);
    await AppConfig.setApiBaseUrl(normalized);
    if (!mounted) return;
    setState(() => _url.text = normalized);
    if (!quiet) _showMessage('Backend URL saved.');
  }

  Future<void> _testConnection() async {
    setState(() => _testing = true);
    await _saveUrl(quiet: true);
    final info = await ApiService.fetchHealth();
    if (!mounted) return;
    setState(() => _testing = false);
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                info.reachable
                    ? Icons.check_circle_outline_rounded
                    : Icons.error_outline_rounded,
                color: info.reachable ? scheme.primary : scheme.error,
              ),
              const SizedBox(width: 8),
              const Expanded(child: Text('Connection test')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(info.reachable
                  ? 'The server answered.'
                  : 'The server did not answer. Check the URL or try again.'),
              if (info.reachable) ...[
                const SizedBox(height: 10),
                _DetailRow(label: 'Status', value: info.status),
                _DetailRow(
                  label: 'Image model',
                  value: info.detector ? 'Loaded' : 'Not loaded',
                ),
                _DetailRow(
                  label: 'Severity model',
                  value: info.severityModel ? 'Loaded' : 'Not loaded',
                ),
                _DetailRow(
                  label: 'Knowledge base',
                  value: info.vectorStore ? 'Loaded' : 'Not loaded',
                ),
                _DetailRow(
                  label: 'Assistant',
                  value: info.llmConfigured ? 'Ready' : 'Not configured',
                ),
                if (info.llmModel.isNotEmpty)
                  _DetailRow(label: 'Model', value: info.llmModel),
                if (info.version.isNotEmpty)
                  _DetailRow(label: 'API version', value: info.version),
              ],
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _clearChats() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Clear all chats?',
      message: 'This deletes every saved conversation on this device.',
      confirmLabel: 'Clear',
    );
    if (!confirmed) return;
    await _repository.clearAllMessages();
    _showMessage('All chats cleared.');
  }

  Future<void> _deleteAllScans() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete all scans?',
      message: 'This removes every scan, image and chat from this device. '
          'This cannot be undone.',
      confirmLabel: 'Delete all',
    );
    if (!confirmed) return;
    await _repository.clearAllScans();
    activeScan.value = null;
    scanRevision.value++;
    _showMessage('All local scan data deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile & settings'),
        actions: [
          IconButton(
            tooltip: _showSettings ? 'Hide settings' : 'Show settings',
            onPressed: () => setState(() => _showSettings = !_showSettings),
            icon: Icon(
              _showSettings
                  ? Icons.tune_rounded
                  : Icons.settings_outlined,
            ),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: ListView(
            children: [
              SectionCard(
                title: 'Your profile',
                icon: Icons.person_outline_rounded,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Display name',
                        hintText: 'How should we greet you?',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _profile.ageGroup.isEmpty
                          ? null
                          : _profile.ageGroup,
                      decoration: const InputDecoration(
                        labelText: 'Age group',
                      ),
                      items: UserProfile.ageGroups
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() {
                        _profile =
                            _profile.copyWith(ageGroup: value ?? '');
                      }),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue:
                          _profile.skinType.isEmpty ? null : _profile.skinType,
                      decoration: const InputDecoration(
                        labelText: 'Skin type',
                      ),
                      items: UserProfile.skinTypes
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() {
                        _profile =
                            _profile.copyWith(skinType: value ?? '');
                      }),
                    ),
                    const SizedBox(height: 16),
                    Text('Primary concerns', style: textTheme.labelLarge),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: UserProfile.concernOptions.map((concern) {
                        final selected = _concerns.contains(concern);
                        return FilterChip(
                          label: Text(concern),
                          selected: selected,
                          onSelected: (value) => setState(() {
                            if (value) {
                              _concerns = [..._concerns, concern];
                            } else {
                              _concerns = _concerns
                                  .where((item) => item != concern)
                                  .toList();
                            }
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _allergies,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Allergies or sensitivities',
                        hintText: 'e.g. fragrance, nickel, salicylic acid',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _saving ? null : _saveProfile,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded),
                      label: const Text('Save profile'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SectionCard(
                title: 'Daily reminder',
                icon: Icons.alarm_outlined,
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _profile.reminderEnabled,
                      onChanged: (value) async {
                        final updated =
                            _profile.copyWith(reminderEnabled: value);
                        await ProfileStore.save(updated);
                        if (!mounted) return;
                        setState(() => _profile = updated);
                      },
                      title: const Text('Skin care reminder'),
                      subtitle: const Text(
                        'Show a gentle reminder on the home screen.',
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      enabled: _profile.reminderEnabled,
                      onTap: _profile.reminderEnabled ? _pickReminder : null,
                      leading: const Icon(Icons.schedule_rounded),
                      title: const Text('Reminder time'),
                      trailing: Text(
                        formatReminderTime(_profile.reminderMinutes),
                        style: textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
              if (_showSettings) ...[
                const SizedBox(height: 14),
                SectionCard(
                  title: 'Appearance',
                  icon: Icons.brightness_6_outlined,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Dark'),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (values) => _setTheme(values.first),
                  ),
                ),
                const SizedBox(height: 14),
                SectionCard(
                  title: 'Backend',
                  icon: Icons.cloud_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _url,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'API base URL',
                          hintText: AppConfig.cloudApiBaseUrl,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Default: ${AppConfig.defaultApiBaseUrl}',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: _testing ? null : () => _saveUrl(),
                              child: const Text('Save URL'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _testing ? null : _testConnection,
                              child: _testing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text('Test connection'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SectionCard(
                  title: 'Local data',
                  icon: Icons.storage_outlined,
                  padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.forum_outlined),
                        title: const Text('Clear all chats'),
                        subtitle:
                            const Text('Remove saved conversations only.'),
                        onTap: _clearChats,
                      ),
                      ListTile(
                        leading: Icon(
                          Icons.delete_forever_outlined,
                          color: scheme.error,
                        ),
                        title: Text(
                          'Delete all scans',
                          style: TextStyle(color: scheme.error),
                        ),
                        subtitle: const Text(
                          'Remove scans, images and chats from this device.',
                        ),
                        onTap: _deleteAllScans,
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SectionCard(
                title: 'About',
                icon: Icons.info_outline_rounded,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DermaScan uses a photo model, a severity model and a '
                      'skin care knowledge base. All results are estimates.',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const DisclaimerCard(
                      text: 'DermaScan is not a medical device. It does not '
                          'diagnose disease. Always consult a licensed '
                          'dermatologist for medical advice, diagnosis or '
                          'treatment.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 116,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
