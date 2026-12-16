import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const AIAssistant());
}

class AIAssistant extends StatelessWidget {
  const AIAssistant({super.key});

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF5265E8);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Aster AI',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.light,
          surface: const Color(0xFFF7F8FC),
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F8FC),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF7F8FC),
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE6E8F0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE6E8F0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: accent, width: 1.5),
          ),
        ),
      ),
      home: const AssistantShell(),
    );
  }
}

enum AssistantPage { home, chat, history, settings }

class ChatMessage {
  const ChatMessage({
    required this.text,
    required this.isUser,
    this.isError = false,
    required this.createdAt,
  });

  final String text;
  final bool isUser;
  final bool isError;
  final DateTime createdAt;
}

class AssistantConversation {
  AssistantConversation()
    : id = DateTime.now().microsecondsSinceEpoch.toString(),
      createdAt = DateTime.now();

  final String id;
  final DateTime createdAt;
  final List<ChatMessage> messages = [];

  String get title {
    final firstMessage = messages.where((message) => message.isUser);
    if (firstMessage.isEmpty) return 'New conversation';
    final text = firstMessage.first.text.trim().replaceAll('\n', ' ');
    return text.length > 44 ? '${text.substring(0, 44)}…' : text;
  }
}

class AssistantShell extends StatefulWidget {
  const AssistantShell({super.key});

  @override
  State<AssistantShell> createState() => _AssistantShellState();
}

class _AssistantShellState extends State<AssistantShell> {
  final List<AssistantConversation> _conversations = [];
  final Set<String> _sendingConversationIds = {};
  AssistantPage _page = AssistantPage.home;
  AssistantConversation? _activeConversation;
  String _endpoint = 'http://127.0.0.1:5000/chat';

  Future<void> _sendMessage(
    AssistantConversation conversation,
    String message,
  ) async {
    final trimmedMessage = message.trim();
    if (trimmedMessage.isEmpty ||
        _sendingConversationIds.contains(conversation.id)) {
      return;
    }

    setState(() {
      conversation.messages.add(
        ChatMessage(
          text: trimmedMessage,
          isUser: true,
          createdAt: DateTime.now(),
        ),
      );
      _sendingConversationIds.add(conversation.id);
    });

    try {
      final reply = await _requestAssistantReply(trimmedMessage);
      if (!mounted) return;
      setState(() {
        conversation.messages.add(
          ChatMessage(text: reply, isUser: false, createdAt: DateTime.now()),
        );
      });
    } on ChatApiException catch (error) {
      if (!mounted) return;
      setState(() {
        conversation.messages.add(
          ChatMessage(
            text: error.message,
            isUser: false,
            isError: true,
            createdAt: DateTime.now(),
          ),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _sendingConversationIds.remove(conversation.id));
      }
    }
  }

  Future<String> _requestAssistantReply(String message) async {
    final Uri uri;
    try {
      uri = Uri.parse(_endpoint);
      if (!uri.hasScheme ||
          !const {'http', 'https'}.contains(uri.scheme) ||
          uri.host.isEmpty) {
        throw const FormatException();
      }
    } on FormatException {
      throw const ChatApiException(
        'The server address is invalid. Update it in Settings and try again.',
      );
    }

    try {
      final response = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'message': message}),
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ChatApiException(
          'The assistant server returned HTTP ${response.statusCode}. '
          'Check that your backend is running, then try again.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> ||
          decoded['reply'] is! String ||
          (decoded['reply'] as String).trim().isEmpty) {
        throw const ChatApiException(
          'The assistant returned an unexpected response. Please try again.',
        );
      }
      return (decoded['reply'] as String).trim();
    } on TimeoutException {
      throw const ChatApiException(
        'The request took too long. Check your connection and try again.',
      );
    } on http.ClientException {
      throw const ChatApiException(
        'Could not reach the assistant server. Check the server address and '
        'make sure your backend is running.',
      );
    } on FormatException {
      throw const ChatApiException(
        'The assistant returned an unreadable response. Please try again.',
      );
    }
  }

  AssistantConversation _newConversation() {
    final conversation = AssistantConversation();
    _conversations.insert(0, conversation);
    _activeConversation = conversation;
    return conversation;
  }

  void _openNewChat({String? prompt}) {
    final conversation = _newConversation();
    setState(() => _page = AssistantPage.chat);
    if (prompt != null) {
      _sendMessage(conversation, prompt);
    }
  }

  void _openConversation(AssistantConversation conversation) {
    setState(() {
      _activeConversation = conversation;
      _page = AssistantPage.chat;
    });
  }

  void _saveEndpoint(String endpoint) {
    setState(() => _endpoint = endpoint.trim());
  }

  @override
  Widget build(BuildContext context) {
    final wideLayout = MediaQuery.sizeOf(context).width >= 860;
    final page = switch (_page) {
      AssistantPage.home => HomePage(
        conversations: _conversations,
        onNewChat: () => _openNewChat(),
        onPromptSelected: (prompt) => _openNewChat(prompt: prompt),
        onConversationSelected: _openConversation,
      ),
      AssistantPage.chat => ChatPage(
        key: ValueKey(_activeConversation?.id ?? 'empty-chat'),
        conversation: _activeConversation,
        isSending:
            _activeConversation != null &&
            _sendingConversationIds.contains(_activeConversation!.id),
        onSend: (message) {
          final conversation = _activeConversation ?? _newConversation();
          _sendMessage(conversation, message);
        },
        onNewChat: () => _openNewChat(),
      ),
      AssistantPage.history => HistoryPage(
        conversations: _conversations,
        onConversationSelected: _openConversation,
        onNewChat: () => _openNewChat(),
      ),
      AssistantPage.settings => SettingsPage(
        endpoint: _endpoint,
        onSaveEndpoint: _saveEndpoint,
      ),
    };

    return Scaffold(
      appBar: AppBar(
        titleSpacing: wideLayout ? 28 : 20,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFFE9ECFF),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Color(0xFF5265E8),
                size: 20,
              ),
            ),
            const SizedBox(width: 11),
            const Text(
              'aster',
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -1),
            ),
            const SizedBox(width: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF6F0),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'AI ASSISTANT',
                style: TextStyle(
                  color: Color(0xFF38835B),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .5,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (_page == AssistantPage.chat)
            IconButton(
              tooltip: 'New conversation',
              onPressed: () => _openNewChat(),
              icon: const Icon(Icons.add_comment_outlined),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(
        children: [
          if (wideLayout) _buildNavigationRail(),
          Expanded(child: page),
        ],
      ),
      bottomNavigationBar: wideLayout ? null : _buildBottomNavigationBar(),
    );
  }

  Widget _buildNavigationRail() {
    return NavigationRail(
      selectedIndex: _navigationIndex(),
      onDestinationSelected: (index) => _selectPage(index),
      labelType: NavigationRailLabelType.all,
      backgroundColor: const Color(0xFFF7F8FC),
      destinations: const [
        NavigationRailDestination(
          icon: Icon(Icons.grid_view_rounded),
          label: Text('Home'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.chat_bubble_outline_rounded),
          label: Text('Chat'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.history_rounded),
          label: Text('History'),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.tune_rounded),
          label: Text('Settings'),
        ),
      ],
    );
  }

  Widget _buildBottomNavigationBar() {
    return NavigationBar(
      selectedIndex: _navigationIndex(),
      onDestinationSelected: _selectPage,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.grid_view_rounded),
          label: 'Home',
        ),
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline_rounded),
          label: 'Chat',
        ),
        NavigationDestination(
          icon: Icon(Icons.history_rounded),
          label: 'History',
        ),
        NavigationDestination(
          icon: Icon(Icons.tune_rounded),
          label: 'Settings',
        ),
      ],
    );
  }

  int _navigationIndex() {
    switch (_page) {
      case AssistantPage.home:
        return 0;
      case AssistantPage.chat:
        return 1;
      case AssistantPage.history:
        return 2;
      case AssistantPage.settings:
        return 3;
    }
  }

  void _selectPage(int index) {
    setState(() {
      _page = AssistantPage.values[index];
      if (_page == AssistantPage.chat && _activeConversation == null) {
        _newConversation();
      }
    });
  }
}

class ChatApiException implements Exception {
  const ChatApiException(this.message);

  final String message;
}

class HomePage extends StatelessWidget {
  const HomePage({
    required this.conversations,
    required this.onNewChat,
    required this.onPromptSelected,
    required this.onConversationSelected,
    super.key,
  });

  final List<AssistantConversation> conversations;
  final VoidCallback onNewChat;
  final ValueChanged<String> onPromptSelected;
  final ValueChanged<AssistantConversation> onConversationSelected;

  static const prompts = [
    (
      Icons.edit_note_rounded,
      'Help me write',
      'Draft a thoughtful email for me',
    ),
    (
      Icons.lightbulb_outline_rounded,
      'Explore an idea',
      'Help me brainstorm ideas for a side project',
    ),
    (
      Icons.school_outlined,
      'Learn something',
      'Explain a complex topic in simple terms',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR DAY, YOUR WAY',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: const Color(0xFF75809B),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Good ideas start here.',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: const Color(0xFF1E2540),
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your thoughtful AI sidekick is ready when you are.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: const Color(0xFF707990),
                  ),
                ),
                const SizedBox(height: 24),
                _WelcomeCard(onNewChat: onNewChat),
                const SizedBox(height: 30),
                Text(
                  'A good place to start',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: const Color(0xFF252C47),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth > 700 ? 3 : 1;
                    final cardWidth =
                        (constraints.maxWidth - 14 * (columns - 1)) / columns;
                    return Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        for (final prompt in prompts)
                          SizedBox(
                            width: cardWidth,
                            child: _PromptCard(
                              icon: prompt.$1,
                              title: prompt.$2,
                              description: prompt.$3,
                              onTap: () => onPromptSelected(prompt.$3),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 30),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Recent conversations',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: const Color(0xFF252C47),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (conversations.isNotEmpty)
                      TextButton(
                        onPressed: () =>
                            onConversationSelected(conversations.first),
                        child: const Text('Open latest'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (conversations.isEmpty)
                  const _EmptyState(
                    icon: Icons.forum_outlined,
                    title: 'Your conversations will appear here',
                    subtitle:
                        'Start a chat and your recent activity will show up.',
                  )
                else
                  ...conversations
                      .take(3)
                      .map(
                        (conversation) => _ConversationTile(
                          conversation: conversation,
                          onTap: () => onConversationSelected(conversation),
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.onNewChat});

  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5265E8), Color(0xFF7884F2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5265E8).withValues(alpha: .18),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 480;
          final text = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'A little help goes a long way.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Ask questions, untangle ideas, or get a first draft. '
                'Let’s figure it out together.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .84),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onNewChat,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF4356D7),
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Start a conversation'),
              ),
            ],
          );
          if (compact) return text;
          return Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 24),
              Icon(
                Icons.auto_awesome_rounded,
                size: 100,
                color: Colors.white.withValues(alpha: .19),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PromptCard extends StatelessWidget {
  const _PromptCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE9EBF2)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F1FF),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: const Color(0xFF596AE0)),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFF252C47),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF7B8398),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: Color(0xFF9AA1B3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatPage extends StatefulWidget {
  const ChatPage({
    required this.conversation,
    required this.isSending,
    required this.onSend,
    required this.onNewChat,
    super.key,
  });

  final AssistantConversation? conversation;
  final bool isSending;
  final ValueChanged<String> onSend;
  final VoidCallback onNewChat;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void didUpdateWidget(covariant ChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation?.messages.length !=
            widget.conversation?.messages.length ||
        oldWidget.isSending != widget.isSending) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.isSending) return;
    final message = _messageController.text.trim();
    if (message.isEmpty) return;
    _messageController.clear();
    widget.onSend(message);
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.conversation?.messages ?? const <ChatMessage>[];
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: messages.isEmpty
                  ? _buildChatWelcome(theme)
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                      itemCount: messages.length + (widget.isSending ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == messages.length) {
                          return const _TypingIndicator();
                        }
                        return _MessageBubble(message: messages[index]);
                      },
                    ),
            ),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE4E7F0)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x090E1740),
                          blurRadius: 20,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('chat-message-input'),
                            controller: _messageController,
                            minLines: 1,
                            maxLines: 5,
                            textCapitalization: TextCapitalization.sentences,
                            onSubmitted: (_) => _submit(),
                            decoration: const InputDecoration(
                              hintText: 'Ask me anything…',
                              filled: false,
                              contentPadding: EdgeInsets.fromLTRB(
                                18,
                                17,
                                8,
                                17,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: IconButton.filled(
                            tooltip: 'Send message',
                            onPressed: widget.isSending ? null : _submit,
                            icon: const Icon(Icons.arrow_upward_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 9),
                  const Text(
                    'Aster can make mistakes. Check important information.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF9299AA), fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChatWelcome(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: const Color(0xFFE9ECFF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Color(0xFF5265E8),
              size: 30,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'What’s on your mind?',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: const Color(0xFF252C47),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Ask a question, share a challenge, or start with an idea.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF7B8398)),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final color = message.isError
        ? const Color(0xFFFFF3F0)
        : isUser
        ? const Color(0xFF5265E8)
        : Colors.white;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              width: 30,
              height: 30,
              margin: const EdgeInsets.only(right: 10, top: 3),
              decoration: BoxDecoration(
                color: message.isError
                    ? const Color(0xFFFFE1DA)
                    : const Color(0xFFE9ECFF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                message.isError
                    ? Icons.warning_amber_rounded
                    : Icons.auto_awesome_rounded,
                size: 17,
                color: message.isError
                    ? const Color(0xFFB34F3F)
                    : const Color(0xFF5265E8),
              ),
            ),
          ],
          Flexible(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 620),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(18).copyWith(
                  bottomRight: isUser ? const Radius.circular(5) : null,
                  bottomLeft: !isUser ? const Radius.circular(5) : null,
                ),
                border: !isUser && !message.isError
                    ? Border.all(color: const Color(0xFFE9EBF2))
                    : null,
              ),
              child: SelectableText(
                message.text,
                style: TextStyle(
                  color: isUser
                      ? Colors.white
                      : message.isError
                      ? const Color(0xFF873E34)
                      : const Color(0xFF303750),
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(left: 40, bottom: 14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: 25,
          height: 25,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({
    required this.conversations,
    required this.onConversationSelected,
    required this.onNewChat,
    super.key,
  });

  final List<AssistantConversation> conversations;
  final ValueChanged<AssistantConversation> onConversationSelected;
  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pick up where you left off.',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: const Color(0xFF252C47),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your conversations from this session are listed here.',
                  style: TextStyle(color: Color(0xFF7B8398)),
                ),
                const SizedBox(height: 22),
                if (conversations.isEmpty)
                  _EmptyState(
                    icon: Icons.history_rounded,
                    title: 'No conversations yet',
                    subtitle:
                        'Start a conversation and it will be ready for you here.',
                    actionLabel: 'Start a chat',
                    onAction: onNewChat,
                  )
                else
                  ...conversations.map(
                    (conversation) => _ConversationTile(
                      conversation: conversation,
                      onTap: () => onConversationSelected(conversation),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.conversation, required this.onTap});

  final AssistantConversation conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lastMessage = conversation.messages.isEmpty
        ? 'No messages yet'
        : conversation.messages.last.text;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE9EBF2)),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 6),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFF0F1FF),
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(
            Icons.chat_bubble_outline_rounded,
            color: Color(0xFF596AE0),
          ),
        ),
        title: Text(
          conversation.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xFF252C47),
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            lastMessage,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF838A9B)),
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: Color(0xFF969DAE),
        ),
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.endpoint,
    required this.onSaveEndpoint,
    super.key,
  });

  final String endpoint;
  final ValueChanged<String> onSaveEndpoint;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _endpointController;

  @override
  void initState() {
    super.initState();
    _endpointController = TextEditingController(text: widget.endpoint);
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.endpoint != widget.endpoint &&
        _endpointController.text != widget.endpoint) {
      _endpointController.text = widget.endpoint;
    }
  }

  @override
  void dispose() {
    _endpointController.dispose();
    super.dispose();
  }

  void _save() {
    widget.onSaveEndpoint(_endpointController.text);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Server address saved for this session.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Make Aster work for you.',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: const Color(0xFF252C47),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Configure how the app connects to your assistant.',
                  style: TextStyle(color: Color(0xFF7B8398)),
                ),
                const SizedBox(height: 24),
                Card(
                  color: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: Color(0xFFE9EBF2)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.link_rounded, color: Color(0xFF596AE0)),
                            SizedBox(width: 10),
                            Text(
                              'Assistant server',
                              style: TextStyle(
                                color: Color(0xFF252C47),
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        TextField(
                          key: const ValueKey('server-endpoint-input'),
                          controller: _endpointController,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Chat API endpoint',
                            hintText: 'http://127.0.0.1:5000/chat',
                            prefixIcon: Icon(Icons.language_rounded),
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'For an Android emulator, use '
                          'http://10.0.2.2:5000/chat. For a physical device, '
                          'use your computer’s local network address.',
                          style: TextStyle(
                            color: Color(0xFF7B8398),
                            height: 1.5,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: _save,
                          icon: const Icon(Icons.check_rounded),
                          label: const Text('Save settings'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const _InfoCard(
                  icon: Icons.lock_outline_rounded,
                  title: 'Your chats stay on this device',
                  description:
                      'Conversation history is kept in memory for this session '
                      'and is cleared when you close the app.',
                ),
                const SizedBox(height: 12),
                const _InfoCard(
                  icon: Icons.verified_user_outlined,
                  title: 'A note about AI',
                  description:
                      'AI responses can be inaccurate. Review important '
                      'information before relying on it.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F1FF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF596AE0)),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF303750),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(
                    color: Color(0xFF6F7892),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE9EBF2)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: const Color(0xFF737FA2)),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF303750),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF7B8398), height: 1.4),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
