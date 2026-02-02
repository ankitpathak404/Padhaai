import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class MistralService {
  final String _apiKey = "NdMOujQPTr2JsrbiN7h1jDSacGcqEcVT";
  final String _apiUrl = "https://api.mistral.ai/v1/chat/completions";

  Future<List<Map<String, dynamic>>> generateQuiz(List<String> imageUrls) async {
    if (imageUrls.isEmpty) {
      // Fallback if no images were used
      return [
        {
          "question": "What was the main topic of today's lecture?",
          "options": ["Mathematics", "Science", "History", "General Knowledge"],
          "answer": "General Knowledge"
        }
      ];
    }

    final List<Map<String, dynamic>> content = [
      {
        "type": "text",
        "text": "Based on these images used during a classroom lecture, generate a 3-question multiple-choice quiz. Return the output ONLY as a JSON object with a key 'quiz' containing an array of 3 questions. Each question object must have 'question', 'options' (array of 4 strings), and 'answer' (the exact string from options). Use the images to ask specific questions about the content shown."
      }
    ];

    for (var url in imageUrls) {
      debugPrint("MistralService: Adding image to prompt: $url");
      content.add({
        "type": "image_url",
        "image_url": {"url": url}
      });
    }

    debugPrint("MistralService: Sending request to Mistral...");
    final response = await http.post(
      Uri.parse(_apiUrl),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $_apiKey",
      },
      body: jsonEncode({
        "model": "pixtral-12b-2409",
        "messages": [
          {
            "role": "user",
            "content": content,
          }
        ],
        "response_format": {"type": "json_object"}
      }),
    );

    if (response.statusCode == 200) {
      debugPrint("MistralService: Received successful response.");
      final data = jsonDecode(response.body);
      final String contentStr = data['choices'][0]['message']['content'];
      debugPrint("MistralService: Model output: $contentStr");
      
      try {
        final decodedContent = jsonDecode(contentStr);
        if (decodedContent is Map && decodedContent.containsKey('quiz')) {
          return List<Map<String, dynamic>>.from(decodedContent['quiz']);
        } else if (decodedContent is List) {
          return List<Map<String, dynamic>>.from(decodedContent);
        } else {
          throw Exception("Invalid quiz format received from AI: $contentStr");
        }
      } catch (e) {
        debugPrint("MistralService: JSON Parse Error: $e");
        debugPrint("MistralService: Raw content that failed: $contentStr");
        rethrow;
      }
    } else {
      throw Exception("Failed to generate quiz: ${response.body}");
    }
  }
}
