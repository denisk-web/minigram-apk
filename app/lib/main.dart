import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

void main() => runApp(const TgCloneApp());

class TgCloneApp extends StatelessWidget {
  const TgCloneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF517DA2),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF517DA2),
          foregroundColor: Colors.white,
          elevation: 1,
        ),
        scaffoldBackgroundColor: Colors.white,
      ),
      home: const NicknameScreen(),
    );
  }
}

class NicknameScreen extends StatefulWidget {
  const NicknameScreen({super.key});

  @override
  State<NicknameScreen> createState() => _NicknameScreenState();
}

class _NicknameScreenState extends State<NicknameScreen> {
  final _nameController = TextEditingController();

  void _continueToChats() {
    final raw = _nameController.text.trim();
    final nickname = raw.isEmpty ? 'Гость' : raw;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ChatListScreen(nickname: nickname),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ваш никнейм'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CircleAvatar(
              radius: 40,
              backgroundColor: Color(0xFF54A9EB),
              child: Icon(Icons.person_add_alt_1, color: Colors.white, size: 40),
            ),
            const SizedBox(height: 20),
            const Text(
              'Как вас будут видеть в чатах?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Никнейм',
                hintText: 'Например, Алексей',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _continueToChats(),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF517DA2),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _continueToChats,
              child: const Text('Продолжить', style: TextStyle(fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }
}

class ChatListScreen extends StatefulWidget {
  final String nickname;
  const ChatListScreen({super.key, required this.nickname});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final List> _chats = [
    {
      'room': 'favorites',
      'name': 'Избранное',
      'last': 'Заметки и ссылки',
      'time': '14:20',
      'color': Colors.blue,
    },
    {
      'room': 'general',
      'name': 'Общий чат',
      'last': 'Комната для всех участников',
      'time': '14:15',
      'color': Colors.teal,
    },
    {
      'room': 'random',
      'name': 'Флудилка',
      'last': 'Отдельная комната №3',
      'time': '14:05',
      'color': Colors.deepOrange,
    },
  ];

  static const List<Color> _avatarColors = [
    Colors.purple,
    Colors.indigo,
    Colors.green,
    Colors.brown,
    Colors.pink,
  ];

  void _openCreateRoomDialog() {
    final titleController = TextEditingController();
    final roomController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Новая комната'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Название чата',
                  hintText: 'Например, Друзья',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: roomController,
                decoration: const InputDecoration(
                  labelText: 'Код комнаты (общий для всех)',
                  hintText: 'Например, friends-2026',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () {
                final title = titleController.text.trim();
                final rawRoom = roomController.text.trim();
                final roomId = rawRoom.isNotEmpty
                    ? rawRoom
                    : title.toLowerCase().replaceAll(RegExp(r'\s+'), '-');

                if (title.isEmpty || roomId.isEmpty) return;

                final now = TimeOfDay.now();
                final timeStr =
                    '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

                setState(() {
                  _chats.insert(0, {
                    'room': roomId,
                    'name': title,
                    'last': 'Комната #$roomId',
                    'time': timeStr,
                    'color': _avatarColors[_chats.length % _avatarColors.length],
                  });
                });

                Navigator.pop(ctx);
              },
              child: const Text('Создать'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Telegram',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.search), onPressed: () {}),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            UserAccountsDrawerHeader(
              decoration: const BoxDecoration(color: Color(0xFF517DA2)),
              accountName: Text(
                widget.nickname,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              accountEmail: const Text('В сети'),
              currentAccountPicture: CircleAvatar(
                backgroundColor: const Color(0xFF3E6586),
                child: Text(
                  widget.nickname[0].toUpperCase(),
                  style: const TextStyle(color: Colors.white, fontSize: 28),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Сменить никнейм'),
              onTap: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const NicknameScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_comment),
              title: const Text('Создать комнату'),
              onTap: () {
                Navigator.pop(context);
                _openCreateRoomDialog();
              },
            ),
            const ListTile(leading: Icon(Icons.bookmark_border), title: Text('Избранное')),
            const ListTile(leading: Icon(Icons.settings), title: Text('Настройки')),
          ],
        ),
      ),
      body: ListView.separated(
        itemCount: _chats.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 76),
        itemBuilder: (context, index) {
          final chat = _chats[index];
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            leading: CircleAvatar(
              radius: 26,
              backgroundColor: chat['color'] as Color,
              child: Text(
                (chat['name'] as String)[0].toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              chat['name'] as String,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              chat['last'] as String,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text(
              chat['time'] as String,
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatScreen(
                  roomId: chat['room'] as String,
                  chatTitle: chat['name'] as String,
                  nickname: widget.nickname,
                ),
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF54A9EB),
        child: const Icon(Icons.edit, color: Colors.white),
        onPressed: _openCreateRoomDialog,
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  final String roomId;
  final String chatTitle;
  final String nickname;

  const ChatScreen({
    super.key,
    required this.roomId,
    required this.chatTitle,
    required this.nickname,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _messages = [];

  // Замените на адрес вашего сервера (ws://IP:8080 или wss://ваш-домен)
  static const String _serverUrl = 'ws://10.0.2.2:8080';

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;
  Timer? _typingClearTimer;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isDisposed = false;
  bool _connected = false;
  String? _typingUser;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    if (_isDisposed) return;

    _sub?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {}

    try {
      final channel = WebSocketChannel.connect(Uri.parse(_serverUrl));
      _channel = channel;

      channel.sink.add(
        jsonEncode({
          'type': 'join',
          'room': widget.roomId,
        }),
      );

      setState(() {
        _connected = true;
      });

      _sub = channel.stream.listen(
        (data) {
          if (_isDisposed) return;
          dynamic decoded;
          try {
            decoded = jsonDecode(data as String);
          } catch (_) {
            return;
          }
          if (decoded is! Map) return;

          if (decoded['type'] == 'history' && decoded['room'] == widget.roomId) {
            final items = decoded['messages'];
            if (items is List) {
              setState(() {
                _messages
                  ..clear()
                  ..addAll(items);
              });
            }
            return;
          }

          if (decoded['type'] == 'message' && decoded['room'] == widget.roomId) {
            setState(() {
              _typingUser = null;
              _messages.add(decoded);
            });
            return;
          }

          if (decoded['type'] == 'typing' && decoded['room'] == widget.roomId) {
            final who = (decoded['sender'] ?? '').toString();
            if (who.isNotEmpty && who != widget.nickname) {
              setState(() {
                _typingUser = who;
              });
              _typingClearTimer?.cancel();
              _typingClearTimer = Timer(const Duration(seconds: 2), () {
                if (!_isDisposed && mounted) {
                  setState(() {
                    _typingUser = null;
                  });
                }
              });
            }
          }
        },
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_isDisposed) return;
    if (_connected) {
      setState(() {
        _connected = false;
      });
    }
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 2), _connect);
  }

  void _onTextChanged(String _) {
    if (!_connected || _channel == null) return;
    final now = DateTime.now();
    if (now.difference(_lastTypingSent).inMilliseconds > 1200) {
      _lastTypingSent = now;
      try {
        _channel!.sink.add(
          jsonEncode({
            'type': 'typing',
            'room': widget.roomId,
            'sender': widget.nickname,
          }),
        );
      } catch (_) {}
    }
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty || _channel == null) return;

    final now = TimeOfDay.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final msg = {
      'type': 'message',
      'room': widget.roomId,
      'sender': widget.nickname,
      'text': text,
      'time': timeStr,
    };

    try {
      _channel!.sink.add(jsonEncode(msg));
      _controller.clear();
    } catch (_) {
      _scheduleReconnect();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _reconnectTimer?.cancel();
    _typingClearTimer?.cancel();
    _sub?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {}
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusText = _typingUser != null
        ? '$_typingUser печатает...'
        : (_connected ? '${widget.nickname} • #${widget.roomId}' : 'Переподключение...');

    return Scaffold(
      backgroundColor: const Color(0xFFD7E4EE),
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFF3E6586),
              child: Text(
                widget.chatTitle[0].toUpperCase(),
                style: const TextStyle(color: Colors.white),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.chatTitle,
                    style: const TextStyle(fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    statusText,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(10),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final m = _messages[index];
                final senderName = (m['sender'] ?? 'Аноним').toString();
                final isMe = senderName == widget.nickname;

                return Align(
                  alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.75,
                    ),
                    decoration: BoxDecoration(
                      color: isMe ? const Color(0xFFEFFEDD) : Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(14),
                        topRight: const Radius.circular(14),
                        bottomLeft: Radius.circular(isMe ? 14 : 2),
                        bottomRight: Radius.circular(isMe ? 2 : 14),
                      ),
                      boxShadow: const [
                        BoxShadow(color: Colors.black12, blurRadius: 1),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!isMe)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Text(
                              senderName,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF517DA2),
                              ),
                            ),
                          ),
                        Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          spacing: 8,
                          children: [
                            Text(
                              (m['text'] ?? '').toString(),
                              style: const TextStyle(fontSize: 15),
                            ),
                            Text(
                              (m['time'] ?? '').toString(),
                              style: TextStyle(
                                fontSize: 11,
                                color: isMe
                                    ? const Color(0xFF5FA65A)
                                    : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.emoji_emotions_outlined,
                    color: Colors.grey,
                  ),
                  onPressed: () {},
                ),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    onChanged: _onTextChanged,
                    decoration: const InputDecoration(
                      hintText: 'Сообщение',
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send, color: Color(0xFF517DA2)),
                  onPressed: _sendMessage,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
