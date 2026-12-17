import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

void main() => runApp(const TgCloneApp());

class AppSettings {
  bool darkTheme = false;
  double fontSize = 15.0;
  int bgIndex = 0;

  static const _bgColorsLight = [
    Color(0xFFD7E4EE),
    Color(0xFFE6EFEA),
    Color(0xFFF3E8EE),
    Color(0xFFF7EFE1),
  ];

  static const _bgColorsDark = [
    Color(0xFF0E1621),
    Color(0xFF131F24),
    Color(0xFF1D1524),
    Color(0xFF1A1C1E),
  ];

  Color get chatBackground =>
      darkTheme ? _bgColorsDark[bgIndex % _bgColorsDark.length] : _bgColorsLight[bgIndex % _bgColorsLight.length];
}

class TgCloneApp extends StatefulWidget {
  const TgCloneApp({super.key});

  @override
  State<TgCloneApp> createState() => _TgCloneAppState();
}

class _TgCloneAppState extends State<TgCloneApp> {
  final _settings = AppSettings();

  void _updateSettings(void Function(AppSettings s) fn) {
    setState(() {
      fn(_settings);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _settings.darkTheme;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        brightness: Brightness.light,
        primaryColor: const Color(0xFF517DA2),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF517DA2),
          foregroundColor: Colors.white,
          elevation: 1,
        ),
        scaffoldBackgroundColor: Colors.white,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: const Color(0xFF212D3B),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF212D3B),
          foregroundColor: Colors.white,
          elevation: 1,
        ),
        scaffoldBackgroundColor: const Color(0xFF17212B),
      ),
      home: NicknameScreen(
        settings: _settings,
        onSettingsChanged: _updateSettings,
      ),
    );
  }
}

class NicknameScreen extends StatefulWidget {
  final AppSettings settings;
  final void Function(void Function(AppSettings s)) onSettingsChanged;

  const NicknameScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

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
        builder: (_) => ChatListScreen(
          nickname: nickname,
          settings: widget.settings,
          onSettingsChanged: widget.onSettingsChanged,
        ),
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
      appBar: AppBar(title: const Text('Ваш никнейм')),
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
  final AppSettings settings;
  final void Function(void Function(AppSettings s)) onSettingsChanged;

  const ChatListScreen({
    super.key,
    required this.nickname,
    required this.settings,
    required this.onSettingsChanged,
  });

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  static const _serverUrl = 'ws://10.0.2.2:8080';

  final _chats = [
    {
      'room': 'favorites',
      'name': 'Избранное',
      'last': 'Заметки и ссылки',
      'time': '14:20',
      'color': Colors.blue,
      'pinned': true,
      'unread': 0,
    },
    {
      'room': 'general',
      'name': 'Общий чат',
      'last': 'Комната для всех участников',
      'time': '14:15',
      'color': Colors.teal,
      'pinned': false,
      'unread': 0,
    },
    {
      'room': 'random',
      'name': 'Флудилка',
      'last': 'Отдельная комната №3',
      'time': '14:05',
      'color': Colors.deepOrange,
      'pinned': false,
      'unread': 0,
    },
  ];

  static const _avatarColors = [
    Colors.purple,
    Colors.indigo,
    Colors.green,
    Colors.brown,
    Colors.pink,
  ];

  String? _activeRoomId;
  WebSocketChannel? _lobbyChannel;
  StreamSubscription? _lobbySub;
  Timer? _lobbyReconnect;

  @override
  void initState() {
    super.initState();
    _connectLobby();
  }

  void _connectLobby() {
    _lobbySub?.cancel();
    try {
      _lobbyChannel?.sink.close();
    } catch (_) {}

    try {
      final ch = WebSocketChannel.connect(Uri.parse(_serverUrl));
      _lobbyChannel = ch;
      for (final c in _chats) {
        ch.sink.add(jsonEncode({
          'type': 'join',
          'room': c['room'],
          'nickname': widget.nickname,
        }));
      }
      _lobbySub = ch.stream.listen(
        (raw) {
          dynamic decoded;
          try {
            decoded = jsonDecode(raw as String);
          } catch (_) {
            return;
          }
          if (decoded is! Map) return;

          if (decoded['type'] == 'room_created' && decoded['room'] is Map) {
            final r = decoded['room'];
            final rId = (r['id'] ?? '').toString();
            final rName = (r['name'] ?? rId).toString();
            if (rId.isNotEmpty && !_chats.any((x) => x['room'] == rId)) {
              setState(() {
                _chats.add({
                  'room': rId,
                  'name': rName,
                  'last': 'Новая комната',
                  'time': '',
                  'color': _avatarColors[_chats.length % _avatarColors.length],
                  'pinned': false,
                  'unread': 0,
                });
              });
              try {
                ch.sink.add(jsonEncode({
                  'type': 'join',
                  'room': rId,
                  'nickname': widget.nickname,
                }));
              } catch (_) {}
            }
            return;
          }

          if (decoded['type'] == 'message') {
            final rId = (decoded['room'] ?? '').toString();
            final idx = _chats.indexWhere((x) => x['room'] == rId);
            if (idx == -1) return;

            final sender = (decoded['sender'] ?? '').toString();
            final text = (decoded['text'] ?? '').toString();
            final time = (decoded['time'] ?? '').toString();

            setState(() {
              _chats[idx]['last'] = '$sender: $text';
              if (time.isNotEmpty) _chats[idx]['time'] = time;
              if (_activeRoomId != rId && sender != widget.nickname) {
                final prev = (_chats[idx]['unread'] ?? 0) as int;
                _chats[idx]['unread'] = prev + 1;
              }
              _sortChats();
            });
          }
        },
        onDone: _scheduleLobbyReconnect,
        onError: (_) => _scheduleLobbyReconnect(),
      );
    } catch (_) {
      _scheduleLobbyReconnect();
    }
  }

  void _scheduleLobbyReconnect() {
    if (!mounted) return;
    _lobbyReconnect?.cancel();
    _lobbyReconnect = Timer(const Duration(seconds: 3), _connectLobby);
  }

  void _sortChats() {
    _chats.sort((a, b) {
      final pinA = (a['pinned'] == true) ? 1 : 0;
      final pinB = (b['pinned'] == true) ? 1 : 0;
      return pinB.compareTo(pinA);
    });
  }

  void _togglePin(int index) {
    setState(() {
      _chats[index]['pinned'] = !(_chats[index]['pinned'] == true);
      _sortChats();
    });
  }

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
                  labelText: 'Код комнаты',
                  hintText: 'Например, friends-1',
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

                if (!_chats.any((x) => x['room'] == roomId)) {
                  setState(() {
                    _chats.insert(0, {
                      'room': roomId,
                      'name': title,
                      'last': 'Комната #$roomId',
                      'time': '',
                      'color': _avatarColors[_chats.length % _avatarColors.length],
                      'pinned': false,
                      'unread': 0,
                    });
                    _sortChats();
                  });
                }

                try {
                  _lobbyChannel?.sink.add(jsonEncode({
                    'type': 'create_room',
                    'room': roomId,
                    'name': title,
                  }));
                } catch (_) {}

                Navigator.pop(ctx);
              },
              child: const Text('Создать'),
            ),
          ],
        );
      },
    );
  }

  void _openSettingsSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx2, setSheetState) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Настройки интерфейса',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  SwitchListTile(
                    title: const Text('Тёмная тема'),
                    value: widget.settings.darkTheme,
                    onChanged: (v) {
                      widget.onSettingsChanged((s) => s.darkTheme = v);
                      setSheetState(() {});
                    },
                  ),
                  const Text('Размер шрифта сообщений'),
                  Slider(
                    min: 13,
                    max: 21,
                    divisions: 8,
                    label: widget.settings.fontSize.round().toString(),
                    value: widget.settings.fontSize,
                    onChanged: (v) {
                      widget.onSettingsChanged((s) => s.fontSize = v);
                      setSheetState(() {});
                    },
                  ),
                  const Text('Фон экрана чата'),
                  const SizedBox(height: 8),
                  Row(
                    children: [0, 1, 2, 3].map((i) {
                      final selected = widget.settings.bgIndex == i;
                      return GestureDetector(
                        onTap: () {
                          widget.onSettingsChanged((s) => s.bgIndex = i);
                          setSheetState(() {});
                        },
                        child: Container(
                          width: 36,
                          height: 36,
                          margin: const EdgeInsets.only(right: 10),
                          decoration: BoxDecoration(
                            color: Colors.primaries[i * 3 % Colors.primaries.length].shade100,
                            shape: BoxShape.circle,
                            border: selected
                                ? Border.all(color: const Color(0xFF517DA2), width: 3)
                                : null,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openChat(Map chat) async {
    final rId = chat['room'].toString();
    setState(() {
      _activeRoomId = rId;
      chat['unread'] = 0;
    });

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          roomId: rId,
          chatTitle: chat['name'].toString(),
          nickname: widget.nickname,
          settings: widget.settings,
          onLastMessage: (preview, time) {
            if (!mounted) return;
            setState(() {
              chat['last'] = preview;
              if (time.isNotEmpty) chat['time'] = time;
            });
          },
        ),
      ),
    );

    if (mounted) {
      setState(() {
        _activeRoomId = null;
        chat['unread'] = 0;
      });
    }
  }

  @override
  void dispose() {
    _lobbyReconnect?.cancel();
    _lobbySub?.cancel();
    try {
      _lobbyChannel?.sink.close();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Telegram', style: TextStyle(fontWeight: FontWeight.w600)),
        actions: [
          IconButton(
            icon: const Icon(Icons.palette_outlined),
            onPressed: _openSettingsSheet,
          ),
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
                  MaterialPageRoute(
                    builder: (_) => NicknameScreen(
                      settings: widget.settings,
                      onSettingsChanged: widget.onSettingsChanged,
                    ),
                  ),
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
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Настройки темы и шрифта'),
              onTap: () {
                Navigator.pop(context);
                _openSettingsSheet();
              },
            ),
          ],
        ),
      ),
      body: ListView.separated(
        itemCount: _chats.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 76),
        itemBuilder: (context, index) {
          final chat = _chats[index];
          final unread = (chat['unread'] ?? 0) as int;
          final pinned = chat['pinned'] == true;

          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            leading: CircleAvatar(
              radius: 26,
              backgroundColor: chat['color'] as Color,
              child: Text(
                chat['name'].toString()[0].toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    chat['name'].toString(),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (pinned)
                  const Icon(Icons.push_pin, size: 15, color: Colors.grey),
              ],
            ),
            subtitle: Text(
              chat['last'].toString(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  chat['time'].toString(),
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                if (unread > 0) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF54A9EB),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      unread.toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            onTap: () => _openChat(chat),
            onLongPress: () => _togglePin(index),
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
  final AppSettings settings;
  final void Function(String preview, String time)? onLastMessage;

  const ChatScreen({
    super.key,
    required this.roomId,
    required this.chatTitle,
    required this.nickname,
    required this.settings,
    this.onLastMessage,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _serverUrl = 'ws://10.0.2.2:8080';
  static const _quickEmojis = ['👍', '❤️', '😂', '🔥'];
  static final _drafts = {};

  final _controller = TextEditingController();
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  final _messages = [];
  final _pendingQueue = [];

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;
  Timer? _typingClearTimer;
  Timer? _heartbeatTimer;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  bool _isDisposed = false;
  bool _connected = false;
  bool _searching = false;
  bool _showScrollDown = false;
  String _searchQuery = '';
  String? _typingUser;
  Map? _replyTarget;
  String? _editingId;

  @override
  void initState() {
    super.initState();
    final savedDraft = _drafts[widget.roomId];
    if (savedDraft is String && savedDraft.isNotEmpty) {
      _controller.text = savedDraft;
    }

    _scrollController.addListener(() {
      if (!_scrollController.hasClients) return;
      final offsetFromBottom =
          _scrollController.position.maxScrollExtent - _scrollController.offset;
      final shouldShow = offsetFromBottom > 220;
      if (shouldShow != _showScrollDown && mounted) {
        setState(() => _showScrollDown = shouldShow);
      }
    });

    _connect();
  }

  void _connect() {
    if (_isDisposed) return;

    _sub?.cancel();
    _heartbeatTimer?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {}

    try {
      final ch = WebSocketChannel.connect(Uri.parse(_serverUrl));
      _channel = ch;

      ch.sink.add(jsonEncode({
        'type': 'join',
        'room': widget.roomId,
        'nickname': widget.nickname,
        'roomName': widget.chatTitle,
      }));

      setState(() => _connected = true);
      _flushQueue();

      _heartbeatTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        if (!_isDisposed && _connected && _channel != null) {
          try {
            _channel!.sink.add(jsonEncode({'type': 'ping'}));
          } catch (_) {}
        }
      });

      _sub = ch.stream.listen(
        (raw) {
          if (_isDisposed) return;
          dynamic decoded;
          try {
            decoded = jsonDecode(raw as String);
          } catch (_) {
            return;
          }
          if (decoded is! Map) return;
          if (decoded['type'] == 'pong') return;

          if (decoded['type'] == 'history' && decoded['room'] == widget.roomId) {
            final items = decoded['messages'];
            if (items is List) {
              setState(() {
                _messages
                  ..clear()
                  ..addAll(items);
              });
              _scrollToBottom(jump: true);
            }
            return;
          }

          if (decoded['type'] == 'message' && decoded['room'] == widget.roomId) {
            final msgId = decoded['id'];
            setState(() {
              _typingUser = null;
              final existingIdx = _messages.indexWhere((m) => m['id'] == msgId);
              if (existingIdx != -1) {
                _messages[existingIdx] = decoded;
              } else {
                _messages.add(decoded);
              }
            });
            widget.onLastMessage?.call(
              '${decoded['sender'] ?? ''}: ${decoded['text'] ?? ''}',
              (decoded['time'] ?? '').toString(),
            );
            _scrollToBottom();
            return;
          }

          if (decoded['type'] == 'edit' && decoded['room'] == widget.roomId) {
            final idx = _messages.indexWhere((m) => m['id'] == decoded['id']);
            if (idx != -1) {
              setState(() {
                _messages[idx]['text'] = decoded['text'];
                _messages[idx]['edited'] = true;
              });
            }
            return;
          }

          if (decoded['type'] == 'delete' && decoded['room'] == widget.roomId) {
            setState(() {
              _messages.removeWhere((m) => m['id'] == decoded['id']);
            });
            return;
          }

          if (decoded['type'] == 'reaction' && decoded['room'] == widget.roomId) {
            final idx = _messages.indexWhere((m) => m['id'] == decoded['id']);
            if (idx != -1) {
              setState(() {
                _messages[idx]['reactions'] = decoded['reactions'] ?? {};
              });
            }
            return;
          }

          if (decoded['type'] == 'typing' && decoded['room'] == widget.roomId) {
            final who = (decoded['sender'] ?? '').toString();
            if (who.isNotEmpty && who != widget.nickname) {
              setState(() => _typingUser = who);
              _typingClearTimer?.cancel();
              _typingClearTimer = Timer(const Duration(seconds: 2), () {
                if (!_isDisposed && mounted) {
                  setState(() => _typingUser = null);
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
    if (_connected && mounted) {
      setState(() => _connected = false);
    }
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 2), _connect);
  }

  void _flushQueue() {
    if (!_connected || _channel == null || _pendingQueue.isEmpty) return;
    final copy = List.from(_pendingQueue);
    _pendingQueue.clear();
    for (final pkt in copy) {
      try {
        _channel!.sink.add(jsonEncode(pkt));
      } catch (_) {
        _pendingQueue.add(pkt);
      }
    }
  }

  void _sendRaw(Map pkt) {
    if (_connected && _channel != null) {
      try {
        _channel!.sink.add(jsonEncode(pkt));
        return;
      } catch (_) {
        _scheduleReconnect();
      }
    }
    if (pkt['type'] == 'message') {
      _pendingQueue.add(pkt);
    }
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (jump) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onTextChanged(String val) {
    _drafts[widget.roomId] = val;
    if (!_connected) return;
    final now = DateTime.now();
    if (now.difference(_lastTypingSent).inMilliseconds > 1200) {
      _lastTypingSent = now;
      _sendRaw({
        'type': 'typing',
        'room': widget.roomId,
        'sender': widget.nickname,
      });
    }
  }

  void _submitInput() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    if (_editingId != null) {
      final targetId = _editingId;
      setState(() {
        final idx = _messages.indexWhere((m) => m['id'] == targetId);
        if (idx != -1) {
          _messages[idx]['text'] = text;
          _messages[idx]['edited'] = true;
        }
        _editingId = null;
      });
      _sendRaw({
        'type': 'edit',
        'room': widget.roomId,
        'id': targetId,
        'text': text,
      });
      _controller.clear();
      _drafts[widget.roomId] = '';
      return;
    }

    final now = TimeOfDay.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final msgId = '${DateTime.now().microsecondsSinceEpoch}';

    final msg = {
      'id': msgId,
      'type': 'message',
      'room': widget.roomId,
      'sender': widget.nickname,
      'text': text,
      'time': timeStr,
      'replyTo': _replyTarget,
      'reactions': {},
      'edited': false,
    };

    setState(() {
      _messages.add(msg);
      _replyTarget = null;
    });

    widget.onLastMessage?.call('${widget.nickname}: $text', timeStr);
    _sendRaw(msg);
    _controller.clear();
    _drafts[widget.roomId] = '';
    _scrollToBottom();
  }

  void _showMessageActions(Map m) {
    final senderName = (m['sender'] ?? '').toString();
    final isMe = senderName == widget.nickname;
    final text = (m['text'] ?? '').toString();
    final msgId = m['id'];

    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: _quickEmojis.map((emo) {
                    return InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        _sendRaw({
                          'type': 'reaction',
                          'room': widget.roomId,
                          'id': msgId,
                          'emoji': emo,
                          'user': widget.nickname,
                        });
                      },
                      child: Text(emo, style: const TextStyle(fontSize: 26)),
                    );
                  }).toList(),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('Ответить'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _editingId = null;
                    _replyTarget = {'sender': senderName, 'text': text};
                  });
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Копировать'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: text));
                  Navigator.pop(ctx);
                },
              ),
              if (isMe)
                ListTile(
                  leading: const Icon(Icons.edit),
                  title: const Text('Редактировать'),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _replyTarget = null;
                      _editingId = msgId?.toString();
                      _controller.text = text;
                    });
                  },
                ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('Удалить', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _messages.removeWhere((x) => x['id'] == msgId);
                  });
                  _sendRaw({
                    'type': 'delete',
                    'room': widget.roomId,
                    'id': msgId,
                  });
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    _reconnectTimer?.cancel();
    _typingClearTimer?.cancel();
    _heartbeatTimer?.cancel();
    _sub?.cancel();
    try {
      _channel?.sink.close();
    } catch (_) {}
    _controller.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleMessages = _searchQuery.isEmpty
        ? _messages
        : _messages
            .where((m) => (m['text'] ?? '')
                .toString()
                .toLowerCase()
                .contains(_searchQuery.toLowerCase()))
            .toList();

    final statusText = _typingUser != null
        ? '$_typingUser печатает...'
        : (_connected ? '${widget.nickname} • #${widget.roomId}' : 'Переподключение...');

    return Scaffold(
      backgroundColor: widget.settings.chatBackground,
      appBar: AppBar(
        titleSpacing: 0,
        title: _searching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: 'Поиск в чате...',
                  hintStyle: TextStyle(color: Colors.white70),
                  border: InputBorder.none,
                ),
                onChanged: (v) => setState(() => _searchQuery = v),
              )
            : Row(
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
        actions: [
          IconButton(
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _searching = !_searching;
                if (!_searching) {
                  _searchQuery = '';
                  _searchController.clear();
                }
              });
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(10),
                  itemCount: visibleMessages.length,
                  itemBuilder: (context, index) {
                    final m = visibleMessages[index];
                    final senderName = (m['sender'] ?? 'Аноним').toString();
                    final isMe = senderName == widget.nickname;
                    final reply = m['replyTo'];
                    final reactions = m['reactions'];
                    final isEdited = m['edited'] == true;

                    final bubbleColor = isMe
                        ? (widget.settings.darkTheme
                            ? const Color(0xFF2B5278)
                            : const Color(0xFFEFFEDD))
                        : (widget.settings.darkTheme
                            ? const Color(0xFF182533)
                            : Colors.white);

                    return GestureDetector(
                      onLongPress: () => _showMessageActions(m),
                      child: Align(
                        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.78,
                          ),
                          decoration: BoxDecoration(
                            color: bubbleColor,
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
                                      color: Color(0xFF54A9EB),
                                    ),
                                  ),
                                ),
                              if (reply is Map)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.black12,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${reply['sender'] ?? ''}: ${reply['text'] ?? ''}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              Wrap(
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.end,
                                spacing: 8,
                                children: [
                                  Text(
                                    (m['text'] ?? '').toString(),
                                    style: TextStyle(fontSize: widget.settings.fontSize),
                                  ),
                                  Text(
                                    '${isEdited ? 'изм. ' : ''}${m['time'] ?? ''}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                              if (reactions is Map && reactions.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Wrap(
                                    spacing: 4,
                                    children: reactions.entries.map((e) {
                                      final cnt = e.value is List ? (e.value as List).length : 1;
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black12,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          '${e.key} $cnt',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (_replyTarget != null || _editingId != null)
                Container(
                  color: widget.settings.darkTheme
                      ? const Color(0xFF1F2C3A)
                      : Colors.grey.shade100,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        _editingId != null ? Icons.edit : Icons.reply,
                        size: 18,
                        color: const Color(0xFF517DA2),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _editingId != null
                              ? 'Редактирование сообщения'
                              : 'Ответ ${_replyTarget?['sender'] ?? ''}: ${_replyTarget?['text'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          setState(() {
                            _replyTarget = null;
                            _editingId = null;
                            _controller.clear();
                          });
                        },
                      ),
                    ],
                  ),
                ),
              Container(
                color: widget.settings.darkTheme
                    ? const Color(0xFF17212B)
                    : Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        onChanged: _onTextChanged,
                        decoration: const InputDecoration(
                          hintText: 'Сообщение',
                          border: InputBorder.none,
                        ),
                        onSubmitted: (_) => _submitInput(),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        _editingId != null ? Icons.check : Icons.send,
                        color: const Color(0xFF54A9EB),
                      ),
                      onPressed: _submitInput,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_showScrollDown)
            Positioned(
              right: 14,
              bottom: 70,
              child: FloatingActionButton.small(
                backgroundColor: const Color(0xFF517DA2),
                onPressed: () => _scrollToBottom(),
                child: const Icon(Icons.arrow_downward, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}
