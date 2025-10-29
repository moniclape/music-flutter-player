import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_session/audio_session.dart';
import 'package:rxdart/rxdart.dart';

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
  final List<Map<String, String>> _playlist = [
    {
      'title': 'Yeat - Sorry Bout That',
      'url': 'https://dl1.mp3party.net/online/10139233.mp3',
      'cover': 'https://i1.sndcdn.com/artworks-b2DcAl5Z1qk5-0-t500x500.jpg',
    },
    {
      'title': 'Timati = Welcome to St. Tropez',
      'url': 'https://dl1.mp3party.net/online/9097920.mp3',
      'cover':
          'https://i.scdn.co/image/ab67616d0000b273062ea14498e9adfe85b97987',
    },
    {
      'title': 'Jim Croce - Time in a bottle',
      'url': 'https://dl1.mp3party.net/online/10050232.mp3',
      'cover':
          'https://m.media-amazon.com/images/I/81J5loXgzJL._UF1000,1000_QL80_.jpg',
    },
    {
      'title': 'Madonna - Back that up to the beat',
      'url': 'https://dl1.mp3party.net/online/10698106.mp3',
      'cover':
          'https://upload.wikimedia.org/wikipedia/en/5/5c/Madonna_-_Back_That_Up_to_the_Beat.png',
    },
  ];

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    await _player.setUrl(_playlist[_currentIndex]['url']!);
    _player.playerStateStream.listen((state) {
      setState(() => _isPlaying = state.playing);
    });
  }

  Future<void> _playNext() async {
    _currentIndex = (_currentIndex + 1) % _playlist.length;
    await _player.setUrl(_playlist[_currentIndex]['url']!);
    _player.play();
  }

  Future<void> _playPrevious() async {
    _currentIndex = (_currentIndex - 1 + _playlist.length) % _playlist.length;
    await _player.setUrl(_playlist[_currentIndex]['url']!);
    _player.play();
  }

  Future<void> _playSongAt(int index) async {
    _currentIndex = index;
    await _player.setUrl(_playlist[index]['url']!);
    _player.play();
    Navigator.pop(context);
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

  void _openPlaylistMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.grey[900],
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return ListView.separated(
          padding: const EdgeInsets.only(top: 18, bottom: 12),
          itemCount: _playlist.length,
          separatorBuilder: (context, index) => const SizedBox(height: 10),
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
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.music_note, size: 40),
                ),
              ),
              title: Text(
                song['title']!,
                style: TextStyle(
                  color: isCurrent ? Colors.white : Colors.white70,
                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              onTap: () => _playSongAt(index),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentSong = _playlist[_currentIndex];
    return Scaffold(
      appBar: AppBar(
        title: Text(currentSong['title']!),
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
              child: Image.network(
                currentSong['cover']!,
                height: 250,
                width: 250,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.music_note, size: 120, color: Colors.grey),
              ),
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
