import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/notifiers.dart';
import '../../data/scan_repository.dart';
import '../../modules/app_config.dart';
import '../../modules/app_theme.dart';
import '../../services/api_service.dart';
import '../widgets/ui_kit.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _urlController = TextEditingController();
  final ScanRepository _repository = ScanRepository.instance;

  ThemeMode _mode = AppTheme.themeMode.value;
  bool _loading = true;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final url = await AppConfig.apiBaseUrl();
    if (!mounted) return;
    setState(() {
      _urlController.text = url;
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

  Future<void> _saveUrl({bool quiet = false}) async {
    final normalized = AppConfig.normalizeBaseUrl(_urlController.text);
    await AppConfig.setApiBaseUrl(normalized);
    if (!mounted) return;
    setState(() => _urlController.text = normalized);
    if (!quiet) _showMessage('Backend URL saved.');
  }

  Future<void> _testConnection() async {
    setState(() => _testing = true);
    await _saveUrl(quiet: true);
    final ok = await ApiService.checkHealth();
    if (!mounted) return;
    setState(() => _testing = false);
    _showMessage(
      ok
          ? 'Server is reachable and healthy.'
          : 'Could not reach the server. Check the URL and your connection.',
    );
  }

  Future<void> _setTheme(ThemeMode mode) async {
    AppTheme.themeMode.value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConfig.keyThemeMode, mode.name);
    if (!mounted) return;
    setState(() => _mode = mode);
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

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                SectionCard(
                  title: 'Backend',
                  icon: Icons.cloud_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _urlController,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'API base URL',
                          hintText: AppConfig.defaultApiBaseUrl,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'The default is the cloud API. Change it to a local '
                        'address only for development.',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.6),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed:
                                  _testing ? null : () => _saveUrl(),
                              child: const Text('Save'),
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
                                  : const Text('Test'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SectionCard(
                  title: 'Appearance',
                  icon: Icons.brightness_6_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SegmentedButton<ThemeMode>(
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
                        onSelectionChanged: (values) =>
                            _setTheme(values.first),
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
                const SizedBox(height: 14),
                SectionCard(
                  title: 'About',
                  icon: Icons.info_outline_rounded,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _AboutRow(
                        label: 'App version',
                        value: '1.0.0',
                      ),
                      const SizedBox(height: 8),
                      _AboutRow(
                        label: 'Default API',
                        value: AppConfig.defaultApiBaseUrl,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'How it works',
                        style: textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'A photo model marks visible skin conditions. A second '
                        'model estimates severity. A language model writes the '
                        'advice. All results are estimates.',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.7),
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 14),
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
    );
  }
}

class _AboutRow extends StatelessWidget {
  final String label;
  final String value;

  const _AboutRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 104,
          child: Text(
            label,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
