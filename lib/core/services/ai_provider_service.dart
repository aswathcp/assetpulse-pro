import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'gemini_model_service.dart';

enum AiProvider {
  groq,
  nvidia,
  openrouter,
  gemini,
  mistral,
  openai,
  deepseek,
  together,
  custom,
}

extension AiProviderMeta on AiProvider {
  String get label {
    switch (this) {
      case AiProvider.groq:
        return 'Groq (Recommended Free Tier)';
      case AiProvider.nvidia:
        return 'NVIDIA NIM (Free Credits / OpenAI API)';
      case AiProvider.openrouter:
        return 'OpenRouter (Free Models Available)';
      case AiProvider.gemini:
        return 'Google Gemini';
      case AiProvider.mistral:
        return 'Mistral AI';
      case AiProvider.openai:
        return 'OpenAI';
      case AiProvider.deepseek:
        return 'DeepSeek';
      case AiProvider.together:
        return 'Together AI';
      case AiProvider.custom:
        return 'Custom OpenAI-Compatible';
    }
  }

  String get keyHint {
    switch (this) {
      case AiProvider.groq:
        return 'gsk_... (console.groq.com)';
      case AiProvider.nvidia:
        return 'nvapi-... (build.nvidia.com)';
      case AiProvider.openrouter:
        return 'sk-or-... (openrouter.ai/keys)';
      case AiProvider.gemini:
        return 'AIzaSy... (aistudio.google.com)';
      case AiProvider.mistral:
        return 'Mistral key (console.mistral.ai)';
      case AiProvider.openai:
        return 'sk-... (platform.openai.com)';
      case AiProvider.deepseek:
        return 'sk-... (platform.deepseek.com)';
      case AiProvider.together:
        return 'Together key (api.together.xyz)';
      case AiProvider.custom:
        return 'Optional API key (leave blank for Ollama)';
    }
  }

  String get signupUrl {
    switch (this) {
      case AiProvider.groq:
        return 'https://console.groq.com/keys';
      case AiProvider.nvidia:
        return 'https://build.nvidia.com/';
      case AiProvider.openrouter:
        return 'https://openrouter.ai/keys';
      case AiProvider.gemini:
        return 'https://aistudio.google.com/apikey';
      case AiProvider.mistral:
        return 'https://console.mistral.ai/api-keys/';
      case AiProvider.openai:
        return 'https://platform.openai.com/api-keys';
      case AiProvider.deepseek:
        return 'https://platform.deepseek.com/api_keys';
      case AiProvider.together:
        return 'https://api.together.xyz/settings/api-keys';
      case AiProvider.custom:
        return 'https://ollama.com/download';
    }
  }

  String get signupHint {
    switch (this) {
      case AiProvider.groq:
        return 'Fastest free tier. Create a free key at console.groq.com.';
      case AiProvider.nvidia:
        return 'Free API credits with Llama 3.3, Mistral, DeepSeek & Qwen models at build.nvidia.com.';
      case AiProvider.openrouter:
        return 'Access dozens of :free models with one key at openrouter.ai.';
      case AiProvider.gemini:
        return 'Create a personal key at aistudio.google.com (must start with AIza...).';
      case AiProvider.mistral:
        return 'Generous free experiment tier at console.mistral.ai.';
      case AiProvider.openai:
        return 'Paid API key from platform.openai.com.';
      case AiProvider.deepseek:
        return 'Low-cost API key from platform.deepseek.com.';
      case AiProvider.together:
        return 'Free & open-weights models at api.together.xyz.';
      case AiProvider.custom:
        return 'Use Ollama, LM Studio, vLLM, or any OpenAI-compatible /chat/completions server.';
    }
  }

  String get freeKeySteps {
    switch (this) {
      case AiProvider.groq:
        return '1. Open console.groq.com/keys\n2. Sign in with Google or GitHub\n3. Click "Create API Key" and copy the key starting with gsk_\n4. Paste it here and tap "Test Connection".';
      case AiProvider.nvidia:
        return '1. Open build.nvidia.com and create a free NVIDIA account\n2. Pick any model (e.g. meta/llama-3.3-70b-instruct)\n3. Click "Get API Key" -> "Generate Key"\n4. Copy the key starting with nvapi- and paste it here.\n5. Tap "Fetch Models" or keep the default model.';
      case AiProvider.openrouter:
        return '1. Open openrouter.ai/keys and sign in\n2. Click "Create Key" and copy the sk-or-... key\n3. Paste it here and tap "Fetch Models"\n4. Select any model ending in ":free" for zero cost.';
      case AiProvider.gemini:
        return '1. Open aistudio.google.com/apikey\n2. Sign in with your Google account\n3. Click "Create API key"\n4. Copy the key starting with AIzaSy... (NOT "AQ.")\n5. Paste it here and tap "Test Connection".';
      case AiProvider.mistral:
        return '1. Open console.mistral.ai/api-keys/\n2. Sign in and choose the free Experiment plan\n3. Create an API key and paste it here.';
      case AiProvider.openai:
        return '1. Open platform.openai.com/api-keys\n2. Create a secret key (sk-...)\n3. Ensure billing credits are active, then paste here.';
      case AiProvider.deepseek:
        return '1. Open platform.deepseek.com/api_keys\n2. Sign in and generate a new key (sk-...)\n3. Paste it here and keep model "deepseek-chat".';
      case AiProvider.together:
        return '1. Open api.together.xyz/settings/api-keys\n2. Sign in to claim free starter credits\n3. Copy your API key and paste it here.';
      case AiProvider.custom:
        return '1. Install Ollama (ollama.com) or LM Studio on your PC/server\n2. Run a model locally (e.g. "ollama run llama3.2")\n3. Set Base URL (e.g. http://YOUR-PC-IP:11434/v1)\n4. Leave API key blank for local Ollama.';
    }
  }

  String get defaultBaseUrl {
    switch (this) {
      case AiProvider.groq:
        return 'https://api.groq.com/openai/v1';
      case AiProvider.nvidia:
        return 'https://integrate.api.nvidia.com/v1';
      case AiProvider.openrouter:
        return 'https://openrouter.ai/api/v1';
      case AiProvider.gemini:
        return 'https://generativelanguage.googleapis.com/v1beta';
      case AiProvider.mistral:
        return 'https://api.mistral.ai/v1';
      case AiProvider.openai:
        return 'https://api.openai.com/v1';
      case AiProvider.deepseek:
        return 'https://api.deepseek.com';
      case AiProvider.together:
        return 'https://api.together.xyz/v1';
      case AiProvider.custom:
        return 'http://localhost:11434/v1';
    }
  }

  String get defaultModel {
    switch (this) {
      case AiProvider.groq:
        return 'llama-3.3-70b-versatile';
      case AiProvider.nvidia:
        return 'meta/llama-3.3-70b-instruct';
      case AiProvider.openrouter:
        return 'meta-llama/llama-3.3-70b-instruct:free';
      case AiProvider.gemini:
        return 'gemini-2.0-flash';
      case AiProvider.mistral:
        return 'mistral-small-latest';
      case AiProvider.openai:
        return 'gpt-4o-mini';
      case AiProvider.deepseek:
        return 'deepseek-chat';
      case AiProvider.together:
        return 'meta-llama/Llama-3.3-70B-Instruct-Turbo-Free';
      case AiProvider.custom:
        return 'llama3.2';
    }
  }

  bool get requiresApiKey => this != AiProvider.custom;
}

class AiGenerationResult {
  final Map<String, dynamic> json;
  final String usedModel;
  final AiProvider provider;

  const AiGenerationResult({
    required this.json,
    required this.usedModel,
    required this.provider,
  });
}

/// Device-local, multi-provider AI service.
/// ZERO API keys are hardcoded or bundled in source code; users provide their own keys
/// stored exclusively in local device `SharedPreferences`.
class AiProviderService {
  static final AiProviderService _instance = AiProviderService._internal();
  factory AiProviderService() => _instance;
  AiProviderService._internal();

  static const String _prefProvider = 'ai_selected_provider';
  static const String _prefLegacyGeminiKey = 'gemini_ai_api_key';
  static const String _prefCustomBaseUrl = 'ai_custom_base_url';

  String _keyPref(AiProvider p) => 'ai_api_key_${p.name}';
  String _modelPref(AiProvider p) => 'ai_model_${p.name}';

  Future<AiProvider> getSelectedProvider() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefProvider);
    if (raw != null) {
      for (final p in AiProvider.values) {
        if (p.name == raw) return p;
      }
    }
    // Preserve backward compat if user previously saved a personal Gemini key
    final legacyKey = prefs.getString(_prefLegacyGeminiKey);
    if (legacyKey != null && legacyKey.trim().isNotEmpty) {
      return AiProvider.gemini;
    }
    return AiProvider.groq;
  }

  Future<void> setSelectedProvider(AiProvider provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefProvider, provider.name);
  }

  Future<String> getApiKey(AiProvider provider) async {
    final prefs = await SharedPreferences.getInstance();
    final val = prefs.getString(_keyPref(provider));
    if (val != null && val.trim().isNotEmpty) return val.trim();
    if (provider == AiProvider.gemini) {
      return (prefs.getString(_prefLegacyGeminiKey) ?? '').trim();
    }
    return '';
  }

  Future<void> saveApiKey(AiProvider provider, String key) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      await prefs.remove(_keyPref(provider));
      if (provider == AiProvider.gemini) {
        await prefs.remove(_prefLegacyGeminiKey);
      }
    } else {
      await prefs.setString(_keyPref(provider), trimmed);
      if (provider == AiProvider.gemini) {
        await prefs.setString(_prefLegacyGeminiKey, trimmed);
      }
    }
  }

  Future<String> getModel(AiProvider provider) async {
    final prefs = await SharedPreferences.getInstance();
    final val = prefs.getString(_modelPref(provider));
    if (val != null && val.trim().isNotEmpty) return val.trim();
    if (provider == AiProvider.gemini) {
      final manual = await GeminiModelService().getManualModel();
      if (manual != null && manual.trim().isNotEmpty) return manual.trim();
    }
    return provider.defaultModel;
  }

  Future<void> saveModel(AiProvider provider, String? model) async {
    final prefs = await SharedPreferences.getInstance();
    if (model == null || model.trim().isEmpty) {
      await prefs.remove(_modelPref(provider));
      if (provider == AiProvider.gemini) {
        await GeminiModelService().setManualModel(null);
      }
    } else {
      await prefs.setString(_modelPref(provider), model.trim());
      if (provider == AiProvider.gemini) {
        await GeminiModelService().setManualModel(model.trim());
      }
    }
  }

  Future<String> getCustomBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final val = prefs.getString(_prefCustomBaseUrl)?.trim();
    return (val != null && val.isNotEmpty) ? val : AiProvider.custom.defaultBaseUrl;
  }

  Future<void> saveCustomBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCustomBaseUrl, url.trim());
  }

  Future<String> getActiveEndpointSummary() async {
    final p = await getSelectedProvider();
    final key = await getApiKey(p);
    if (p.requiresApiKey && key.isEmpty) {
      return 'Offline NLP (No API key set)';
    }
    final model = await getModel(p);
    return '${p.name.toUpperCase()} • $model';
  }

  Future<bool> hasConfiguredAi() async {
    final p = await getSelectedProvider();
    if (!p.requiresApiKey) return true;
    final key = await getApiKey(p);
    return key.isNotEmpty;
  }

  /// Discovers available models from the selected provider.
  Future<List<String>> fetchAvailableModels(
    AiProvider provider, {
    String? apiKeyOverride,
    String? baseUrlOverride,
  }) async {
    final key = (apiKeyOverride ?? await getApiKey(provider)).trim();
    if (provider == AiProvider.gemini) {
      if (key.isEmpty) return [provider.defaultModel];
      final found = await GeminiModelService().discoverBestFreeModels(key, forceRefresh: true);
      return found.isNotEmpty ? found.map((m) => m.id).toList() : [provider.defaultModel];
    }

    final baseUrl = (provider == AiProvider.custom
            ? (baseUrlOverride ?? await getCustomBaseUrl())
            : provider.defaultBaseUrl)
        .replaceAll(RegExp(r'/+$'), '');

    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (key.isNotEmpty) 'Authorization': 'Bearer $key',
      };
      final response = await http
          .get(Uri.parse('$baseUrl/models'), headers: headers)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final list = (decoded is Map && decoded['data'] is List) ? decoded['data'] as List : const [];
        final ids = list
            .whereType<Map>()
            .map((m) => (m['id'] ?? '').toString().trim())
            .where((id) => id.isNotEmpty)
            .toList();
        if (provider == AiProvider.openrouter) {
          // Put free models first for convenience
          ids.sort((a, b) {
            final aFree = a.contains(':free') ? 0 : 1;
            final bFree = b.contains(':free') ? 0 : 1;
            if (aFree != bFree) return aFree.compareTo(bFree);
            return a.compareTo(b);
          });
        } else {
          ids.sort();
        }
        if (ids.isNotEmpty) return ids;
      }
    } catch (e) {
      debugPrint('Model discovery warning for ${provider.name}: $e');
    }
    return [provider.defaultModel];
  }

  /// Sends a lightweight JSON test prompt to confirm key + model work.
  Future<String> testConnection({
    required AiProvider provider,
    required String apiKey,
    required String model,
    String? customBaseUrl,
  }) async {
    try {
      final res = await generateJson(
        'Respond ONLY with valid JSON: {"status":"ok"}',
        providerOverride: provider,
        apiKeyOverride: apiKey,
        modelOverride: model,
        baseUrlOverride: customBaseUrl,
      );
      if (res != null) {
        return 'Connected! (${res.provider.name.toUpperCase()} • ${res.usedModel})';
      }
      return 'No response returned. Check model name and API key.';
    } catch (e) {
      return 'Error: $e';
    }
  }

  /// Calls the configured AI provider and parses a JSON object response.
  /// Returns `null` if no API key is configured for a key-required provider.
  Future<AiGenerationResult?> generateJson(
    String prompt, {
    AiProvider? providerOverride,
    String? apiKeyOverride,
    String? modelOverride,
    String? baseUrlOverride,
  }) async {
    final provider = providerOverride ?? await getSelectedProvider();
    final apiKey = (apiKeyOverride ?? await getApiKey(provider)).trim();
    if (provider.requiresApiKey && apiKey.isEmpty) return null;

    if (provider == AiProvider.gemini) {
      final candidates = modelOverride != null && modelOverride.trim().isNotEmpty
          ? [modelOverride.trim()]
          : await GeminiModelService().getCandidateModelIds(apiKey);
      return _callGemini(prompt, apiKey, candidates);
    }

    final baseUrl = (provider == AiProvider.custom
            ? (baseUrlOverride ?? await getCustomBaseUrl())
            : provider.defaultBaseUrl)
        .replaceAll(RegExp(r'/+$'), '');
    final model = (modelOverride != null && modelOverride.trim().isNotEmpty)
        ? modelOverride.trim()
        : await getModel(provider);

    return _callOpenAiCompatible(
      provider: provider,
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: model,
      prompt: prompt,
    );
  }

  Future<AiGenerationResult?> _callGemini(
    String prompt,
    String apiKey,
    List<String> models,
  ) async {
    String? lastError;
    for (final model in models) {
      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
      );
      final response = await http
          .post(
            url,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt}
                  ]
                }
              ],
              'generationConfig': {
                'responseMimeType': 'application/json',
                'temperature': 0.1,
              },
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text = data['candidates']?[0]?['content']?['parts']?[0]?['text']?.toString();
        if (text != null && text.isNotEmpty) {
          final parsed = _extractJsonObject(text);
          if (parsed != null) {
            await GeminiModelService().markModelWorking(model);
            return AiGenerationResult(json: parsed, usedModel: model, provider: AiProvider.gemini);
          }
        }
      } else {
        lastError = 'HTTP ${response.statusCode}: ${_shortError(response.body)}';
        debugPrint('Gemini model $model failed: $lastError');
      }
    }
    throw Exception(lastError ?? 'Gemini request failed.');
  }

  Future<AiGenerationResult?> _callOpenAiCompatible({
    required AiProvider provider,
    required String baseUrl,
    required String apiKey,
    required String model,
    required String prompt,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
      if (provider == AiProvider.openrouter) 'HTTP-Referer': 'https://assetpulse-pro.web.app',
      if (provider == AiProvider.openrouter) 'X-Title': 'AssetPulse Pro',
    };

    final body = <String, dynamic>{
      'model': model,
      'temperature': 0.1,
      'messages': [
        {
          'role': 'system',
          'content': 'You are an expert industrial maintenance AI. Respond with valid JSON only, no markdown fences.',
        },
        {
          'role': 'user',
          'content': prompt,
        },
      ],
    };

    final response = await http
        .post(
          Uri.parse('$baseUrl/chat/completions'),
          headers: headers,
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 25));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final text = data['choices']?[0]?['message']?['content']?.toString();
      if (text != null && text.isNotEmpty) {
        final parsed = _extractJsonObject(text);
        if (parsed != null) {
          return AiGenerationResult(json: parsed, usedModel: model, provider: provider);
        }
      }
      throw Exception('Response did not contain valid JSON.');
    }

    throw Exception('HTTP ${response.statusCode}: ${_shortError(response.body)}');
  }

  Map<String, dynamic>? _extractJsonObject(String raw) {
    var cleaned = raw.trim();
    cleaned = cleaned.replaceAll('```json', '').replaceAll('```', '').trim();
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      final start = cleaned.indexOf('{');
      final end = cleaned.lastIndexOf('}');
      if (start >= 0 && end > start) {
        final sub = cleaned.substring(start, end + 1);
        final decoded = jsonDecode(sub);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    }
    return null;
  }

  String _shortError(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        final err = decoded['error'];
        if (err is Map && err['message'] != null) return err['message'].toString();
        if (err is String) return err;
      }
    } catch (_) {}
    return body.length > 160 ? '${body.substring(0, 160)}...' : body;
  }
}
