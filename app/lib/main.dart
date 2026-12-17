import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

void main() => runApp(const TgCloneApp());

class AppSettings {
  bool darkTheme = false;
  double fontSize = 15.5;
  int bgIndex = 0;

  static const _gradientsLight = [
    [Color(0xFFD6E5F0), Color(0xFFB7D2E8)],
    [Color(0xFFE3EFE8), Color(0xFFC2DDD0)],
    [Color(0xFFEDE4F5), Color(0xFFD5C5EA)],
    [Color(0xFFF6ECE0), Color(0xFFE8D3BA)],
  ];

  static const _gradientsDark = [
    [Color(0xFF0E1621), Color(0xFF162536)],
    [Color(0xFF121E28), Color(0xFF1B303A)],
    [Color(0xFF191424), Color(0xFF281E3B)],
    [Color(0xFF1B1917), Color(0xFF2D2722)],
  ];

  LinearGradient get chatGradient {
    final idx = bgIndex % _gradientsLight.length;
    final colors = darkTheme ? _gradientsDark[idx] : _gradientsLight[idx];
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: colors,
    );
  }

  Color get chatBackground {
    final idx = bgIndex % _gradientsLight.length;
    return darkTheme ? _gradientsDark[idx][0] : _gradientsLight[idx][0];
  }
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
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF517DA2),
          brightness: Brightness.light,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF517DA2),
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 2,
        ),
        scaffoldBackgroundColor: Colors.white,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF54A9EB),
          brightness: Brightness.dark,
          surface: const Color(0xFF17212B),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF212D3B),
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 2,
        ),
        scaffoldBackgroundColor: const Color(0xFF17212B),
      ),
      home: PhoneAuthScreen(
        settings: _settings,
        onSettingsChanged: _updateSettings,
      ),
    );
  }
}

class PhoneAuthScreen extends StatefulWidget {
  final AppSettings settings;
  final void Function(void Function(AppSettings s)) onSettingsChanged;

  const PhoneAuthScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  @override
  State<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  static const _httpBaseUrl = '68996633de0030.app.lhr.life';

  final _codePrefixController = TextEditingController(text: '+7');
  final _phoneController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _smsCodeController = TextEditingController();

  bool _codeSent = false;
  bool _loading = false;
  String? _errorText;
  String? _devOtpHint;
  String _fullPhone = '';

  Future _postJson(String path, Map payload) async {
    final client = HttpClient();
    try {
      final uri = Uri.parse('$_httpBaseUrl$path');
      final req = await client.postUrl(uri);
      req.headers.set('Content-Type', 'application/json; charset=utf-8');
      req.write(jsonEncode(payload));
      final resp = await req.close();
      final bodyStr = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(bodyStr);
      if (decoded is Map) return decoded;
      return {'ok': false, 'error': 'Некорректный ответ сервера'};
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _requestSmsCode() async {
    final prefix = _codePrefixController.text.trim();
    final digits = _phoneController.text.trim();
    final combined = '$prefix $digits'.trim();
    final nick = _nicknameController.text.trim();

    if (digits.replaceAll(RegExp(r'\D'), '').length < 6) {
      setState(() => _errorText = 'Введите номер телефона');
      return;
    }

    setState(() {
      _loading = true;
      _errorText = null;
    });

    try {
      final res = await _postJson('/auth/request-code', {
        'phone': combined,
        'nickname': nick,
      });
      if (!mounted) return;
      if (res['ok'] == true) {
        setState(() {
          _loading = false;
          _codeSent = true;
          _fullPhone = (res['phone'] ?? combined).toString();
          _devOtpHint = res['devCode']?.toString();
        });
      } else {
        setState(() {
          _loading = false;
          _errorText = (res['error'] ?? 'Не удалось отправить код').toString();
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorText = 'Нет связи с сервером. Проверьте адрес и сеть.';
      });
    }
  }

  Future<void> _verifySmsCode() async {
    final code = _smsCodeController.text.trim();
    if (code.length < 4) {
      setState(() => _errorText = 'Введите код из SMS');
      return;
    }

    setState(() {
      _loading = true;
      _errorText = null;
    });

    try {
      final res = await _postJson('/auth/verify-code', {
        'phone': _fullPhone,
        'code': code,
        'nickname': _nicknameController.text.trim(),
      });
      if (!mounted) return;
      if (res['ok'] == true) {
        final verifiedNick = (res['nickname'] ?? 'Гость').toString();
        final verifiedPhone = (res['phone'] ?? _fullPhone).toString();
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => ChatListScreen(
              nickname: verifiedNick,
              phone: verifiedPhone,
              settings: widget.settings,
              onSettingsChanged: widget.onSettingsChanged,
            ),
          ),
        );
      } else {
        setState(() {
          _loading = false;
          _errorText = (res['error'] ?? 'Неверный код').toString();
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorText = 'Ошибка проверки кода. Повторите попытку.';
      });
    }
  }

  @override
  void dispose() {
    _codePrefixController.dispose();
    _phoneController.dispose();
    _nicknameController.dispose();
    _smsCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.settings.darkTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Telegram', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF212D3B) : const Color(0xFFF6F9FC),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: isDark ? Colors.white10 : Colors.black12,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.07),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 82,
                    height: 82,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF64B5F6), Color(0xFF3E6586)],
                      ),
                    ),
                    child: Icon(
                      _codeSent ? Icons.sms_rounded : Icons.phone_android_rounded,
                      color: Colors.white,
                      size: 38,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  _codeSent ? 'Код из SMS' : 'Ваш телефон',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  _codeSent
                      ? 'Мы отправили код подтверждения на $_fullPhone'
                      : 'Введите номер телефона и имя для входа в мессенджер',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 20),
                if (!_codeSent) ...[
                  Row(
                    children: [
                      SizedBox(
                        width: 82,
                        child: TextField(
                          controller: _codePrefixController,
                          keyboardType: TextInputType.phone,
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            labelText: 'Код',
                            filled: true,
                            fillColor: isDark ? const Color(0xFF17212B) : Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            labelText: 'Номер телефона',
                            hintText: '900 123-45-67',
                            prefixIcon: const Icon(Icons.phone_outlined),
                            filled: true,
                            fillColor: isDark ? const Color(0xFF17212B) : Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nicknameController,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: 'Ваш никнейм',
                      hintText: 'Например, Алексей',
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF17212B) : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onSubmitted: (_) => _requestSmsCode(),
                  ),
                ] else ...[
                  TextField(
                    controller: _smsCodeController,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    maxLength: 6,
                    style: const TextStyle(
                      fontSize: 22,
                      letterSpacing: 8,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      hintText: '000000',
                      counterText: '',
                      filled: true,
                      fillColor: isDark ? const Color(0xFF17212B) : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onSubmitted: (_) => _verifySmsCode(),
                  ),
                  if (_devOtpHint != null && _devOtpHint!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() {
                          _smsCodeController.text = _devOtpHint!;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF54A9EB).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Тестовый SMS-код: $_devOtpHint (нажмите, чтобы подставить)',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF54A9EB),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorText!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF517DA2),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _loading
                      ? null
                      : (_codeSent ? _verifySmsCode : _requestSmsCode),
                  child: _loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _codeSent ? 'Подтвердить код' : 'Получить SMS-код',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
                if (_codeSent) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () => setState(() {
                              _codeSent = false;
                              _smsCodeController.clear();
                              _errorText = null;
                            }),
                    child: const Text('Изменить номер телефона'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ChatListScreen extends StatefulWidget {
  final String nickname;
  final String phone;
  final AppSettings settings;
  final void Function(void Function(AppSettings s)) onSettingsChanged;

  const ChatListScreen({
    super.key,
    required this.nickname,
    required this.phone,
    required this.settings,
    required this.onSettingsChanged,
  });

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  static const _serverUrl = '68996633de0030.app.lhr.life';

  final _chats = [
    {
      'room': 'favorites',
      'name': 'Избранное',
      'last': 'Заметки и ссылки',
      'time': '14:20',
      'color': const Color(0xFF4A90E2),
      'pinned': true,
      'unread': 0,
    },
    {
      'room': 'general',
      'name': 'Общий чат',
      'last': 'Комната для всех участников',
      'time': '14:15',
      'color': const Color(0xFF26A69A),
      'pinned': false,
      'unread': 0,
    },
    {
      'room': 'random',
      'name': 'Флудилка',
      'last': 'Отдельная комната №3',
      'time': '14:05',
      'color': const Color(0xFFEF6C00),
      'pinned': false,
      'unread': 0,
    },
  ];

  static const _avatarColors = [
    Color(0xFF7E57C2),
    Color(0xFF5C6BC0),
    Color(0xFF43A047),
    Color(0xFF8D6E63),
    Color(0xFFEC407A),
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
                _sortChats();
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Новая комната'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: InputDecoration(
                  labelText: 'Название чата',
                  hintText: 'Например, Друзья',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: roomController,
                decoration: InputDecoration(
                  labelText: 'Код комнаты',
                  hintText: 'Например, friends-1',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx2, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const Text(
                    'Оформление',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.dark_mode_outlined),
                    title: const Text('Тёмная тема'),
                    value: widget.settings.darkTheme,
                    onChanged: (v) {
                      widget.onSettingsChanged((s) => s.darkTheme = v);
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Размер текста: ${widget.settings.fontSize.round()} pt',
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  Slider(
                    min: 13,
                    max: 21,
                    divisions: 8,
                    value: widget.settings.fontSize,
                    onChanged: (v) {
                      widget.onSettingsChanged((s) => s.fontSize = v);
                      setSheetState(() {});
                    },
                  ),
                  const Text(
                    'Градиент переписки',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [0, 1, 2, 3].map((i) {
                      final selected = widget.settings.bgIndex == i;
                      final gradColors = widget.settings.darkTheme
                          ? AppSettings._gradientsDark[i]
                          : AppSettings._gradientsLight[i];
                      return GestureDetector(
                        onTap: () {
                          widget.onSettingsChanged((s) => s.bgIndex = i);
                          setSheetState(() {});
                        },
                        child: Container(
                          width: 42,
                          height: 42,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: gradColors,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? const Color(0xFF54A9EB)
                                  : Colors.black26,
                              width: selected ? 3 : 1,
                            ),
                          ),
                          child: selected
                              ? Icon(
                                  Icons.check,
                                  size: 18,
                                  color: widget.settings.darkTheme
                                      ? Colors.white
                                      : const Color(0xFF517DA2),
                                )
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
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
    final isDark = widget.settings.darkTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Telegram', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Оформление',
            icon: const Icon(Icons.palette_outlined),
            onPressed: _openSettingsSheet,
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: isDark ? const Color(0xFF17212B) : Colors.white,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            UserAccountsDrawerHeader(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF54A9EB), Color(0xFF3E6586)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              accountName: Text(
                widget.nickname,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              ),
              accountEmail: Text(widget.phone),
              currentAccountPicture: CircleAvatar(
                backgroundColor: Colors.white.withValues(alpha: 0.22),
                child: Text(
                  widget.nickname[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.phone_android_rounded),
              title: const Text('Сменить номер / аккаунт'),
              onTap: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PhoneAuthScreen(
                      settings: widget.settings,
                      onSettingsChanged: widget.onSettingsChanged,
                    ),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_comment_outlined),
              title: const Text('Создать комнату'),
              onTap: () {
                Navigator.pop(context);
                _openCreateRoomDialog();
              },
            ),
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Тема, шрифт и фон'),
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
        separatorBuilder: (_, __) => Divider(
          height: 1,
          indent: 82,
          color: isDark ? Colors.white10 : Colors.black12,
        ),
        itemBuilder: (context, index) {
          final chat = _chats[index];
          final unread = (chat['unread'] ?? 0) as int;
          final pinned = chat['pinned'] == true;
          final title = chat['name'].toString();

          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openChat(chat),
              onLongPress: () => _togglePin(index),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: chat['color'] as Color,
                      child: Text(
                        title[0].toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                chat['time'].toString(),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: unread > 0
                                      ? const Color(0xFF54A9EB)
                                      : Colors.grey,
                                  fontWeight:
                                      unread > 0 ? FontWeight.w600 : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  chat['last'].toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
                                ),
                              ),
                              if (pinned) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.push_pin_rounded,
                                  size: 16,
                                  color: Colors.grey,
                                ),
                              ],
                              if (unread > 0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF54A9EB),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    unread.toString(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF54A9EB),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onPressed: _openCreateRoomDialog,
        child: const Icon(Icons.edit_rounded),
      ),
    );
  }
}

class _AnimatedMessageTile extends StatefulWidget {
  final Widget child;
  final bool animateOnMount;

  const _AnimatedMessageTile({
    super.key,
    required this.child,
    required this.animateOnMount,
  });

  @override
  State<_AnimatedMessageTile> createState() => _AnimatedMessageTileState();
}

class _AnimatedMessageTileState extends State<_AnimatedMessageTile> {
  late bool _shown;

  @override
  void initState() {
    super.initState();
    _shown = !widget.animateOnMount;
    if (widget.animateOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _shown = true);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      opacity: _shown ? 1.0 : 0.0,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        offset: _shown ? Offset.zero : const Offset(0, 0.14),
        child: widget.child,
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
  static const _serverUrl = '68996633de0030.app.lhr.life';
  static const _quickEmojis = ['👍', '❤️', '😂', '🔥', '😮', '👏'];
  static final _drafts = {};

  final _controller = TextEditingController();
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  final _messages = [];
  final _animatedIds = {};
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
  bool _showEmojiStrip = false;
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
                if (msgId != null) _animatedIds[msgId.toString()] = true;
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
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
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

  void _insertEmoji(String emoji) {
    final text = _controller.text;
    final sel = _controller.selection;
    if (!sel.isValid) {
      _controller.text = '$text$emoji';
      _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
    } else {
      final next = text.replaceRange(sel.start, sel.end, emoji);
      _controller.text = next;
      _controller.selection = TextSelection.collapsed(offset: sel.start + emoji.length);
    }
    _onTextChanged(_controller.text);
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
      _animatedIds[msgId] = true;
      _messages.add(msg);
      _replyTarget = null;
      _showEmojiStrip = false;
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: _quickEmojis.map((emo) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(99),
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
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(emo, style: const TextStyle(fontSize: 26)),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.reply_rounded),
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
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Копировать текст'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: text));
                  Navigator.pop(ctx);
                },
              ),
              if (isMe)
                ListTile(
                  leading: const Icon(Icons.edit_rounded),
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
                leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                title: const Text('Удалить', style: TextStyle(color: Colors.redAccent)),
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
    final isDark = widget.settings.darkTheme;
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
                    radius: 19,
                    backgroundColor: const Color(0xFF3E6586),
                    child: Text(
                      widget.chatTitle[0].toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.chatTitle,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _typingUser != null
                                    ? const Color(0xFF80E27E)
                                    : (_connected
                                        ? const Color(0xFF80E27E)
                                        : Colors.amber),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                statusText,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white70,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        actions: [
          IconButton(
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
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
      body: Container(
        decoration: BoxDecoration(
          gradient: widget.settings.chatGradient,
        ),
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                    itemCount: visibleMessages.length,
                    itemBuilder: (context, index) {
                      final m = visibleMessages[index];
                      final msgIdStr = (m['id'] ?? index).toString();
                      final shouldAnimate = _animatedIds[msgIdStr] == true;
                      if (shouldAnimate) {
                        _animatedIds[msgIdStr] = false;
                      }

                      final senderName = (m['sender'] ?? 'Аноним').toString();
                      final isMe = senderName == widget.nickname;
                      final reply = m['replyTo'];
                      final reactions = m['reactions'];
                      final isEdited = m['edited'] == true;

                      final bubbleColor = isMe
                          ? (isDark ? const Color(0xFF2B5278) : const Color(0xFFEFFEDD))
                          : (isDark ? const Color(0xFF182533) : Colors.white);

                      return _AnimatedMessageTile(
                        key: ValueKey('msg_$msgIdStr'),
                        animateOnMount: shouldAnimate,
                        child: GestureDetector(
                          onLongPress: () => _showMessageActions(m),
                          child: Align(
                            alignment:
                                isMe ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              padding: const EdgeInsets.fromLTRB(13, 9, 13, 8),
                              constraints: BoxConstraints(
                                maxWidth: MediaQuery.of(context).size.width * 0.78,
                              ),
                              decoration: BoxDecoration(
                                color: bubbleColor,
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(16),
                                  topRight: const Radius.circular(16),
                                  bottomLeft: Radius.circular(isMe ? 16 : 4),
                                  bottomRight: Radius.circular(isMe ? 4 : 16),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!isMe)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Text(
                                        senderName,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF4A90E2),
                                        ),
                                      ),
                                    ),
                                  if (reply is Map)
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 6),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.07),
                                        borderRadius: BorderRadius.circular(10),
                                        border: const Border(
                                          left: BorderSide(
                                            color: Color(0xFF54A9EB),
                                            width: 3,
                                          ),
                                        ),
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
                                        style: TextStyle(
                                          fontSize: widget.settings.fontSize,
                                          height: 1.32,
                                        ),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${isEdited ? 'изм. ' : ''}${m['time'] ?? ''}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isMe
                                                  ? (isDark
                                                      ? Colors.white60
                                                      : const Color(0xFF5FA65A))
                                                  : Colors.grey,
                                            ),
                                          ),
                                          if (isMe) ...[
                                            const SizedBox(width: 3),
                                            Icon(
                                              Icons.done_all_rounded,
                                              size: 14,
                                              color: isDark
                                                  ? const Color(0xFF7BC8F6)
                                                  : const Color(0xFF5FA65A),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                  if (reactions is Map && reactions.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Wrap(
                                        spacing: 5,
                                        runSpacing: 4,
                                        children: reactions.entries.map((e) {
                                          final cnt = e.value is List
                                              ? (e.value as List).length
                                              : 1;
                                          return Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF54A9EB)
                                                  .withValues(alpha: 0.16),
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              '${e.key} $cnt',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (_replyTarget != null || _editingId != null)
                  Container(
                    color:
                        isDark ? const Color(0xFF1F2C3A) : const Color(0xFFF4F7FA),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        Icon(
                          _editingId != null
                              ? Icons.edit_rounded
                              : Icons.reply_rounded,
                          size: 18,
                          color: const Color(0xFF54A9EB),
                        ),
                        const SizedBox(width: 10),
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
                          icon: const Icon(Icons.close_rounded, size: 18),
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
                if (_showEmojiStrip)
                  Container(
                    color:
                        isDark ? const Color(0xFF1C2733) : const Color(0xFFF7F9FB),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: _quickEmojis.map((emo) {
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _insertEmoji(emo),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Text(emo, style: const TextStyle(fontSize: 24)),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                SafeArea(
                  top: false,
                  child: Container(
                    color: isDark ? const Color(0xFF17212B) : Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            _showEmojiStrip
                                ? Icons.keyboard_rounded
                                : Icons.emoji_emotions_outlined,
                            color: Colors.grey,
                          ),
                          onPressed: () {
                            setState(() => _showEmojiStrip = !_showEmojiStrip);
                          },
                        ),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF242F3D)
                                  : const Color(0xFFF1F4F8),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: TextField(
                              controller: _controller,
                              onChanged: _onTextChanged,
                              minLines: 1,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                hintText: 'Сообщение',
                                border: InputBorder.none,
                              ),
                              onSubmitted: (_) => _submitInput(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        CircleAvatar(
                          radius: 21,
                          backgroundColor: const Color(0xFF54A9EB),
                          child: IconButton(
                            icon: Icon(
                              _editingId != null
                                  ? Icons.check_rounded
                                  : Icons.send_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                            onPressed: _submitInput,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_showScrollDown)
              Positioned(
                right: 16,
                bottom: 76,
                child: FloatingActionButton.small(
                  backgroundColor: const Color(0xFF517DA2),
                  foregroundColor: Colors.white,
                  onPressed: () => _scrollToBottom(),
                  child: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
