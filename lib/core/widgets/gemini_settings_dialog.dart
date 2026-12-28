import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/ai_provider_service.dart';
import '../widgets/pulse_loading.dart';

/// Multi-provider AI Settings Dialog (BYOK — Bring Your Own Key).
/// Uses a dedicated StatefulWidget so controllers dispose cleanly after the
/// dialog close animation, and uses Wrap instead of ListView inside AlertDialog
/// to avoid RenderIntrinsicWidth layout assertions.
Future<void> showGeminiSettingsDialog(
  BuildContext context, {
  Future<void> Function()? onUpdated,
}) async {
  final service = AiProviderService();
  final selectedProvider = await service.getSelectedProvider();
  final apiKey = await service.getApiKey(selectedProvider);
  final model = await service.getModel(selectedProvider);
  final customBaseUrl = await service.getCustomBaseUrl();

  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (_) => _AiSettingsDialog(
      initialProvider: selectedProvider,
      initialApiKey: apiKey,
      initialModel: model,
      initialBaseUrl: customBaseUrl,
      onUpdated: onUpdated,
    ),
  );
}

class _AiSettingsDialog extends StatefulWidget {
  final AiProvider initialProvider;
  final String initialApiKey;
  final String initialModel;
  final String initialBaseUrl;
  final Future<void> Function()? onUpdated;

  const _AiSettingsDialog({
    required this.initialProvider,
    required this.initialApiKey,
    required this.initialModel,
    required this.initialBaseUrl,
    this.onUpdated,
  });

  @override
  State<_AiSettingsDialog> createState() => _AiSettingsDialogState();
}

class _AiSettingsDialogState extends State<_AiSettingsDialog> {
  final AiProviderService _service = AiProviderService();
  late AiProvider _selectedProvider;
  late TextEditingController _keyController;
  late TextEditingController _modelController;
  late TextEditingController _baseUrlController;

  List<String> _discoveredModels = [];
  bool _isTesting = false;
  bool _isFetchingModels = false;
  bool _showHelp = false;
  String? _statusMsg;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _selectedProvider = widget.initialProvider;
    _keyController = TextEditingController(text: widget.initialApiKey);
    _modelController = TextEditingController(text: widget.initialModel);
    _baseUrlController = TextEditingController(text: widget.initialBaseUrl);
    _discoveredModels = [widget.initialModel];
  }

  @override
  void dispose() {
    _keyController.dispose();
    _modelController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }

  Future<void> _switchProvider(AiProvider next) async {
    final nextKey = await _service.getApiKey(next);
    final nextModel = await _service.getModel(next);
    if (!mounted) return;
    setState(() {
      _selectedProvider = next;
      _keyController.text = nextKey;
      _modelController.text = nextModel;
      _discoveredModels = [nextModel];
      _statusMsg = null;
      _statusIsError = false;
    });
  }

  Future<void> _openSignupUrl() async {
    final uri = Uri.parse(_selectedProvider.signupUrl);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);

    return AlertDialog(
      scrollable: true,
      title: const Row(
        children: [
          Icon(Icons.auto_awesome, color: Colors.amber),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'AI Provider & API Key',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
              ),
              child: const Text(
                'Privacy first: No API key is bundled in AssetPulse Pro. Your key is stored ONLY locally on this device.',
                style: TextStyle(fontSize: 11.5),
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                const Expanded(
                  child: Text('AI Provider', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: () => setState(() => _showHelp = !_showHelp),
                  icon: Icon(
                    _showHelp ? Icons.keyboard_arrow_up : Icons.help_outline_rounded,
                    size: 16,
                  ),
                  label: Text(
                    _showHelp ? 'Hide Guide' : 'How to get free key?',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            DropdownButtonFormField<AiProvider>(
              key: ValueKey('provider_${_selectedProvider.name}'),
              initialValue: _selectedProvider,
              isExpanded: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
              items: AiProvider.values
                  .map((p) => DropdownMenuItem(
                        value: p,
                        child: Text(p.label, style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (val) {
                if (val != null) _switchProvider(val);
              },
            ),
            const SizedBox(height: 6),
            Text(
              _selectedProvider.signupHint,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),

            if (_showHelp) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blueAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'How to get a free ${_selectedProvider.name.toUpperCase()} key:',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.lightBlueAccent),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _selectedProvider.freeKeySteps,
                      style: const TextStyle(fontSize: 11, height: 1.4),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      ),
                      onPressed: _openSignupUrl,
                      icon: const Icon(Icons.open_in_new, size: 14),
                      label: Text('Open ${_selectedProvider.name.toUpperCase()} Portal', style: const TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            if (_selectedProvider == AiProvider.custom) ...[
              TextField(
                controller: _baseUrlController,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  hintText: 'http://localhost:11434/v1',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 12),
            ],

            TextField(
              controller: _keyController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: _selectedProvider.requiresApiKey ? 'Your API Key' : 'API Key (Optional)',
                hintText: _selectedProvider.keyHint,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                const Expanded(
                  child: Text('Model Name', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: _isFetchingModels
                      ? null
                      : () async {
                          setState(() {
                            _isFetchingModels = true;
                            _statusMsg = null;
                          });
                          final models = await _service.fetchAvailableModels(
                            _selectedProvider,
                            apiKeyOverride: _keyController.text.trim(),
                            baseUrlOverride: _baseUrlController.text.trim(),
                          );
                          if (!mounted) return;
                          setState(() {
                            _isFetchingModels = false;
                            _discoveredModels = models;
                            if (models.isNotEmpty && !models.contains(_modelController.text.trim())) {
                              _modelController.text = models.first;
                            }
                            _statusMsg = 'Loaded ${models.length} models.';
                            _statusIsError = false;
                          });
                        },
                  icon: _isFetchingModels ? const PulseLoading(size: 14) : const Icon(Icons.refresh, size: 15),
                  label: const Text('Fetch Models', style: TextStyle(fontSize: 11.5)),
                ),
              ],
            ),
            TextField(
              controller: _modelController,
              decoration: InputDecoration(
                hintText: _selectedProvider.defaultModel,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              style: const TextStyle(fontSize: 12.5),
            ),
            if (_discoveredModels.length > 1) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: _discoveredModels.take(8).map((m) {
                  return ActionChip(
                    label: Text(m, style: const TextStyle(fontSize: 10), overflow: TextOverflow.ellipsis),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _modelController.text = m),
                  );
                }).toList(),
              ),
            ],

            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isTesting
                    ? null
                    : () async {
                        setState(() {
                          _isTesting = true;
                          _statusMsg = null;
                          _statusIsError = false;
                        });
                        final res = await _service.testConnection(
                          provider: _selectedProvider,
                          apiKey: _keyController.text.trim(),
                          model: _modelController.text.trim(),
                          customBaseUrl: _baseUrlController.text.trim(),
                        );
                        if (!mounted) return;
                        setState(() {
                          _isTesting = false;
                          _statusMsg = res;
                          _statusIsError = res.startsWith('Error') || res.startsWith('No response');
                        });
                      },
                icon: _isTesting ? const PulseLoading(size: 14) : const Icon(Icons.wifi_tethering_rounded, size: 16),
                label: Text(_isTesting ? 'Testing...' : 'Test Connection', style: const TextStyle(fontSize: 12)),
              ),
            ),

            if (_statusMsg != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (_statusIsError ? Colors.redAccent : Colors.green).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: (_statusIsError ? Colors.redAccent : Colors.green).withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  _statusMsg!,
                  style: TextStyle(
                    fontSize: 11,
                    color: _statusIsError ? Colors.redAccent : Colors.green,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final navigator = Navigator.of(context);
            await _service.saveApiKey(_selectedProvider, '');
            await _service.saveModel(_selectedProvider, null);
            if (widget.onUpdated != null) await widget.onUpdated!();
            if (!mounted) return;
            final pName = _selectedProvider.name.toUpperCase();
            navigator.pop();
            messenger.showSnackBar(
              SnackBar(
                content: Text('$pName key cleared. Using Offline NLP mode.'),
                backgroundColor: Colors.orange,
              ),
            );
          },
          child: const Text('Clear Key', style: TextStyle(color: Colors.red, fontSize: 12)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () async {
            final navigator = Navigator.of(context);
            final newKey = _keyController.text.trim();
            final newModel = _modelController.text.trim();
            await _service.setSelectedProvider(_selectedProvider);
            await _service.saveApiKey(_selectedProvider, newKey);
            await _service.saveModel(_selectedProvider, newModel.isEmpty ? null : newModel);
            if (_selectedProvider == AiProvider.custom) {
              await _service.saveCustomBaseUrl(_baseUrlController.text.trim());
            }
            if (widget.onUpdated != null) await widget.onUpdated!();
            if (!mounted) return;
            final active = !_selectedProvider.requiresApiKey || newKey.isNotEmpty;
            final label = '${_selectedProvider.name.toUpperCase()} (${newModel.isEmpty ? _selectedProvider.defaultModel : newModel})';
            navigator.pop();
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  active
                      ? 'Saved $label!'
                      : 'Saved! Add an API key anytime to enable cloud AI (Offline NLP active).',
                ),
                backgroundColor: active ? Colors.green : Colors.orange,
              ),
            );
          },
          child: const Text('Save & Apply'),
        ),
      ],
    );
  }
}
