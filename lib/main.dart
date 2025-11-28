import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_session/audio_session.dart';
import 'package:rxdart/rxdart.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kinda Spotify',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
        useMaterial3: true,
      ),
      home: const AudioPlayerScreen(),
    );
  }
}

class AudioPlayerScreen extends StatefulWidget {
  const AudioPlayerScreen({super.key});
  @override
  State<AudioPlayerScreen> createState() => _AudioPlayerScreenState();
}

class _AudioPlayerScreenState extends State<AudioPlayerScreen> {
  final AudioPlayer _player = AudioPlayer();
  int _currentIndex = 0;
  bool _isPlaying = false;
  List<Map<String, String>> _playlist = [];

  Widget _buildCover(String path) {
    try {
      if (path.startsWith('http://') || path.startsWith('https://')) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(
            path,
            height: 250,
            width: 250,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                const Icon(Icons.music_note, size: 120, color: Colors.grey),
          ),
        );
      } else {
        final file = File(path);
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.file(
            file,
            height: 250,
            width: 250,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                const Icon(Icons.music_note, size: 120, color: Colors.grey),
          ),
        );
      }
    } catch (e) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Icon(Icons.music_note, size: 120, color: Colors.grey),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _setup();
  }

  Future<void> _setup() async {
    await requestPermissions(); // ждём разрешений (необязательно блокировать UI)
    await _loadPlaylist(); // загружаем плейлист из памяти
    await _initPlayer(); // инициализируем плеер уже с доступным плейлистом
  }

  Future<void> requestPermissions() async {
    await Permission.storage.request();
    await Permission.mediaLibrary.request();
    await Permission.photos.request();
    await Permission.audio.request();
  }

  Future<void> _savePlaylist() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = jsonEncode(_playlist);
    await prefs.setString('playlist', jsonString);
  }

  Future<void> _setAudioSource(String pathOrUrl) async {
    try {
      if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
        await _player.setUrl(pathOrUrl);
      } else {
        // локальный файл: используем setFilePath
        await _player.setFilePath(pathOrUrl);
      }
    } catch (e) {
      // Показываем ошибку пользователю и логируем
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось загрузить трек: $e')));
    }
  }

  Future<void> _loadPlaylist() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString('playlist');

    if (jsonString != null) {
      final List list = jsonDecode(jsonString);
      _playlist = list.map((e) => Map<String, String>.from(e)).toList();
    } else {
      _playlist = [
        {
          'title': 'Yeat - Sorry Bout That',
          'url': 'https://dl1.mp3party.net/online/10139233.mp3',
          'cover': 'https://i1.sndcdn.com/artworks-b2DcAl5Z1qk5-0-t500x500.jpg',
        },
        {
          'title': 'Timati - Welcome to St. Tropez',
          'url': 'https://dl1.mp3party.net/online/9097920.mp3',
          'cover':
              'https://i.scdn.co/image/ab67616d0000b273062ea14498e9adfe85b97987',
        },
      ];
    }

    setState(() {});
  }

  Future<String?> _pickLocalImage() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image);

    if (result != null && result.files.single.path != null) {
      return result.files.single.path!;
    }
    return null;
  }

  Future<void> _initPlayer() async {
    if (_playlist.isEmpty) return;

    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    await _setAudioSource(_playlist[_currentIndex]['url']!);

    _player.playerStateStream.listen((state) {
      setState(() => _isPlaying = state.playing);
    });
  }

  Future<void> _playNext() async {
    if (_playlist.isEmpty) return;

    _currentIndex = (_currentIndex + 1) % _playlist.length;
    await _setAudioSource(_playlist[_currentIndex]['url']!);
    _player.play();
  }

  Future<void> _playPrevious() async {
    if (_playlist.isEmpty) return;

    _currentIndex = (_currentIndex - 1 + _playlist.length) % _playlist.length;
    await _setAudioSource(_playlist[_currentIndex]['url']!);
    _player.play();
  }

  Future<void> _playSongAt(int index) async {
    if (_playlist.isEmpty) return;

    _currentIndex = index;
    await _setAudioSource(_playlist[index]['url']!);
    _player.play();
    Navigator.pop(context);
  }

  Future<void> _pickLocalFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3'],
    );

    if (result != null && result.files.single.path != null) {
      final filePath = result.files.single.path!;

      _openAddSongDialogWithFile(filePath);
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Stream<PositionData> get _positionDataStream =>
      Rx.combineLatest3<Duration, Duration, Duration?, PositionData>(
        _player.positionStream,
        _player.bufferedPositionStream,
        _player.durationStream,
        (position, buffered, duration) =>
            PositionData(position, buffered, duration ?? Duration.zero),
      );

  void _openAddSongDialog() {
    final titleController = TextEditingController();
    final urlController = TextEditingController();
    final coverController = TextEditingController();
    String? localCover;
    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          title: const Text("Добавить песню"),
          content: SingleChildScrollView(
            child: Column(
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: "Название"),
                ),
                TextField(
                  controller: urlController,
                  decoration: const InputDecoration(labelText: "URL аудио"),
                ),
                TextField(
                  controller: coverController,
                  decoration: const InputDecoration(labelText: "URL обложки"),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  icon: const Icon(Icons.image, color: Colors.white),
                  label: Text(
                    localCover == null
                        ? "Выбрать локальную обложку"
                        : "Обложка выбрана",
                    style: const TextStyle(color: Colors.white),
                  ),
                  onPressed: () async {
                    final img = await _pickLocalImage();
                    if (img != null) {
                      setState(() => localCover = img);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              child: const Text("Отмена"),
              onPressed: () => Navigator.pop(context),
            ),
            TextButton(
              child: const Text("Добавить"),
              onPressed: () {
                if (titleController.text.isEmpty || urlController.text.isEmpty)
                  return;

                setState(() {
                  _playlist.add({
                    'title': titleController.text,
                    'url': urlController.text,
                    'cover': localCover?.isNotEmpty == true
                        ? localCover!
                        : (coverController.text.isNotEmpty
                              ? coverController.text
                              : 'https://via.placeholder.com/300'),
                  });
                });

                _savePlaylist();
                Navigator.pop(context);
              },
            ),
          ],
        );
      },
    );
  }

  void _openAddSongDialogWithFile(String filePath) {
    final titleController = TextEditingController();
    final coverController = TextEditingController();
    String? localCover;

    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          title: const Text("Добавить локальный файл"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("Файл: $filePath"),
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: "Название"),
              ),
              TextField(
                controller: coverController,
                decoration: const InputDecoration(labelText: "URL обложки"),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                icon: const Icon(Icons.image, color: Colors.white),
                label: Text(
                  localCover == null
                      ? "Выбрать локальную обложку"
                      : "Обложка выбрана",
                  style: const TextStyle(color: Colors.white),
                ),
                onPressed: () async {
                  final img = await _pickLocalImage();
                  if (img != null) {
                    setState(() => localCover = img);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              child: const Text("Отмена"),
              onPressed: () => Navigator.pop(context),
            ),
            TextButton(
              child: const Text("Добавить"),
              onPressed: () async {
                // Добавляем песню
                setState(() {
                  _playlist.add({
                    'title': titleController.text.isEmpty
                        ? "Без названия"
                        : titleController.text,
                    'url': filePath,
                    'cover': localCover?.isNotEmpty == true
                        ? localCover!
                        : (coverController.text.isNotEmpty
                              ? coverController.text
                              : 'https://via.placeholder.com/300'),
                  });

                  _currentIndex = _playlist.length - 1; // новая песня = текущая
                });

                await _savePlaylist();

                // ВАЖНО — СРАЗУ СТАВИМ ФАЙЛ НА ВОСПРОИЗВЕДЕНИЕ
                await _setAudioSource(filePath);
                _player.play();

                Navigator.pop(context);
              },
            ),
          ],
        );
      },
    );
  }

  void _openEditSongDialog(int index) {
    final song = _playlist[index];

    final titleController = TextEditingController(text: song['title']);
    final urlController = TextEditingController(text: song['url']);
    final coverController = TextEditingController(text: song['cover']);

    showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          title: const Text("Редактировать песню"),
          content: SingleChildScrollView(
            child: Column(
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: "Название"),
                ),
                TextField(
                  controller: urlController,
                  decoration: const InputDecoration(labelText: "URL аудио"),
                ),
                TextField(
                  controller: coverController,
                  decoration: const InputDecoration(labelText: "URL обложки"),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              child: const Text("Удалить"),
              onPressed: () {
                setState(() {
                  _playlist.removeAt(index);
                });
                _savePlaylist();
                Navigator.pop(context);
                Navigator.pop(context); // закрыть список
              },
            ),
            TextButton(
              child: const Text("Отмена"),
              onPressed: () => Navigator.pop(context),
            ),
            TextButton(
              child: const Text("Сохранить"),
              onPressed: () {
                setState(() {
                  _playlist[index] = {
                    'title': titleController.text,
                    'url': urlController.text,
                    'cover': coverController.text,
                  };
                });
                _savePlaylist();

                if (_currentIndex == index) {
                  _player.setUrl(urlController.text);
                }

                Navigator.pop(context);
              },
            ),
          ],
        );
      },
    );
  }

  void _openPlaylistMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.grey[900],
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return Column(
          children: [
            ListTile(
              title: const Text(
                "Добавить песню по URL",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              leading: const Icon(Icons.add, color: Colors.white),
              onTap: () {
                Navigator.pop(context);
                _openAddSongDialog();
              },
            ),

            // ←←← ВОТ ЭТА ЧАСТЬ И ИСЧЕЗЛА В ТВОЁМ КОДЕ
            ListTile(
              leading: const Icon(Icons.file_upload, color: Colors.white),
              title: const Text(
                "Импортировать MP3 с устройства",
                style: TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(context);
                _pickLocalFile();
              },
            ),

            // --------------------------------------
            const Divider(color: Colors.white30),

            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.only(top: 12, bottom: 12),
                itemCount: _playlist.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final song = _playlist[index];
                  final isCurrent = index == _currentIndex;

                  return ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        song['cover']!,
                        width: 50,
                        height: 50,
                        fit: BoxFit.cover,
                      ),
                    ),
                    title: Text(
                      song['title']!,
                      style: TextStyle(
                        color: isCurrent ? Colors.white : Colors.white70,
                        fontWeight: isCurrent
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.edit, color: Colors.white70),
                      onPressed: () {
                        _openEditSongDialog(index);
                      },
                    ),
                    onTap: () => _playSongAt(index),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_playlist.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text("JEWJITSU"), centerTitle: true),
        body: const Center(
          child: Text(
            "Нет песен. Добавьте музыку через меню.",
            style: TextStyle(color: Colors.white70, fontSize: 18),
            textAlign: TextAlign.center,
          ),
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: _openPlaylistMenu,
          child: const Icon(Icons.add),
        ),
      );
    }
    final currentSong = _playlist[_currentIndex];
    return Scaffold(
      appBar: AppBar(
        title: Text("JEWJITSU"),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.menu),
            onPressed: _openPlaylistMenu,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _buildCover(currentSong['cover']!),
            ),
            const SizedBox(height: 30),

            Text(
              currentSong['title']!,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),

            StreamBuilder<PositionData>(
              stream: _positionDataStream,
              builder: (context, snapshot) {
                final data =
                    snapshot.data ??
                    PositionData(Duration.zero, Duration.zero, Duration.zero);
                return Column(
                  children: [
                    Slider(
                      min: 0,
                      max: data.duration.inMilliseconds.toDouble(),
                      value: data.position.inMilliseconds
                          .clamp(0, data.duration.inMilliseconds)
                          .toDouble(),
                      onChanged: (value) {
                        _player.seek(Duration(milliseconds: value.toInt()));
                      },
                      activeColor: Colors.white,
                      inactiveColor: Colors.grey,
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_formatDuration(data.position)),
                        Text(_formatDuration(data.duration)),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  iconSize: 40,
                  icon: const Icon(Icons.skip_previous),
                  onPressed: _playPrevious,
                ),
                IconButton(
                  iconSize: 60,
                  icon: Icon(
                    _isPlaying ? Icons.pause_circle : Icons.play_circle,
                  ),
                  onPressed: () {
                    if (_isPlaying) {
                      _player.pause();
                    } else {
                      _player.play();
                    }
                  },
                ),
                IconButton(
                  iconSize: 40,
                  icon: const Icon(Icons.skip_next),
                  onPressed: _playNext,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${twoDigits(s)}';
  }
}

class PositionData {
  final Duration position;
  final Duration bufferedPosition;
  final Duration duration;
  PositionData(this.position, this.bufferedPosition, this.duration);
}
