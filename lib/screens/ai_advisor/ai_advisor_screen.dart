import 'package:arthava/core/app_notification.dart';
import 'package:arthava/core/colors.dart';
import 'package:arthava/services/ai_chat.dart';
import 'package:arthava/services/ai_tools.dart';
import 'package:arthava/theme/app_text_styles.dart';
import 'package:arthava/widgets/app_list_row.dart';
import 'package:arthava/widgets/app_page_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AiSessionManager {
  static final AiSessionManager _instance = AiSessionManager._internal();
  factory AiSessionManager() => _instance;
  AiSessionManager._internal();

  List<Map<String, dynamic>> messages = [];
  DateTime? lastActive;

  /// Sesi obrolan AI (riwayat + alat), dibuat saat pesan pertama dikirim.
  AiChat? chat;

  String? _userId;

  void clearSession() {
    messages.clear();
    lastActive = null;
    chat = null;
  }

  /// Sesi milik satu akun: ganti akun (logout → login lain) mengosongkan
  /// pesan dan sesi Gemini, supaya riwayat & nama data akun lama tidak terbawa.
  void bindUser(String? userId) {
    if (userId != _userId) clearSession();
    _userId = userId;
  }
}

class AiAdvisorScreen extends StatefulWidget {
  const AiAdvisorScreen({super.key, this.chatFactory});

  /// Pembuat sesi AI; default memakai Supabase + Gemini. Diganti di tes.
  final Future<AiChat> Function()? chatFactory;

  @override
  State<AiAdvisorScreen> createState() => _AiAdvisorScreenState();
}

class _AiAdvisorScreenState extends State<AiAdvisorScreen> {
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Map<String, dynamic>> _messages = [];
  bool _isLoading = false;
  
  final _session = AiSessionManager(); 

  @override
  void initState() {
    super.initState();
    _loadChatSession();
  }

  static String? _currentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null; // Supabase belum diinisialisasi (tes widget)
    }
  }

  void _loadChatSession() {
    _session.bindUser(_currentUserId());
    final now = DateTime.now();
    if (_session.lastActive != null && now.difference(_session.lastActive!).inMinutes < 10) {
      _messages.addAll(_session.messages);
    } else {
      _session.clearSession();
      final greeting = {
        'isUser': false,
        'text': 'Halo! 👋 Aku bisa cek transaksimu untuk tanggal berapa pun, per pos, kategori, atau dompet. Mau tanya apa?'
      };
      _messages.add(greeting);
      _session.messages.add(greeting);
      _session.lastActive = now;
    }
  }

  
  static Future<AiChat> _defaultChat() async {
    final source = SupabaseAiDataSource(Supabase.instance.client);
    final refs = await source.refs();
    return AiChat(
      port: GeminiRestChatPort(systemInstruction: buildAiSystemInstruction(today: DateTime.now(), refs: refs)),
      runner: AiToolRunner(source),
    );
  }

  Future<String> _ask(String text) async {
    try {
      final chat = _session.chat ??= await (widget.chatFactory ?? _defaultChat)();
      final answer = await chat.ask(text);
      if (!chat.isHealthy && identical(_session.chat, chat)) _session.chat = null;
      return answer;
    } catch (e) {
      debugPrint('Gagal membuat sesi AI: $e');
      return kAiErrorMessage;
    }
  }

  Future<void> _sendMessage() async {
    final text = _chatController.text.trim();
    if (text.isEmpty || _isLoading) return;

    setState(() {
      _messages.add({'isUser': true, 'text': text});
      _isLoading = true;
    });
    
    _session.messages = List.from(_messages);
    _session.lastActive = DateTime.now();

    _chatController.clear();
    _scrollToBottom();

    final response = await _ask(text);
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      _messages.add({'isUser': false, 'text': response});
      _session.messages = List.from(_messages);
      _session.lastActive = DateTime.now();
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _resetSession() {
    setState(() {
      _session.clearSession();
      _messages.clear();
      _loadChatSession();
    });
    AppNotification.success(context, "Sesi chat diulang!");
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: 'Tanya AI',
      backLabel: '',
      largeTitle: false,
      navTitleWidget: const _GemiTitle(),
      scrollController: _scrollController,
      actions: [
        AppNavAction.icon(
          PhosphorIconsRegular.broom,
          onPressed: _resetSession,
          tooltip: "Mulai Chat Baru",
        ),
      ],
      bottomBar: _buildComposer(),
      children: [
        for (final msg in _messages)
          _ChatBubble(text: msg['text'] as String, isUser: msg['isUser'] as bool),
        if (_isLoading) const _TypingBubble(),
      ],
    );
  }

  Widget _buildComposer() {
    return Row(
      children: [
        Expanded(
          // Composer chat khusus layar ini (pill, tombol kirim terpisah) —
          // AppTextField berbentuk kotak radius 16 dan tidak cocok untuk input chat.
          child: TextField(
            controller: _chatController,
            style: AppTextStyles.body.copyWith(fontSize: 15),
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _sendMessage(),
            decoration: InputDecoration(
              hintText: "Tanya soal keuanganmu...",
              hintStyle: AppTextStyles.body.copyWith(fontSize: 15, color: AppColors.textSecondary),
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Semantics(
          button: true,
          label: 'Kirim',
          child: GestureDetector(
            onTap: _isLoading ? null : _sendMessage,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: _isLoading ? AppColors.textSecondary : AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(PhosphorIconsFill.paperPlaneRight, color: Colors.white, size: 20),
            ),
          ),
        ),
      ],
    );
  }
}

class _GemiTitle extends StatelessWidget {
  const _GemiTitle();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppIconTile(icon: PhosphorIconsFill.robot, color: AppColors.primary, round: true, size: 30),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Tanya AI", style: AppTextStyles.bodyStrong.copyWith(fontSize: 15), overflow: TextOverflow.ellipsis),
            Text(
              "Siap bantu atur duitmu!",
              style: AppTextStyles.caption.copyWith(fontSize: 11),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        ),
      ],
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.text, required this.isUser});

  final String text;
  final bool isUser;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
        decoration: BoxDecoration(
          color: isUser ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(isUser ? 20 : 6),
            bottomRight: Radius.circular(isUser ? 6 : 20),
          ),
        ),
        child: isUser
            ? Text(text, style: AppTextStyles.body.copyWith(fontSize: 15, color: Colors.white))
            : MarkdownBody(
                data: text,
                styleSheet: MarkdownStyleSheet(
                  p: AppTextStyles.body.copyWith(fontSize: 15),
                  strong: AppTextStyles.body.copyWith(fontSize: 15, fontWeight: FontWeight.w800),
                  listBullet: AppTextStyles.body.copyWith(fontSize: 15),
                ),
              ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Text("AI sedang menganalisa...", style: AppTextStyles.caption),
          ],
        ),
      ),
    );
  }
}
