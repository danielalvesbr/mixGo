import 'ai_chat_service.dart';

class AiChatConfiguration {
  const AiChatConfiguration();

  static const geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');

  AiChatProvider createProvider() => GeminiAiChatProvider(apiKey: geminiApiKey);
}
