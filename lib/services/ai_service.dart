import 'dart:async' show TimeoutException;
import 'dart:io';
import 'package:flutter/foundation.dart'
    show debugPrint, kIsWeb, visibleForTesting;
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart' show getTemporaryDirectory;
import 'dart:typed_data';
import 'dart:convert';
import '../models/ai_runtime_config_model.dart';
import '../models/receipt_info.dart';
import '../models/financial_forecast_result.dart';
import '../models/monthly_financial_plan.dart';
import '../config/api_keys.dart';
import '../utils/formatters.dart';
import 'ai_prompt_builder.dart';
import '../l10n/app_localizations.dart';

/// ============================================================
/// AI SERVICE
/// Gọi Gemini API để phân tích chi tiêu, dự đoán, chatbot tài chính
///
/// LƯU Ý BẢO MẬT & KIẾN TRÚC SDK:
/// 1. Gói `google_generative_ai` hiện được giữ cho tương thích ngược nhưng đã
///    ở trạng thái deprecated; lộ trình sản phẩm là di trú sang `firebase_ai`
///    (Firebase AI Logic) kết hợp Firebase App Check hoặc Cloud Functions Proxy.
/// 2. Gọi trực tiếp Gemini từ client trên bản demo/khóa luận có rủi ro lộ API key
///    trong binary client. Tuyệt đối KHÔNG lưu hoặc truyền Gemini API Key qua
///    Firestore / Admin Web Config.
/// ============================================================
class AiService {
  // Danh sách model dự phòng mặc định khi chưa có cấu hình động
  static const List<String> _defaultModelFallbackChain = [
    'gemini-3.5-flash', // model chính, đã xác nhận hoạt động qua Bước 1
    'gemini-3.5-flash-lite', // dự phòng 1
    'gemini-3.6-flash', // dự phòng 2
    'gemini-flash-latest', // dự phòng 3
  ];

  // ============================================================
  // TẦNG DỰ PHÒNG 2 (CLOUD MIỄN PHÍ KHÁC HÃNG: GROQ & OPENROUTER)
  // Tự động kích hoạt khi toàn bộ chuỗi Gemini quá tải (503/429/Timeout)
  // ============================================================
  static final Uri _groqChatCompletionsUri =
      Uri.parse('https://api.groq.com/openai/v1/chat/completions');
  static final Uri _openRouterChatCompletionsUri =
      Uri.parse('https://openrouter.ai/api/v1/chat/completions');

  static const List<String> _groqVisionFallbackModels = [
    'meta-llama/llama-4-scout-17b-16e-instruct',
    'meta-llama/llama-4-maverick-17b-128e-instruct',
  ];

  static const List<String> _groqTextFallbackModels = [
    'llama-3.3-70b-versatile',
    'llama-3.1-8b-instant',
  ];

  static const List<String> _openRouterVisionFallbackModels = [
    'google/gemma-3-27b-it:free',
    'qwen/qwen2.5-vl-32b-instruct:free',
  ];

  static const List<String> _openRouterTextFallbackModels = [
    'google/gemma-3-27b-it:free',
    'meta-llama/llama-3.3-70b-instruct:free',
  ];

  /// Kiểm tra API key đã được điền thực tế (không rỗng và không phải chuỗi placeholder `YOUR_...`)
  @visibleForTesting
  static bool isUsableApiKey(String? key) {
    if (key == null) return false;
    final trimmed = key.trim();
    return trimmed.isNotEmpty && !trimmed.startsWith('YOUR_');
  }

  final AiRuntimeConfig? _runtimeConfigOverride;
  final List<FinancialKnowledgeArticle>? _knowledgeArticlesOverride;
  final Future<String?> Function(
    String modelName,
    List<Content> content,
    double temperature,
  )? _contentGeneratorOverride;
  final Stream<String> Function(
    String modelName,
    List<Content> content,
    double temperature,
  )? _streamGeneratorOverride;
  final Future<String?> Function(
    String providerName,
    String modelName,
    List<Content> content,
    bool includeImages,
  )? _externalProviderGeneratorOverride;
  final Future<String?> Function(Uint8List imageBytes)? _onDeviceOcrOverride;
  final String? _groqApiKeyOverride;
  final String? _openRouterApiKeyOverride;

  final List<Content> _chatHistory = [];
  String _lastModelUsed = '';

  AiService({
    AiRuntimeConfig? runtimeConfigOverride,
    List<FinancialKnowledgeArticle>? knowledgeArticlesOverride,
    bool allowMissingApiKeyForTest = false,
    Future<String?> Function(
      String modelName,
      List<Content> content,
      double temperature,
    )? contentGeneratorOverride,
    Stream<String> Function(
      String modelName,
      List<Content> content,
      double temperature,
    )? streamGeneratorOverride,
    @visibleForTesting
    Future<String?> Function(
      String providerName,
      String modelName,
      List<Content> content,
      bool includeImages,
    )? externalProviderGeneratorOverride,
    @visibleForTesting
    Future<String?> Function(Uint8List imageBytes)? onDeviceOcrOverride,
    @visibleForTesting String? groqApiKeyOverride,
    @visibleForTesting String? openRouterApiKeyOverride,
  })  : _runtimeConfigOverride = runtimeConfigOverride,
        _knowledgeArticlesOverride = knowledgeArticlesOverride,
        _contentGeneratorOverride = contentGeneratorOverride,
        _streamGeneratorOverride = streamGeneratorOverride,
        _externalProviderGeneratorOverride = externalProviderGeneratorOverride,
        _onDeviceOcrOverride = onDeviceOcrOverride,
        _groqApiKeyOverride = groqApiKeyOverride,
        _openRouterApiKeyOverride = openRouterApiKeyOverride {
    debugPrint('🔧 Model fallback chain: $effectiveModelChain');
    final hasAnyProviderKey = isUsableApiKey(geminiApiKey) ||
        isUsableApiKey(_groqApiKeyOverride ?? groqApiKey) ||
        isUsableApiKey(_openRouterApiKeyOverride ?? openRouterApiKey);
    if (!allowMissingApiKeyForTest &&
        _contentGeneratorOverride == null &&
        _streamGeneratorOverride == null &&
        _externalProviderGeneratorOverride == null &&
        !hasAnyProviderKey) {
      throw Exception(
          AppLocalizations.tr('svc_ai_no_api_key'));
    }
  }

  /// Cấu hình AI Runtime hiệu lực (ưu tiên override trong Test, mặc định dùng hằng số chuẩn cố định)
  AiRuntimeConfig get effectiveRuntimeConfig =>
      _runtimeConfigOverride ?? AiRuntimeConfig.defaults();

  /// Chuỗi model thực thi hiệu lực (Primary + Fallbacks từ AiRuntimeConfig, luôn thuộc Whitelist)
  List<String> get effectiveModelChain {
    final chain = effectiveRuntimeConfig.effectiveModelChain;
    return chain.isNotEmpty ? chain : _defaultModelFallbackChain;
  }

  /// Model thực tế đã trả lời thành công ở lần gọi gần nhất (phục vụ gắn metadata cho AI Feedback Report & Sandbox)
  String get lastModelUsed =>
      _lastModelUsed.isNotEmpty ? _lastModelUsed : effectiveModelChain.first;

  /// Số lượng phần tử hiện tại trong bộ nhớ lịch sử hội thoại (bao gồm System Prompt ở index 0)
  int get chatHistoryLength => _chatHistory.length;

  /// Ảnh chụp lịch sử hội thoại hiện tại phục vụ kiểm thử (không cho phép sửa trực tiếp)
  @visibleForTesting
  List<Content> get chatHistorySnapshot => List<Content>.unmodifiable(_chatHistory);

  /// Xóa câu hỏi user vừa đẩy vào ở lượt hiện tại nếu gọi API thất bại (tránh trùng lặp khi bấm Thử lại)
  void _rollbackLastUserTurn(String userQuestion) {
    if (_chatHistory.length <= 1) return;
    final last = _chatHistory.last;
    final isCurrentUserTurn = last.role != 'model' &&
        last.parts.length == 1 &&
        last.parts.first is TextPart &&
        (last.parts.first as TextPart).text == userQuestion;
    if (isCurrentUserTurn) {
      _chatHistory.removeLast();
    }
  }

  /// Nhận diện lỗi do MẤT MẠNG (khác với lỗi riêng của 1 model AI).
  /// Khi gặp lỗi loại này, thử tiếp các model dự phòng khác là vô nghĩa
  /// (vì tất cả đều cần mạng để gọi API) — nên phải dừng ngay, không lãng
  /// phí thời gian chờ của người dùng.
  bool _isNetworkError(Object e) {
    if (e is SocketException) return true;
    final msg = e.toString().toLowerCase();
    return msg.contains('failed host lookup') ||
        msg.contains('no address associated') ||
        msg.contains('network is unreachable') ||
        msg.contains('connection refused') ||
        msg.contains('connection reset') ||
        msg.contains('software caused connection abort');
  }

  /// Kiểm tra 1 exception có phải là lỗi "mất mạng" do _generateWithFallback
  /// ném ra hay không — dùng ở tầng UI để hiển thị đúng thông báo.
  static bool isNoNetworkException(Object e) {
    return e.toString().contains('NO_NETWORK');
  }

  /// Nhận diện lỗi quá tải / phản hồi chậm từ máy chủ AI (503, 429, TimeoutException)
  static bool _isTransientServerBusy(Object e) {
    if (e is TimeoutException) return true;
    final msg = e.toString().toLowerCase();
    return msg.contains('ai_server_busy') ||
        msg.contains('timeoutexception') ||
        msg.contains('[503]') ||
        msg.contains('status: 503') ||
        msg.contains(' 503 ') ||
        msg.contains('unavailable') ||
        msg.contains('high demand') ||
        msg.contains('[429]') ||
        msg.contains('resource_exhausted') ||
        msg.contains('overloaded');
  }

  /// Kiểm tra 1 exception có phải là lỗi quá tải tạm thời từ máy chủ Gemini hay không.
  static bool isServerBusyException(Object e) {
    return _isTransientServerBusy(e);
  }

  /// Xác định thinkingLevel phù hợp theo từng thế hệ model để tránh độ trễ quá cao (>24s)
  /// ở các model mặc định thinking `MEDIUM` (3.6, 3.8).
  @visibleForTesting
  static String? recommendedThinkingLevel(
    String modelName, {
    bool preferMinimal = false,
  }) {
    final lower = modelName.toLowerCase();
    if (lower.contains('flash-latest') || lower.startsWith('gemini-2.')) {
      return null;
    }
    if (lower.contains('3.5-flash-lite') ||
        lower.contains('3.1-flash-lite') ||
        lower.contains('3.6-flash') ||
        lower.contains('3-flash-preview')) {
      return preferMinimal ? 'MINIMAL' : 'LOW';
    }
    if (lower.startsWith('gemini-3') || lower.startsWith('gemini-4')) {
      return 'LOW';
    }
    return null;
  }

  /// Gemini 3.6+ và 4.x đã deprecate `temperature` (API bỏ qua hoặc cảnh báo).
  @visibleForTesting
  static bool supportsLegacySamplingTemperature(String modelName) {
    final lower = modelName.toLowerCase();
    return lower.startsWith('gemini-2.') || lower.contains('flash-latest');
  }

  /// Tạo payload REST `generateContent` chuẩn, hỗ trợ `thinkingConfig` và multimodal inlineData.
  @visibleForTesting
  static Map<String, dynamic> buildGenerateContentRestBody({
    required String modelName,
    required List<Content> contents,
    double? temperature,
    String? responseMimeType,
    bool preferMinimalThinking = false,
  }) {
    final serializedContents = contents.map((c) {
      final partsJson = <Map<String, dynamic>>[];
      for (final p in c.parts) {
        if (p is TextPart) {
          partsJson.add({'text': p.text});
        } else if (p is DataPart) {
          partsJson.add({
            'inlineData': {
              'mimeType': p.mimeType,
              'data': base64Encode(p.bytes),
            },
          });
        }
      }
      return {
        'role': c.role ?? 'user',
        'parts': partsJson,
      };
    }).toList();

    final genConfig = <String, dynamic>{};
    if (responseMimeType != null && responseMimeType.isNotEmpty) {
      genConfig['responseMimeType'] = responseMimeType;
    }
    if (temperature != null && supportsLegacySamplingTemperature(modelName)) {
      genConfig['temperature'] = temperature;
    }
    final thinkingLevel = recommendedThinkingLevel(
      modelName,
      preferMinimal: preferMinimalThinking,
    );
    if (thinkingLevel != null) {
      genConfig['thinkingConfig'] = {'thinkingLevel': thinkingLevel};
    }

    return {
      'contents': serializedContents,
      if (genConfig.isNotEmpty) 'generationConfig': genConfig,
    };
  }

  Future<String> _callGeminiRestGenerateContent({
    required String modelName,
    required List<Content> contents,
    required double temperature,
    String? responseMimeType,
    bool preferMinimalThinking = false,
    required Duration timeout,
  }) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$modelName:generateContent',
    );
    final body = buildGenerateContentRestBody(
      modelName: modelName,
      contents: contents,
      temperature: temperature,
      responseMimeType: responseMimeType,
      preferMinimalThinking: preferMinimalThinking,
    );

    final res = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': geminiApiKey,
          },
          body: jsonEncode(body),
        )
        .timeout(timeout);

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('GenerativeAIException: Server Error [${res.statusCode}]: ${res.body}');
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('INVALID_GEMINI_RESPONSE_BODY');
    }
    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const FormatException('EMPTY_GEMINI_CANDIDATES');
    }
    final firstCandidate = candidates.first;
    final contentMap = firstCandidate is Map ? firstCandidate['content'] : null;
    final parts = contentMap is Map ? contentMap['parts'] : null;
    if (parts is! List) return '';

    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map && part['thought'] != true && part['text'] is String) {
        buffer.write(part['text'] as String);
      }
    }
    return buffer.toString();
  }

  /// Tạo payload chuẩn OpenAI-compatible Chat Completions (dùng chung cho Groq Cloud & OpenRouter)
  @visibleForTesting
  static Map<String, dynamic> buildOpenAiCompatibleChatBody({
    required String modelName,
    required List<Content> contents,
    double? temperature,
    String? responseMimeType,
    bool includeImages = true,
  }) {
    final messages = <Map<String, dynamic>>[];
    bool containsJsonKeyword = false;

    for (final c in contents) {
      final role = c.role == 'model' ? 'assistant' : 'user';
      final textBuffer = StringBuffer();
      final multimodalParts = <Map<String, dynamic>>[];
      bool hasImageInMessage = false;

      for (final p in c.parts) {
        if (p is TextPart && p.text.isNotEmpty) {
          if (textBuffer.isNotEmpty) textBuffer.writeln();
          textBuffer.write(p.text);
          if (p.text.toLowerCase().contains('json')) {
            containsJsonKeyword = true;
          }
          multimodalParts.add({'type': 'text', 'text': p.text});
        } else if (includeImages && p is DataPart) {
          hasImageInMessage = true;
          multimodalParts.add({
            'type': 'image_url',
            'image_url': {
              'url': 'data:${p.mimeType};base64,${base64Encode(p.bytes)}',
            },
          });
        }
      }

      if (hasImageInMessage) {
        messages.add({
          'role': role,
          'content': multimodalParts,
        });
      } else {
        final plainText = textBuffer.toString();
        if (plainText.isNotEmpty) {
          messages.add({
            'role': role,
            'content': plainText,
          });
        }
      }
    }

    final wantsJson = responseMimeType == 'application/json';
    if (wantsJson && !containsJsonKeyword) {
      messages.insert(0, {
        'role': 'system',
        'content': 'Respond strictly with a valid JSON object.',
      });
    }

    return {
      'model': modelName,
      'messages': messages,
      if (temperature != null) 'temperature': temperature,
      if (wantsJson) 'response_format': {'type': 'json_object'},
    };
  }

  Future<String> _callOpenAiCompatibleChatCompletions({
    required Uri endpoint,
    required String apiKey,
    required String providerLabel,
    required String modelName,
    required List<Content> contents,
    required double temperature,
    String? responseMimeType,
    required bool includeImages,
    required Duration timeout,
    Map<String, String>? extraHeaders,
  }) async {
    final body = buildOpenAiCompatibleChatBody(
      modelName: modelName,
      contents: contents,
      temperature: temperature,
      responseMimeType: responseMimeType,
      includeImages: includeImages,
    );

    final res = await http
        .post(
          endpoint,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${apiKey.trim()}',
            ...?extraHeaders,
          },
          body: jsonEncode(body),
        )
        .timeout(timeout);

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
          '$providerLabel Server Error [${res.statusCode}]: ${res.body}');
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw FormatException('INVALID_${providerLabel}_RESPONSE_BODY');
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw FormatException('EMPTY_${providerLabel}_CHOICES');
    }
    final firstChoice = choices.first;
    final message = firstChoice is Map ? firstChoice['message'] : null;
    final contentField = message is Map ? message['content'] : null;
    if (contentField is String) {
      return contentField;
    }
    if (contentField is List) {
      final buf = StringBuffer();
      for (final item in contentField) {
        if (item is Map && item['text'] is String) {
          buf.write(item['text'] as String);
        }
      }
      return buf.toString();
    }
    return '';
  }

  static bool _contentsContainImage(List<Content> contents) {
    for (final c in contents) {
      for (final p in c.parts) {
        if (p is DataPart) return true;
      }
    }
    return false;
  }

  Future<GenerateContentResponse?> _tryExternalProviderFallback({
    required String providerId,
    required Uri endpoint,
    required String apiKey,
    required List<({String model, bool includeImages})> candidates,
    required List<Content> content,
    required double effectiveTemp,
    required String? responseMimeType,
    required bool Function(String text)? responseValidator,
    required Duration timeout,
    required void Function(Object error, bool isBusy) onAttemptError,
    Map<String, String>? extraHeaders,
  }) async {
    final extOverride = _externalProviderGeneratorOverride;
    for (final candidate in candidates) {
      try {
        debugPrint(
            '🚀 Đang gọi dự phòng [$providerId] với model: ${candidate.model} (includeImages: ${candidate.includeImages})');
        final String text;
        if (extOverride != null) {
          text = await extOverride(
                providerId,
                candidate.model,
                content,
                candidate.includeImages,
              ) ??
              '';
        } else {
          text = await _callOpenAiCompatibleChatCompletions(
            endpoint: endpoint,
            apiKey: apiKey,
            providerLabel: providerId.toUpperCase(),
            modelName: candidate.model,
            contents: content,
            temperature: effectiveTemp,
            responseMimeType: responseMimeType,
            includeImages: candidate.includeImages,
            timeout: timeout,
            extraHeaders: extraHeaders,
          );
        }
        if (responseValidator != null && !responseValidator(text)) {
          throw const FormatException('INVALID_STRUCTURED_RESPONSE');
        }
        _lastModelUsed = '$providerId/${candidate.model}';
        return GenerateContentResponse([
          Candidate(
            Content.model([TextPart(text)]),
            null,
            null,
            null,
            null,
          ),
        ], null);
      } catch (e) {
        if (_isNetworkError(e)) {
          debugPrint(
              '⚠️ Phát hiện lỗi mất mạng khi gọi [$providerId] "${candidate.model}": $e');
          throw Exception('NO_NETWORK');
        }
        onAttemptError(e, _isTransientServerBusy(e));
        debugPrint(
            '⚠️ Dự phòng [$providerId] "${candidate.model}" thất bại: $e — thử model tiếp theo...');
      }
    }
    return null;
  }

  // Hàm helper gọi generateContent có tự động thử model dự phòng (Gemini -> Groq -> OpenRouter)
  Future<GenerateContentResponse> _generateWithFallback(
    List<Content> content, {
    double? temperatureOverride,
    String? responseMimeType,
    bool Function(String text)? responseValidator,
    Duration timeout = const Duration(seconds: 28),
    List<String>? modelChainOverride,
    bool preferMinimalThinking = false,
    bool allowTextFallbackOnMultimodal = false,
  }) async {
    final cfg = effectiveRuntimeConfig;
    if (!cfg.isEnabled) {
      throw Exception('AI_FEATURES_DISABLED');
    }
    final chain = modelChainOverride ?? effectiveModelChain;
    final effectiveTemp = (temperatureOverride ?? cfg.temperature).clamp(
      AiRuntimeConfig.kMinTemperature,
      AiRuntimeConfig.kMaxTemperature,
    );
    final customGen = _contentGeneratorOverride;

    Exception? lastError;
    int totalAttempts = 0;
    int busyErrorCount = 0;

    // ------------------------------------------------------------
    // TẦNG 1: GEMINI API (PRIMARY + FALLBACK CHAIN)
    // ------------------------------------------------------------
    final canCallGemini = customGen != null || isUsableApiKey(geminiApiKey);
    if (canCallGemini) {
      for (final modelName in chain) {
        totalAttempts++;
        try {
          debugPrint(
              '🚀 Đang gọi Gemini với model: $modelName (temp: $effectiveTemp)');
          if (customGen != null) {
            final text = await customGen(
              modelName,
              content,
              effectiveTemp,
            );
            if (responseValidator != null && !responseValidator(text ?? '')) {
              throw const FormatException('INVALID_STRUCTURED_RESPONSE');
            }
            _lastModelUsed = modelName;
            return GenerateContentResponse([
              Candidate(
                Content.model([TextPart(text ?? '')]),
                null,
                null,
                null,
                null,
              ),
            ], null);
          }

          final text = await _callGeminiRestGenerateContent(
            modelName: modelName,
            contents: content,
            temperature: effectiveTemp,
            responseMimeType: responseMimeType,
            preferMinimalThinking: preferMinimalThinking,
            timeout: timeout,
          );
          if (responseValidator != null && !responseValidator(text)) {
            throw const FormatException('INVALID_STRUCTURED_RESPONSE');
          }
          _lastModelUsed = modelName;
          return GenerateContentResponse([
            Candidate(
              Content.model([TextPart(text)]),
              null,
              null,
              null,
              null,
            ),
          ], null);
        } catch (e) {
          if (_isNetworkError(e)) {
            debugPrint(
                '⚠️ Phát hiện lỗi mất mạng khi gọi model "$modelName" — dừng ngay, không thử model dự phòng khác: $e');
            throw Exception('NO_NETWORK');
          }
          if (_isTransientServerBusy(e)) {
            busyErrorCount++;
          }
          lastError = e is Exception ? e : Exception(e.toString());
          debugPrint(
              '⚠️ Model "$modelName" thất bại: $e — thử model dự phòng tiếp theo...');
          continue;
        }
      }
    }

    // ------------------------------------------------------------
    // TẦNG 2A: GROQ CLOUD (MIỄN PHÍ - TỐC ĐỘ LPU SIÊU NHANH)
    // ------------------------------------------------------------
    final hasImage = _contentsContainImage(content);
    final effectiveGroqKey = _groqApiKeyOverride ?? groqApiKey;
    if (isUsableApiKey(effectiveGroqKey)) {
      final groqCandidates = <({String model, bool includeImages})>[
        if (hasImage)
          for (final m in _groqVisionFallbackModels)
            (model: m, includeImages: true),
        if (!hasImage)
          for (final m in _groqTextFallbackModels)
            (model: m, includeImages: false)
        else if (allowTextFallbackOnMultimodal)
          (model: _groqTextFallbackModels.first, includeImages: false),
      ];

      final groqResult = await _tryExternalProviderFallback(
        providerId: 'groq',
        endpoint: _groqChatCompletionsUri,
        apiKey: effectiveGroqKey,
        candidates: groqCandidates,
        content: content,
        effectiveTemp: effectiveTemp,
        responseMimeType: responseMimeType,
        responseValidator: responseValidator,
        timeout: const Duration(seconds: 22),
        onAttemptError: (e, isBusy) {
          totalAttempts++;
          if (isBusy) busyErrorCount++;
          lastError = e is Exception ? e : Exception(e.toString());
        },
      );
      if (groqResult != null) return groqResult;
    }

    // ------------------------------------------------------------
    // TẦNG 2B: OPENROUTER (:free MODELS DỰ PHÒNG BỔ SUNG)
    // ------------------------------------------------------------
    final effectiveOpenRouterKey =
        _openRouterApiKeyOverride ?? openRouterApiKey;
    if (isUsableApiKey(effectiveOpenRouterKey)) {
      final openRouterCandidates = <({String model, bool includeImages})>[
        if (hasImage)
          for (final m in _openRouterVisionFallbackModels)
            (model: m, includeImages: true),
        if (!hasImage)
          for (final m in _openRouterTextFallbackModels)
            (model: m, includeImages: false)
        else if (allowTextFallbackOnMultimodal)
          (model: 'meta-llama/llama-3.3-70b-instruct:free', includeImages: false),
      ];

      final openRouterResult = await _tryExternalProviderFallback(
        providerId: 'openrouter',
        endpoint: _openRouterChatCompletionsUri,
        apiKey: effectiveOpenRouterKey,
        candidates: openRouterCandidates,
        content: content,
        effectiveTemp: effectiveTemp,
        responseMimeType: responseMimeType,
        responseValidator: responseValidator,
        timeout: const Duration(seconds: 26),
        extraHeaders: const {
          'X-Title': 'Finance AI App',
        },
        onAttemptError: (e, isBusy) {
          totalAttempts++;
          if (isBusy) busyErrorCount++;
          lastError = e is Exception ? e : Exception(e.toString());
        },
      );
      if (openRouterResult != null) return openRouterResult;
    }

    if (busyErrorCount == totalAttempts && busyErrorCount > 0) {
      throw Exception('AI_SERVER_BUSY: ${lastError ?? "Server overloaded"}');
    }
    throw lastError ?? Exception(AppLocalizations.tr('svc_ai_all_failed'));
  }

  /// AI 4: Lập kế hoạch tiết kiệm có gắn ngữ cảnh thu nhập & chi tiêu thực tế
  Future<String> generateSavingPlan({
    required String goalName,
    required double targetAmount,
    required int months,
    double savedAmount = 0,
    double? monthlyIncome,
    double? monthlyExpense,
    List<String>? flexibleCategorySummaries,
  }) async {
    final remaining = (targetAmount - savedAmount).clamp(0.0, double.infinity);
    final safeMonths = months <= 0 ? 1 : months;
    final monthlyRequired = remaining / safeMonths;
    final prompt = AiPromptBuilder.buildSavingPlanPrompt(
      goalName: goalName,
      targetAmount: targetAmount,
      months: months,
      savedAmount: savedAmount,
      monthlyIncome: monthlyIncome,
      monthlyExpense: monthlyExpense,
      flexibleCategorySummaries: flexibleCategorySummaries,
      runtimeConfig: effectiveRuntimeConfig,
    );
    final response = await _generateWithFallback([Content.text(prompt)]);
    return response.text != null
        ? AiPromptBuilder.formatCurrencyNumbersInText(response.text!)
        : AppLocalizations.tr('svc_ai_save_plan_fb', params: {
            'amount': AppFormatters.number(monthlyRequired),
            'goal': goalName,
          });
  }

  /// AI 5: Chatbot tài chính - Trợ lý AI tài chính cá nhân dựa trên dữ liệu định lượng
  Future<String> chatWithFinancialData({
    required String userQuestion,
    required String contextData, // Dữ liệu tài chính định lượng tổng hợp từ Firestore
  }) async {
    _syncSystemPromptAndHistory(contextData, userQuestion);
    try {
      final response = await _generateWithFallback(_chatHistory);
      final formatted = response.text != null
          ? AiPromptBuilder.formatCurrencyNumbersInText(response.text!)
          : null;
      if (formatted != null) {
        _chatHistory.add(Content.model([TextPart(formatted)]));
      }
      return formatted ?? AppLocalizations.tr('svc_ai_cant_answer');
    } catch (e) {
      // Xóa câu hỏi user vừa thêm để người dùng bấm Thử lại không bị gửi trùng 2 lần
      _rollbackLastUserTurn(userQuestion);
      rethrow;
    }
  }

  /// AI 5 (Stream): Trợ lý AI tài chính cá nhân phản hồi dạng dòng (Stream) giảm độ trễ hiển thị.
  /// - [onStreamReset] được gọi khi model trước đã phát một phần nội dung nhưng bị đứt giữa chừng
  ///   và chuyển sang model dự phòng / fallback non-streaming, giúp UI reset sạch buffer tránh nối chữ.
  Stream<String> chatWithFinancialDataStream({
    required String userQuestion,
    required String contextData,
    void Function()? onStreamReset,
  }) async* {
    final cfg = effectiveRuntimeConfig;
    if (!cfg.isEnabled) {
      throw Exception('AI_FEATURES_DISABLED');
    }

    _syncSystemPromptAndHistory(contextData, userQuestion);

    final accumulatedText = StringBuffer();
    bool streamSucceeded = false;
    Exception? lastError;
    final chain = effectiveModelChain;
    final effectiveTemp = cfg.temperature.clamp(
      AiRuntimeConfig.kMinTemperature,
      AiRuntimeConfig.kMaxTemperature,
    );
    final customGen = _contentGeneratorOverride;
    final customStreamGen = _streamGeneratorOverride;
    final canStreamGemini = customStreamGen != null ||
        customGen != null ||
        isUsableApiKey(geminiApiKey);

    try {
      if (canStreamGemini) {
        for (final modelName in chain) {
          bool emittedInCurrentAttempt = false;
          try {
            debugPrint(
                '🚀 Đang gọi Gemini Stream với model: $modelName (temp: $effectiveTemp)');
            if (customStreamGen != null) {
              await for (final text in customStreamGen(
                modelName,
                _chatHistory,
                effectiveTemp,
              )) {
                if (text.isNotEmpty) {
                  emittedInCurrentAttempt = true;
                  accumulatedText.write(text);
                  yield text;
                }
              }
              _lastModelUsed = modelName;
              streamSucceeded = true;
              break;
            }

            if (customGen != null) {
              final text = await customGen(
                modelName,
                _chatHistory,
                effectiveTemp,
              );
              _lastModelUsed = modelName;
              if (text != null && text.isNotEmpty) {
                emittedInCurrentAttempt = true;
                accumulatedText.write(text);
                yield text;
              }
              streamSucceeded = true;
              break;
            }

            final model = GenerativeModel(
              model: modelName,
              apiKey: geminiApiKey,
              generationConfig: GenerationConfig(temperature: effectiveTemp),
            );
            final stream = model
                .generateContentStream(_chatHistory)
                .timeout(const Duration(seconds: 25));

            await for (final chunk in stream) {
              final text = chunk.text;
              if (text != null && text.isNotEmpty) {
                emittedInCurrentAttempt = true;
                accumulatedText.write(text);
                yield text;
              }
            }
            _lastModelUsed = modelName;
            streamSucceeded = true;
            break;
          } catch (e) {
            if (_isNetworkError(e)) {
              debugPrint(
                  '⚠️ Phát hiện lỗi mất mạng khi gọi stream model "$modelName": $e');
              _rollbackLastUserTurn(userQuestion);
              throw Exception('NO_NETWORK');
            }
            lastError = e is Exception ? e : Exception(e.toString());
            debugPrint(
                '⚠️ Model Stream "$modelName" thất bại: $e — thử fallback tiếp theo...');
            accumulatedText.clear();
            if (emittedInCurrentAttempt) {
              // Báo UI reset sạch buffer trước khi model dự phòng bắt đầu phát lại từ đầu
              onStreamReset?.call();
            }
          }
        }
      }

      // Nếu toàn bộ stream fallback thất bại, thử gọi fallback chuẩn (non-streaming)
      if (!streamSucceeded) {
        try {
          debugPrint('⚠️ Chuyển sang fallback non-streaming cho câu trả lời');
          final response = await _generateWithFallback(_chatHistory);
          final rawFullText =
              response.text ?? AppLocalizations.tr('svc_ai_cant_answer');
          final fullText =
              AiPromptBuilder.formatCurrencyNumbersInText(rawFullText);
          accumulatedText.write(fullText);
          yield fullText;
          streamSucceeded = true;
        } catch (fallbackError) {
          _rollbackLastUserTurn(userQuestion);
          throw lastError ?? fallbackError;
        }
      }

      if (streamSucceeded && accumulatedText.isNotEmpty) {
        final formattedFinal = AiPromptBuilder.formatCurrencyNumbersInText(
          accumulatedText.toString(),
        );
        _chatHistory.add(Content.model([TextPart(formattedFinal)]));
      }
    } finally {
      if (!streamSucceeded) {
        _rollbackLastUserTurn(userQuestion);
      }
    }
  }

  /// Đồng bộ System Prompt định lượng mới nhất và duy trì Sliding Window lịch sử theo cấu hình AiRuntimeConfig
  void _syncSystemPromptAndHistory(String contextData, String userQuestion) {
    final maxMessages =
        effectiveRuntimeConfig.maxChatHistoryMessages.clamp(4, 20);
    if (_chatHistory.isEmpty) {
      _chatHistory.add(Content.text(_buildSystemCfpPrompt(contextData)));
    } else {
      // Cập nhật System Prompt với ngữ cảnh tài chính mới nhất
      _chatHistory[0] = Content.text(_buildSystemCfpPrompt(contextData));
    }
    _chatHistory.add(Content.text(userQuestion));

    // Duy trì sliding window: Giữ index 0 (System Prompt) và tối đa maxMessages tin nhắn gần nhất
    if (_chatHistory.length > maxMessages + 1) {
      _chatHistory.removeRange(1, _chatHistory.length - maxMessages);
    }
  }

  /// Nhận diện định dạng MIME thực tế từ magic bytes của ảnh
  static String _detectImageMimeType(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }

  /// Sắp xếp các dòng text của ML Kit theo hàng ngang (tọa độ Y) và từ trái sang phải (tọa độ X)
  /// để giữ nguyên cấu trúc bảng (Tên món | SL | Đơn giá | Thành tiền) thay vì bị vỡ cột.
  static String _formatMlKitLayoutRows(RecognizedText recognizedText) {
    final allLines = <TextLine>[
      for (final block in recognizedText.blocks) ...block.lines,
    ];
    if (allLines.isEmpty) return recognizedText.text;

    allLines.sort(
      (a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy),
    );

    final rows = <List<TextLine>>[];
    for (final line in allLines) {
      final box = line.boundingBox;
      final centerY = box.center.dy;
      final lineHeight = box.height > 0 ? box.height : 16.0;

      if (rows.isEmpty) {
        rows.add([line]);
        continue;
      }

      final lastRow = rows.last;
      final avgY = lastRow
              .map((l) => l.boundingBox.center.dy)
              .reduce((a, b) => a + b) /
          lastRow.length;
      final avgH = lastRow
              .map((l) => l.boundingBox.height > 0 ? l.boundingBox.height : 16.0)
              .reduce((a, b) => a + b) /
          lastRow.length;
      final threshold = (avgH > lineHeight ? avgH : lineHeight) * 0.55;

      if ((centerY - avgY).abs() <= threshold) {
        lastRow.add(line);
      } else {
        rows.add([line]);
      }
    }

    final buffer = StringBuffer();
    for (final row in rows) {
      row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      final rowText = row
          .map((l) => l.text.trim())
          .where((t) => t.isNotEmpty)
          .join(' | ');
      if (rowText.isNotEmpty) {
        buffer.writeln(rowText);
      }
    }
    final formatted = buffer.toString().trim();
    return formatted.isNotEmpty ? formatted : recognizedText.text;
  }

  /// Kiểm duyệt JSON trả về từ OCR có đúng cấu trúc cơ bản hay không
  bool _isValidReceiptJson(String rawText) {
    try {
      final cleaned = _stripMarkdownCodeFence(rawText);
      if (cleaned.isEmpty) return false;
      final decoded = jsonDecode(cleaned);
      if (decoded is! Map) return false;
      final total = ReceiptInfo.parseAmountValue(decoded['total']);
      final items = decoded['items'];
      final merchant = (decoded['merchant'] ?? '').toString().trim();
      final transferContent =
          (decoded['transferContent'] ?? decoded['transfer_content'] ?? '')
              .toString()
              .trim();
      return total > 0 ||
          (items is List && items.isNotEmpty) ||
          merchant.isNotEmpty ||
          transferContent.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  List<String> _buildOcrModelChain() {
    if (_contentGeneratorOverride != null || _runtimeConfigOverride != null) {
      return effectiveModelChain;
    }
    return const [
      'gemini-3.8-flash',
      'gemini-3.6-flash',
      'gemini-3.5-flash-lite',
      'gemini-3-flash-preview',
      'gemini-flash-latest',
    ];
  }

  /// AI 7: OCR trích xuất thông tin hoá đơn
  /// Kiến trúc dự phòng 3 tầng:
  /// - Tầng 1: ML Kit (on-device OCR sắp theo dòng) + Ảnh gốc + Gemini Multimodal (`thinkingLevel: LOW`)
  /// - Tầng 2: Groq Cloud (Llama 4 Vision / Llama 3.3 70B) & OpenRouter Free Models khi Gemini quá tải
  /// - Tầng 3: Trích xuất cục bộ trực tiếp từ văn bản ML Kit (`ReceiptInfo.fromRawOcrTextFallback`) khi mất mạng / mọi server AI bận
  Future<ReceiptInfo?> extractReceiptInfo(
    Uint8List imageBytes, {
    List<String>? availableCategories,
    DateTime? referenceDate,
  }) async {
    String? rawText;
    try {
      // Bước 1: Thử nhận diện text on-device bằng ML Kit (sắp xếp theo dòng) để làm dữ liệu tham chiếu & dự phòng tầng 3
      rawText = await _recognizeTextOnDevice(imageBytes);

      final hasRawText = rawText != null && rawText.trim().isNotEmpty;
      final prompt = AiPromptBuilder.buildReceiptExtractionPrompt(
        ocrText: rawText,
        runtimeConfig: effectiveRuntimeConfig,
        availableCategories: availableCategories,
        referenceDate: referenceDate,
      );
      final mimeType = _detectImageMimeType(imageBytes);
      final ocrModels = _buildOcrModelChain();

      GenerateContentResponse response;
      try {
        debugPrint(
            '🔧 Gửi kết hợp ảnh hóa đơn ($mimeType) + ML Kit OCR reference (${hasRawText ? "có rawText" : "không có rawText"}) cho AI');
        final content = Content.multi([
          TextPart(prompt),
          DataPart(mimeType, imageBytes),
        ]);
        response = await _generateWithFallback(
          [content],
          temperatureOverride: 0.1,
          responseMimeType: 'application/json',
          responseValidator: _isValidReceiptJson,
          timeout: const Duration(seconds: 32),
          modelChainOverride: ocrModels,
          preferMinimalThinking: false,
          allowTextFallbackOnMultimodal: hasRawText,
        );
      } catch (multimodalError) {
        if (_isNetworkError(multimodalError) ||
            isNoNetworkException(multimodalError) ||
            isServerBusyException(multimodalError)) {
          rethrow;
        }
        if (hasRawText) {
          debugPrint(
              '🔧 Multimodal gặp lỗi, fallback sang gửi rawText từ ML Kit: $multimodalError');
          response = await _generateWithFallback(
            [Content.text(prompt)],
            temperatureOverride: 0.1,
            responseMimeType: 'application/json',
            responseValidator: _isValidReceiptJson,
            timeout: const Duration(seconds: 22),
            modelChainOverride: ocrModels,
            preferMinimalThinking: true,
          );
        } else {
          rethrow;
        }
      }

      if (response.text == null) return null;
      final cleanedText = _stripMarkdownCodeFence(response.text!);
      final Map<String, dynamic> data = jsonDecode(cleanedText);
      return ReceiptInfo.fromJson(data, rawText: rawText);
    } catch (e) {
      debugPrint('OCR Receipt extraction error: $e');
      // TẦNG 3: Nếu Cloud AI quá tải / mất mạng nhưng ML Kit trên máy đã đọc được chữ, tự bóc tách offline
      if (rawText != null && rawText.trim().isNotEmpty) {
        final localFallback = ReceiptInfo.fromRawOcrTextFallback(rawText);
        if (localFallback != null) {
          _lastModelUsed = 'mlkit-local-fallback';
          debugPrint(
              '✅ Đã kích hoạt Tầng 3 (Offline ML Kit Fallback): total=${localFallback.total}, items=${localFallback.items?.length ?? 0}');
          return localFallback;
        }
      }
      if (_isNetworkError(e) ||
          isNoNetworkException(e) ||
          isServerBusyException(e)) {
        rethrow;
      }
      return null;
    }
  }

  /// Nhận diện text on-device bằng Google ML Kit Text Recognition.
  /// Trả về raw text đã sắp xếp theo hàng ngang hoặc null nếu không nhận diện được / lỗi.
  Future<String?> _recognizeTextOnDevice(Uint8List imageBytes) async {
    final ocrOverride = _onDeviceOcrOverride;
    if (ocrOverride != null) {
      return ocrOverride(imageBytes);
    }
    // ML Kit on-device không hỗ trợ Flutter Web
    if (kIsWeb) {
      debugPrint(
          '🔧 ML Kit không hỗ trợ trên Flutter Web, bỏ qua bước OCR on-device');
      return null;
    }

    TextRecognizer? textRecognizer;
    File? tempFile;
    try {
      // Lưu tạm file vì InputImage.fromBytes yêu cầu metadata (size, rotation)
      // mà không phải lúc nào cũng có sẵn từ Uint8List thuần túy.
      // InputImage.fromFilePath là cách ổn định nhất trên cả Android/iOS.
      final tempDir = await getTemporaryDirectory();
      textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      tempFile = File(
          '${tempDir.path}/receipt_ocr_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await tempFile.writeAsBytes(imageBytes);

      final inputImage = InputImage.fromFilePath(tempFile.path);
      final recognizedText = await textRecognizer.processImage(inputImage);

      debugPrint(
          '🔧 ML Kit nhận diện được ${recognizedText.blocks.length} block(s), '
          'tổng ${recognizedText.text.length} ký tự');

      if (recognizedText.text.isEmpty) return null;
      return _formatMlKitLayoutRows(recognizedText);
    } catch (e) {
      debugPrint(
          '⚠️ ML Kit TextRecognizer lỗi, sẽ fallback sang gửi ảnh cho Gemini: $e');
      return null;
    } finally {
      // Dọn file tạm
      try {
        if (tempFile != null && await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
      // Luôn close để giải phóng tài nguyên native (bọc try/catch an toàn khi chạy test không có plugin)
      try {
        await textRecognizer?.close();
      } catch (_) {}
    }
  }

  /// AI Cố vấn tài chính diễn giải tổng hợp FinancialInsightSummary đã được Dart tính sẵn.
  /// Tuyệt đối không gửi UID, email, ảnh hay thông tin cá nhân.
  Future<String> explainFinancialInsights(
      FinancialInsightSummary summary) async {
    final prompt = AiPromptBuilder.buildFinancialInsightsPrompt(summary);
    final response = await _generateWithFallback([Content.text(prompt)]);
    return response.text != null
        ? AiPromptBuilder.formatCurrencyNumbersInText(response.text!)
        : AppLocalizations.tr('svc_ai_cant_explain');
  }

  /// Diễn giải và đề xuất kế hoạch tài chính theo định dạng JSON có cấu trúc,
  /// tuân thủ chặt chẽ DataSufficiencyTier và có cơ chế hậu kiểm + fallback an toàn.
  Future<AiStructuredPlanInsight> explainFinancialInsightsStructured({
    required FinancialInsightSummary summary,
    required MonthlyFinancialPlan draftPlan,
  }) async {
    final tier = draftPlan.dataTierUsed;
    if (tier == DataSufficiencyTier.empty) {
      return AiStructuredPlanInsight(
        executiveSummary:
            AppLocalizations.tr('svc_ai_empty_exec'),
        behavioralInsights: [],
        categoryActionTips: {},
        savingStrategyNote:
            AppLocalizations.tr('svc_ai_empty_strat'),
        isFromFallback: true,
      );
    }

    // Nếu quản trị viên tắt tính năng AI (isEnabled == false), bỏ qua hoàn toàn
    // việc gọi Gemini API và trả về bản diễn giải định lượng nội bộ mượt mà.
    if (!effectiveRuntimeConfig.isEnabled) {
      return buildDeterministicFallbackInsight(draftPlan, summary: summary);
    }

    final prompt = AiPromptBuilder.buildStructuredPlanPrompt(
      summary: summary,
      draftPlan: draftPlan,
      runtimeConfig: effectiveRuntimeConfig,
    );

    AiStructuredPlanInsight? parsedResult;
    try {
      await _generateWithFallback(
        [Content.text(prompt)],
        responseMimeType: 'application/json',
        timeout: const Duration(seconds: 28),
        preferMinimalThinking: true,
        responseValidator: (rawText) {
          parsedResult = parseAndValidateStructuredInsight(
            rawText: rawText,
            draftPlan: draftPlan,
          );
          return parsedResult != null;
        },
      );
      if (parsedResult != null) {
        return parsedResult!;
      }
    } catch (e) {
      debugPrint('⚠️ Lỗi gọi/parse explainFinancialInsightsStructured: $e');
    }

    return buildDeterministicFallbackInsight(draftPlan, summary: summary);
  }

  /// Parse và kiểm duyệt JSON trả về từ Gemini; trả về null nếu JSON sai cấu trúc.
  static AiStructuredPlanInsight? parseAndValidateStructuredInsight({
    required String rawText,
    required MonthlyFinancialPlan draftPlan,
  }) {
    return AiPromptBuilder.parseAndValidateStructuredInsight(
      rawText: rawText,
      draftPlan: draftPlan,
    );
  }

  /// Bản diễn giải định lượng dự phòng (Deterministic Fallback) khi mất mạng hoặc JSON lỗi.
  static AiStructuredPlanInsight buildDeterministicFallbackInsight(
    MonthlyFinancialPlan draftPlan, {
    FinancialInsightSummary? summary,
  }) {
    return AiPromptBuilder.buildDeterministicFallbackInsight(
      draftPlan,
      summary: summary,
    );
  }

  /// Giải thích khoản chi bất thường dựa trên số liệu Dart đã tính sẵn.
  /// Tuyệt đối KHÔNG gửi UID, email, note đầy đủ, vị trí hoặc ảnh.
  Future<String> explainTransactionAnomaly({
    required String categoryName,
    required double currentAmount,
    required double expectedAmount,
    required double ratio,
    required int historySampleSize,
  }) async {
    final ratioFormatted = ratio.toStringAsFixed(1).replaceAll('.0', '');
    final prompt = AiPromptBuilder.buildTransactionAnomalyPrompt(
      categoryName: categoryName,
      currentAmount: currentAmount,
      expectedAmount: expectedAmount,
      ratio: ratio,
      historySampleSize: historySampleSize,
      runtimeConfig: effectiveRuntimeConfig,
    );

    final response = await _generateWithFallback([Content.text(prompt)]);
    return response.text != null
        ? AiPromptBuilder.formatCurrencyNumbersInText(response.text!)
        : AppLocalizations.tr('svc_ai_anom_fb',
            params: {'ratio': ratioFormatted, 'cat': categoryName});
  }

  String _stripMarkdownCodeFence(String text) {
    return AiPromptBuilder.stripMarkdownCodeFence(text);
  }

  /// Reset phiên chat (khi người dùng vào lại màn hình AI Chat)
  void resetChatSession() {
    _chatHistory.clear();
  }

  /// Khôi phục lịch sử chat từ phiên hội thoại cũ (Conversation Context)
  void restoreChatHistory({
    required String contextData,
    required List<Map<String, dynamic>> previousMessages,
  }) {
    final maxMessages =
        effectiveRuntimeConfig.maxChatHistoryMessages.clamp(4, 20);
    _chatHistory.clear();
    _chatHistory.add(Content.text(_buildSystemCfpPrompt(contextData)));
    final recent = previousMessages.length > maxMessages
        ? previousMessages.sublist(previousMessages.length - maxMessages)
        : previousMessages;
    for (final m in recent) {
      final isUser = m['isUser'] == true;
      final text = m['text'] as String? ?? '';
      if (text.isEmpty) continue;
      if (isUser) {
        _chatHistory.add(Content.text(text));
      } else {
        _chatHistory.add(Content.model([TextPart(text)]));
      }
    }
  }

  /// Xây dựng System Prompt hoàn chỉnh cho AI Chat & AI Sandbox, kết hợp:
  /// - Khối số liệu định lượng cố định từ Dart
  /// - Nguyên tắc DATA GROUNDING và STRICT DOMAIN SCOPE cố định (không thể bị ghi đè)
  /// - Khối chỉ dẫn phong cách từ AiRuntimeConfig (nếu có)
  /// - Tối đa 3 snippet từ FinancialKnowledgeArticle (mỗi snippet <= 300 ký tự)
  String buildSystemCfpPromptForContext(
    String contextData, {
    bool? isLowSavingRate,
    bool? isEssentialDeficit,
    bool? isVariableIncome,
    bool? hasBudgetOverrun,
    bool? isGoalInfeasible,
  }) {
    return AiPromptBuilder.buildSystemCfpPromptForContext(
      contextData,
      runtimeConfig: effectiveRuntimeConfig,
      overrideArticles: _knowledgeArticlesOverride,
      isLowSavingRate: isLowSavingRate,
      isEssentialDeficit: isEssentialDeficit,
      isVariableIncome: isVariableIncome,
      hasBudgetOverrun: hasBudgetOverrun,
      isGoalInfeasible: isGoalInfeasible,
    );
  }

  String _buildSystemCfpPrompt(String contextData) {
    return buildSystemCfpPromptForContext(contextData);
  }
}
