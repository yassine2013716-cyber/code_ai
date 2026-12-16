import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AgentApp());
}

class AgentApp extends StatelessWidget {
  const AgentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'الوكيل التنفيذي الذكي',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFFD97757),
        scaffoldBackgroundColor: const Color(0xFF141413),
        cardColor: const Color(0xFF1F1E1D),
      ),
      home: const AgentChatScreen(),
    );
  }
}

class ChatMessage {
  final String text;
  final bool isUser;
  final String? toolExecuted;
  final Map<String, dynamic>? diagnosticData;

  ChatMessage({
    required this.text,
    required this.isUser,
    this.toolExecuted,
    this.diagnosticData,
  });
}

class AgentChatScreen extends StatefulWidget {
  const AgentChatScreen({super.key});

  @override
  State<AgentChatScreen> createState() => _AgentChatScreenState();
}

class _AgentChatScreenState extends State<AgentChatScreen> {
  static const MethodChannel _platform = MethodChannel('com.example.ai_agent/system');
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<ChatMessage> _messages = [];
  String _apiKey = '';
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _loadApiKey();
    _messages.add(
      ChatMessage(
        text: 'مرحبًا! أنا وكيلك التنفيذي الذكي. اطلب مني فحص الإنترنت، تشخيص الأعطال، أو إصلاح الاتصال، وسأطلب منك الصلاحيات اللازمة قبل تنفيذ أي إجراء.',
        isUser: false,
      ),
    );
  }

  Future<void> _loadApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _apiKey = prefs.getString('gemini_api_key') ?? '';
    });
  }

  Future<void> _saveApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gemini_api_key', key.trim());
    setState(() {
      _apiKey = key.trim();
    });
  }

  Future<bool> _askUserConsentDialog({
    required String title,
    required String description,
    required String permissionDetails,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1E1D),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.security_rounded, color: Color(0xFFD97757)),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 18))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(description, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white12),
              ),
              child: Text(
                'الصلاحيات المطلوبة:\n$permissionDetails',
                style: const TextStyle(fontSize: 13, color: Color(0xFFE5A992)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رفض', style: TextStyle(color: Colors.grey)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD97757)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('منح الصلاحية والتنفيذ'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future> _executeTool(String toolName) async {
    if (toolName == 'diagnose_network') {
      final approved = await _askUserConsentDialog(
        title: 'طلب صلاحية فحص الشبكة',
        description: 'يريد الوكيل الذكي الوصول إلى حالة Wi-Fi والاتصال واختبار DNS لتشخيص الإنترنت.',
        permissionDetails: '• الوصول لحالة الشبكة (ACCESS_NETWORK_STATE)\n• الوصول للموقع الدقيق لقراءة بيانات Wi-Fi',
      );
      if (!approved) {
        return {'status': 'denied', 'message': 'رفض المستخدم منح صلاحية فحص الشبكة.'};
      }

      await Permission.locationWhenInUse.request();
      final result = await _platform.invokeMethod('diagnoseNetwork');
      return {'status': 'success', 'data': Map<String, dynamic>.from(result)};
    }

    if (toolName == 'repair_network') {
      final approved = await _askUserConsentDialog(
        title: 'طلب صلاحية إصلاح الإنترنت',
        description: 'يريد الوكيل الذكي إعادة ضبط اتصال Wi-Fi وفتح لوحة إصلاح اتصال النظام.',
        permissionDetails: '• تعديل حالة Wi-Fi (CHANGE_WIFI_STATE)\n• فتح لوحة تحكم اتصال النظام',
      );
      if (!approved) {
        return {'status': 'denied', 'message': 'رفض المستخدم منح صلاحية إصلاح الشبكة.'};
      }

      final result = await _platform.invokeMethod('repairNetwork');
      return {'status': 'success', 'message': result.toString()};
    }

    if (toolName == 'open_settings') {
      final approved = await _askUserConsentDialog(
        title: 'فتح إعدادات الشبكة',
        description: 'يريد الوكيل الذكي نقلك إلى إعدادات الشبكة والإنترنت في الجهاز.',
        permissionDetails: '• الانتقال إلى شاشة إعدادات أندرويد',
      );
      if (!approved) {
        return {'status': 'denied', 'message': 'رفض المستخدم فتح الإعدادات.'};
      }
      await _platform.invokeMethod('openNetworkSettings');
      return {'status': 'success', 'message': 'تم فتح إعدادات الشبكة بنجاح.'};
    }

    return {'status': 'error', 'message': 'أداة غير معروفة'};
  }

  Future<void> _sendMessage([String? presetText]) async {
    final text = (presetText ?? _controller.text).trim();
    if (text.isEmpty || _isProcessing) return;

    if (presetText == null) _controller.clear();

    setState(() {
      _messages.add(ChatMessage(text: text, isUser: true));
      _isProcessing = true;
    });
    _scrollToBottom();

    try {
      if (_apiKey.isEmpty) {
        await _handleOfflineAgentLogic(text);
      } else {
        await _handleCloudAgentLogic(text);
      }
    } catch (e) {
      setState(() {
        _messages.add(ChatMessage(
          text: 'حدث خطأ أثناء التنفيذ: $e\nسأعمل بالوضع المحلي المباشر.',
          isUser: false,
        ));
      });
      await _handleOfflineAgentLogic(text);
    } finally {
      setState(() => _isProcessing = false);
      _scrollToBottom();
    }
  }

  Future<void> _handleOfflineAgentLogic(String prompt) async {
    final lower = prompt.toLowerCase();
    if (lower.contains('فحص') || lower.contains('اختبر') || lower.contains('حالة')) {
      final res = await _executeTool('diagnose_network');
      if (res['status'] == 'denied') {
        setState(() => _messages.add(ChatMessage(text: res['message'], isUser: false)));
        return;
      }
      final data = res['data'] as Map<String, dynamic>;
      final isOk = data['dnsReachable'] == true;
      setState(() {
        _messages.add(ChatMessage(
          text: isOk
              ? 'اكتمل فحص الإنترنت: الاتصال يعمل بنجاح والوصول إلى DNS سليم.'
              : 'اكتمل الفحص: توجد مشكلة في الاتصال الفعلي بالإنترنت أو تعذر الوصول للخوادم. هل تريد مني إصلاحها؟',
          isUser: false,
          toolExecuted: 'فحص الشبكة والاتصال',
          diagnosticData: data,
        ));
      });
    } else if (lower.contains('اصلح') || lower.contains('إصلاح') || lower.contains('صلح')) {
      final res = await _executeTool('repair_network');
      setState(() {
        _messages.add(ChatMessage(
          text: res['message'],
          isUser: false,
          toolExecuted: 'إصلاح الشبكة',
        ));
      });
    } else {
      setState(() {
        _messages.add(ChatMessage(
          text: 'لم يتم إدخال مفتاح Gemini API بعد (أو لا يوجد إنترنت). أضف المفتاح من أيقونة الإعدادات بالأعلى للتحادث الذكي الكامل، أو اطلب مني مباشرة: "فحص الإنترنت" أو "إصلاح الإنترنت".',
          isUser: false,
        ));
      });
    }
  }

  Future<void> _handleCloudAgentLogic(String prompt) async {
    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$_apiKey',
    );

    final systemInstruction = '''
أنت وكيل ذكاء اصطناعي تنفيذي على نظام أندرويد (يشبه ميزة Claude Computer/Tool Use).
مهمتك تنفيذ أوامر المستخدم عبر الأدوات المتاحة لديك.
إذا طلب المستخدم فحص الإنترنت أو الشبكة: أرجع JSON فقط بالشكل التالي: {"tool": "diagnose_network"}
إذا طلب المستخدم إصلاح الإنترنت أو حل مشكلة الشبكة: أرجع JSON فقط بالشكل التالي: {"tool": "repair_network"}
إذا طلب فتح إعدادات الشبكة: أرجع JSON فقط بالشكل التالي: {"tool": "open_settings"}
إذا كان طلبه محادثة عادية لا تتطلب أداة نظام، أجب بالعربية بأسلوب عملي ومباشر بدون JSON.
''';

    final response = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'system_instruction': {
          'parts': [
            {'text': systemInstruction}
          ]
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': prompt}
            ]
          }
        ]
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('فشل الاتصال بالخادم (${response.statusCode})');
    }

    final decoded = jsonDecode(response.body);
    final replyText = decoded['candidates'][0]['content']['parts'][0]['text'].toString().trim();

    if (replyText.contains('"tool"')) {
      final cleanJson = replyText.replaceAll('```json', '').replaceAll('```', '').trim();
      final toolCall = jsonDecode(cleanJson);
      final toolName = toolCall['tool'].toString();

      final toolOutput = await _executeTool(toolName);
      if (toolOutput['status'] == 'denied') {
        setState(() => _messages.add(ChatMessage(text: toolOutput['message'], isUser: false)));
        return;
      }

      if (toolName == 'diagnose_network') {
        final data = toolOutput['data'] as Map<String, dynamic>;
        final isOk = data['dnsReachable'] == true;
        setState(() {
          _messages.add(ChatMessage(
            text: isOk
                ? 'تم فحص الشبكة بعد أخذ صلاحياتك: الاتصال مستقر وسرعة الاستجابة ${data['latencyMs']}ms.'
                : 'تم الفحص: الإنترنت لا يستجيب رغم تفعيل الشبكة. يمكنك طلب "إصلاح الإنترنت" الآن.',
            isUser: false,
            toolExecuted: 'أداة تشخيص الشبكة',
            diagnosticData: data,
          ));
        });
      } else {
        setState(() {
          _messages.add(ChatMessage(
            text: toolOutput['message'],
            isUser: false,
            toolExecuted: 'أداة إصلاح النظام',
          ));
        });
      }
    } else {
      setState(() {
        _messages.add(ChatMessage(text: replyText, isUser: false));
      });
    }
  }

  void _showApiKeyDialog() {
    final keyController = TextEditingController(text: _apiKey);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1E1D),
        title: const Text('إعداد مفتاح الذكاء الاصطناعي'),
        content: TextField(
          controller: keyController,
          decoration: const InputDecoration(
            hintText: 'أدخل Gemini API Key هنا',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              _saveApiKey(keyController.text);
              Navigator.pop(ctx);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1F1E1D),
        title: const Row(
          children: [
            Icon(Icons.terminal_rounded, color: Color(0xFFD97757)),
            SizedBox(width: 10),
            Text('الوكيل التنفيذي', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              _apiKey.isEmpty ? Icons.vpn_key_off_rounded : Icons.vpn_key_rounded,
              color: _apiKey.isEmpty ? Colors.orangeAccent : Colors.greenAccent,
            ),
            tooltip: 'مفتاح API',
            onPressed: _showApiKeyDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(14),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                return _buildMessageBubble(msg);
              },
            ),
          ),
          if (_isProcessing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: LinearProgressIndicator(color: Color(0xFFD97757)),
            ),
          _buildQuickChips(),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildQuickChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          ActionChip(
            avatar: const Icon(Icons.network_check, size: 16, color: Color(0xFFD97757)),
            label: const Text('فحص الإنترنت'),
            onPressed: () => _sendMessage('افحص لي حالة الإنترنت والشبكة'),
          ),
          const SizedBox(width: 8),
          ActionChip(
            avatar: const Icon(Icons.build_circle_outlined, size: 16, color: Color(0xFFD97757)),
            label: const Text('إصلاح الإنترنت'),
            onPressed: () => _sendMessage('أصلح مشكلة الإنترنت الآن'),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage msg) {
    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        decoration: BoxDecoration(
          color: msg.isUser ? const Color(0xFFD97757) : const Color(0xFF262523),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (msg.toolExecuted != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle, size: 14, color: Colors.greenAccent),
                    const SizedBox(width: 6),
                    Text(msg.toolExecuted!, style: const TextStyle(fontSize: 12, color: Colors.greenAccent)),
                  ],
                ),
              ),
            ],
            Text(
              msg.text,
              style: TextStyle(
                color: msg.isUser ? Colors.white : Colors.white.withValues(alpha: 0.92),
                fontSize: 15,
                height: 1.4,
              ),
            ),
            if (msg.diagnosticData != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('• نوع الاتصال: ${msg.diagnosticData!['transport']}'),
                    Text('• حالة Wi-Fi: ${msg.diagnosticData!['wifiEnabled'] == true ? 'مفعّل' : 'مغلق'}'),
                    Text('• الوصول للإنترنت (DNS): ${msg.diagnosticData!['dnsReachable'] == true ? 'متصل' : 'مقطوع'}'),
                    Text('• زمن الاستجابة: ${msg.diagnosticData!['latencyMs']} ms'),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendMessage(),
                decoration: InputDecoration(
                  hintText: 'اطلب من الوكيل فحص أو إصلاح شيء...',
                  filled: true,
                  fillColor: const Color(0xFF1F1E1D),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: const Color(0xFFD97757),
              radius: 24,
              child: IconButton(
                icon: const Icon(Icons.arrow_upward_rounded, color: Colors.white),
                onPressed: () => _sendMessage(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
