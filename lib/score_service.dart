import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ScoreService {
  Future<String> saveScore(String roundId, int score, int total) async {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser == null) {
      await auth.signInAnonymously();
    }

    final uid = auth.currentUser!.uid;
    final db = FirebaseFirestore.instance;
    final ref = db
        .collection('users')
        .doc(uid)
        .collection('scores')
        .doc(roundId);

    // A retry uses the same document if the first save went through.
    await db.runTransaction((transaction) async {
      final previous = await transaction.get(ref);
      if (!previous.exists) {
        transaction.set(ref, {
          'score': score,
          'total': total,
          'submittedAt': FieldValue.serverTimestamp(),
        });
      }
    });

    final saved = await ref.get(const GetOptions(source: Source.server));
    final data = saved.data();
    if (data == null ||
        saved.metadata.hasPendingWrites ||
        data['score'] != score ||
        data['total'] != total ||
        data['submittedAt'] is! Timestamp) {
      throw StateError('Score could not be verified.');
    }
    final time = data['submittedAt'] as Timestamp;
    return 'Score: ${data["score"]} / ${data["total"]}\n'
        'Saved at ${time.toDate().toUtc().toIso8601String()}\n'
        'Round ID: ${saved.id}';
  }
}
