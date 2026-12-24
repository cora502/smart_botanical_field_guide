import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_strings.dart';
import '../../logic/plant/plant_bloc.dart';
import '../../models/chat_response_model.dart';
import '../../models/plant_model.dart';
import '../../repositories/plant_repository.dart';
import '../../services/api_exception.dart';
import 'plant_detail_screen.dart';
import 'zone_map_screen.dart';

/// AI Botanical Tour Guide (RAG Chatbot) စာမျက်နှာ။
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _isSending = false;

  static const List<String> _sampleQuestions = [
    'Which plants are used for medicine?',
    'နှင်းဆီဥယျာဉ်မှာ ဘယ်အပင်တွေရှိလဲ?',
    'Tell me about Cherry Blossom',
  ];

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage([String? preset]) async {
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty || _isSending) return;

    if (preset == null) _controller.clear();
    setState(() {
      _messages.add(_ChatMessage(text: text, isUser: true));
      _isSending = true;
    });
    _scrollToBottom();

    try {
      final response =
          await context.read<PlantRepository>().askBotanicalGuide(text);
      if (!mounted) return;
      setState(() {
        _messages.add(
          _ChatMessage(
            text: response.answer,
            isUser: false,
            sources: response.sources,
            zoneId: response.zoneId,
            zoneNameEn: response.zoneNameEn,
            zoneNameMy: response.zoneNameMy,
          ),
        );
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          _ChatMessage(
            text: context.tr(err.messageMy, err.messageEn),
            isUser: false,
            isError: true,
          ),
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          _ChatMessage(
            text: context.tr(
              'AI လမ်းညွှန်နှင့် ချိတ်ဆက်မှု မအောင်မြင်ပါ။ ထပ်မံကြိုးစားပါ။',
              'Unable to reach the AI Botanical Guide. Please try again.',
            ),
            isUser: false,
            isError: true,
          ),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 120,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _openSourcePlant(ChatSourceModel source) {
    final plants = context.read<PlantBloc>().state.allPlants;
    PlantModel? match;
    for (final p in plants) {
      if (p.plantId == source.plantId) {
        match = p;
        break;
      }
    }
    if (match == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlantDetailScreen(plant: match!),
      ),
    );
  }

  void _openZoneMap(String zoneId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ZoneMapScreen(initialZoneId: zoneId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMyanmar = context.strings.isMyanmar;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.tr('AI ရုက္ခဗေဒ လမ်းညွှန်', 'AI Botanical Tour Guide'),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                _WelcomeBanner(
                  isMyanmar: isMyanmar,
                  sampleQuestions: _sampleQuestions,
                  onTapQuestion: _isSending ? null : _sendMessage,
                ),
                const SizedBox(height: 12),
                for (final msg in _messages)
                  _MessageBubble(
                    message: msg,
                    isMyanmar: isMyanmar,
                    onTapSource: _openSourcePlant,
                    onTapZoneMap: _openZoneMap,
                  ),
                if (_isSending) const _LoadingBubble(),
              ],
            ),
          ),
          _InputBar(
            controller: _controller,
            isSending: _isSending,
            hintText: context.tr(
              'အပင်များနှင့် ဥယျာဉ်အကြောင်း မေးမြန်းပါ...',
              'Ask about plants or garden zones...',
            ),
            onSend: () => _sendMessage(),
          ),
        ],
      ),
    );
  }
}

class _ChatMessage {
  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.sources = const [],
    this.zoneId,
    this.zoneNameEn,
    this.zoneNameMy,
    this.isError = false,
  });

  final String text;
  final bool isUser;
  final List<ChatSourceModel> sources;
  final String? zoneId;
  final String? zoneNameEn;
  final String? zoneNameMy;
  final bool isError;
}

class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner({
    required this.isMyanmar,
    required this.sampleQuestions,
    required this.onTapQuestion,
  });

  final bool isMyanmar;
  final List<String> sampleQuestions;
  final ValueChanged<String>? onTapQuestion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.tr(
                    'မင်္ဂလာပါ! ကန်တော်ကြီးဥယျာဉ်အကြောင်း မေးမြန်းနိုင်ပါတယ်။',
                    'Welcome! Ask me anything about Kandawgyi Gardens.',
                  ),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            context.tr('နမူနာ မေးခွန်းများ', 'Try a sample question'),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final q in sampleQuestions)
                ActionChip(
                  label: Text(q),
                  avatar: const Icon(Icons.chat_bubble_outline, size: 16),
                  backgroundColor: AppColors.background,
                  side: const BorderSide(color: AppColors.divider),
                  onPressed: onTapQuestion == null
                      ? null
                      : () => onTapQuestion!(q),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isMyanmar,
    required this.onTapSource,
    required this.onTapZoneMap,
  });

  final _ChatMessage message;
  final bool isMyanmar;
  final ValueChanged<ChatSourceModel> onTapSource;
  final ValueChanged<String> onTapZoneMap;

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final bgColor = isUser
        ? AppColors.primary
        : message.isError
        ? AppColors.danger.withValues(alpha: 0.08)
        : AppColors.surface;
    final textColor = isUser
        ? Colors.white
        : message.isError
        ? AppColors.danger
        : AppColors.textPrimary;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          border: isUser ? null : Border.all(color: AppColors.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            isUser
                ? Text(
                    message.text,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: textColor,
                      height: 1.4,
                    ),
                  )
                : _FormattedBotText(
                    text: message.text,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: textColor,
                      height: 1.4,
                    ),
                  ),
            if (!isUser &&
                message.zoneId != null &&
                message.zoneId!.isNotEmpty) ...[
              const SizedBox(height: 10),
              ActionChip(
                label: Text(
                  context.tr('ဇုန်မြေပုံတွင် ကြည့်ရန်', 'View on Zone Map'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'NotoSans',
                    fontFamilyFallback: ['NotoSansMyanmar'],
                    color: AppColors.primary,
                  ),
                ),
                avatar: const Icon(
                  Icons.map_outlined,
                  size: 16,
                  color: AppColors.primary,
                ),
                backgroundColor: AppColors.primary.withValues(alpha: 0.08),
                side: BorderSide(
                  color: AppColors.primary.withValues(alpha: 0.25),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => onTapZoneMap(message.zoneId!),
              ),
            ],
            if (!isUser && message.sources.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final source in message.sources)
                    ActionChip(
                      label: Text(
                        source.name(isMyanmar),
                        style: const TextStyle(fontSize: 12),
                      ),
                      avatar: const Icon(Icons.local_florist_outlined, size: 15),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onTapSource(source),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LoadingBubble extends StatelessWidget {
  const _LoadingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(
              context.tr('ရှာဖွေဖြေကြားနေသည်...', 'Searching garden guide...'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.isSending,
    required this.hintText,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool isSending;
  final String hintText;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: !isSending,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: hintText,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: AppColors.divider),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: isSending ? null : onSend,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: const CircleBorder(),
                padding: const EdgeInsets.all(12),
              ),
              child: const Icon(Icons.send_rounded, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormattedBotText extends StatelessWidget {
  const _FormattedBotText({required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final normalized = text
        .split('\n')
        .map(
          (line) => line
              .replaceFirst(RegExp(r'^\s*#{1,6}\s+'), '')
              .replaceFirst(RegExp(r'^\s*\*\s+'), '• ')
              .replaceAll('`', ''),
        )
        .join('\n');

    final spans = <InlineSpan>[];
    final boldPattern = RegExp(r'\*\*(.+?)\*\*');
    var cursor = 0;

    for (final match in boldPattern.allMatches(normalized)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: normalized.substring(cursor, match.start).replaceAll('*', ''),
          ),
        );
      }
      spans.add(
        TextSpan(
          text: (match.group(1) ?? '').replaceAll('*', ''),
          style: style?.copyWith(fontWeight: FontWeight.w700),
        ),
      );
      cursor = match.end;
    }

    if (cursor < normalized.length) {
      spans.add(
        TextSpan(
          text: normalized.substring(cursor).replaceAll('*', ''),
        ),
      );
    }

    return Text.rich(
      TextSpan(style: style, children: spans),
    );
  }
}
