import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:html_unescape/html_unescape.dart';
import 'package:http/http.dart' as http;

import 'firebase_options.dart';
import 'score_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const TriviaShowdownApp());
}

class TriviaShowdownApp extends StatelessWidget {
  const TriviaShowdownApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'API-to-Cloud Trivia Showdown',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        scaffoldBackgroundColor: const Color(0xfff6f4fc),
      ),
      home: const TriviaShowdownScreen(),
    );
  }
}

class Question {
  final String questionText;
  final String correctAnswer;
  final List<String> options;
  Question({
    required this.questionText,
    required this.correctAnswer,
    required this.options,
  });
  factory Question.fromJson(Map<String, dynamic> json) {
    var incorrect = List<String>.from(json['incorrect_answers']);
    var correct = json['correct_answer'] as String;
    var allOptions = [...incorrect, correct];
    allOptions.shuffle();
    final decoder = HtmlUnescape();
    final prompt = decoder.convert(json['question'] as String).trim();
    final options = allOptions
        .map((opt) => decoder.convert(opt).trim())
        .toList();
    if (prompt.isEmpty ||
        options.length != 4 ||
        options.contains('') ||
        options.toSet().length != 4) {
      throw const FormatException('Incomplete question');
    }
    return Question(
      questionText: prompt,
      correctAnswer: decoder.convert(correct).trim(),
      options: options,
    );
  }
}

class TriviaShowdownScreen extends StatefulWidget {
  const TriviaShowdownScreen({super.key});
  @override
  State<TriviaShowdownScreen> createState() => _TriviaShowdownScreenState();
}

class _TriviaShowdownScreenState extends State<TriviaShowdownScreen> {
  List<Question> _questions = [];
  bool _isLoading = true;
  String _error = '';
  int _currentIndex = 0;
  int _score = 0;
  bool _answered = false;
  String? _selectedOption;
  bool _isSynced = false;
  bool _isSyncing = false;
  int _roundId = 0;
  final _scoreService = ScoreService();
  String _scoreId = '';
  String _receipt = '';
  String _syncError = '';

  @override
  void initState() {
    super.initState();
    _loadTriviaData();
  }

  Future<void> _loadTriviaData() async {
    final roundId = _roundId;
    try {
      final uri = Uri.parse(
        'https://opentdb.com/api.php?amount=5&category=9&difficulty=easy&type=multiple',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (!mounted || roundId != _roundId) return;
      if (response.statusCode == 429) {
        _showError('Please wait five seconds before trying again.');
        return;
      }
      if (response.statusCode != 200) {
        _showError('Trivia server error (${response.statusCode}). Try again.');
        return;
      }
      final data = json.decode(utf8.decode(response.bodyBytes));
      if (data['response_code'] != 0) {
        _showError(
          'Trivia API returned code ${data['response_code']}. Please try again.',
        );
        return;
      }
      final results = data['results'] as List;
      if (results.length != 5) {
        _showError('We need five questions to play. Please try again.');
        return;
      }
      final questions = results.map((q) => Question.fromJson(q)).toList();
      setState(() {
        _questions = questions;
        _isLoading = false;
      });
    } on TimeoutException {
      _showError('The request timed out. Please try again.');
    } on http.ClientException {
      _showError(
        'Could not reach Open Trivia DB. Check your connection and try again.',
      );
    } catch (e) {
      _showError('Could not read the questions. Please try again.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _isLoading = false;
    });
  }

  void _answerQuestion(String option) {
    if (_answered) return;
    setState(() {
      _answered = true;
      _selectedOption = option;
      if (option == _questions[_currentIndex].correctAnswer) {
        _score++;
      }
    });
  }

  void _nextQuestion() {
    if (!_answered || _currentIndex >= _questions.length) return;
    setState(() {
      if (_currentIndex < _questions.length - 1) {
        _currentIndex++;
        _answered = false;
        _selectedOption = null;
      } else {
        _currentIndex++; // triggers results screen
      }
    });
  }

  Future<void> _syncScoreToCloud() async {
    if (_isSyncing || _isSynced) return;
    final roundId = _roundId;
    setState(() {
      _syncError = '';
      _isSyncing = true;
    });
    try {
      if (_scoreId.isEmpty) {
        _scoreId = FirebaseFirestore.instance.collection('scores').doc().id;
      }
      final receipt = await _scoreService
          .saveScore(_scoreId, _score, _questions.length)
          .timeout(const Duration(seconds: 20));
      if (!mounted || roundId != _roundId) return;
      setState(() {
        _isSyncing = false;
        _isSynced = true;
        _receipt = receipt;
      });
    } catch (e) {
      if (!mounted || roundId != _roundId) return;
      setState(() {
        _isSyncing = false;
        _syncError =
            'Could not confirm the score. Check your connection and try again.';
      });
    }
  }

  void _restart() {
    _roundId++;
    setState(() {
      _error = '';
      _scoreId = '';
      _receipt = '';
      _syncError = '';
      _isLoading = true;
      _currentIndex = 0;
      _score = 0;
      _answered = false;
      _selectedOption = null;
      _isSynced = false;
      _isSyncing = false;
    });
    _loadTriviaData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        title: const Text('Trivia Showdown'),
        actions: [
          if (!_isLoading && _error.isEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Text(
                'Score: $_score / 5',
                style: const TextStyle(fontSize: 16),
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error.isNotEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error,
                      style: const TextStyle(color: Colors.red, fontSize: 16),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _restart,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Try Again'),
                    ),
                  ],
                ),
              )
            : _currentIndex >= _questions.length
            ? Center(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const Icon(
                        Icons.emoji_events,
                        color: Colors.deepOrange,
                        size: 58,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Showdown Complete!',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Final Score: $_score / ${_questions.length}',
                        style: const TextStyle(fontSize: 18),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Payload: score = $_score, total = ${_questions.length}',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      if (_syncError.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            _syncError,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                      if (!_isSynced)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.deepPurple,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                          ),
                          onPressed: _isSyncing ? null : _syncScoreToCloud,
                          icon: const Icon(Icons.cloud_upload),
                          label: Text(
                            _isSyncing
                                ? 'Syncing...'
                                : 'Sync Score to Leaderboard',
                          ),
                        )
                      else ...[
                        const Text(
                          'Firestore confirmed the score',
                          style: TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _receipt,
                          textAlign: TextAlign.center,
                          style: const TextStyle(height: 1.6),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: _isSyncing ? null : _restart,
                        child: const Text('Play Again'),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                children: [
                  LinearProgressIndicator(
                    value: (_currentIndex + 1) / _questions.length,
                    backgroundColor: Colors.deepPurple.shade100,
                    color: Colors.deepPurple,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Question ${_currentIndex + 1} of ${_questions.length}',
                    style: const TextStyle(
                      color: Colors.deepPurple,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    elevation: 1,
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Text(
                        _questions[_currentIndex].questionText,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ..._questions[_currentIndex].options.map((opt) {
                    Color btnColor = Colors.white;
                    if (_answered) {
                      if (opt == _questions[_currentIndex].correctAnswer) {
                        btnColor = Colors.green.shade200;
                      } else if (opt == _selectedOption) {
                        btnColor = Colors.red.shade200;
                      }
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: btnColor,
                          foregroundColor: Colors.black87,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 16,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => _answerQuestion(opt),
                        child: Text(
                          opt,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  if (_answered)
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepPurple,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _nextQuestion,
                      child: Text(
                        _currentIndex < _questions.length - 1
                            ? 'Next Question →'
                            : 'View Final Score',
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
