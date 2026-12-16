# API-to-Cloud Trivia Showdown

I used the Activity 15 starter for a five-question General Knowledge round. Pick one answer per question. Green shows the right choice and red shows a wrong pick. The score changes once per question. Play Again starts a new round.

## Run on Android

1. Install Flutter with Dart 3.13.7 or later and start an Android phone or emulator.
2. Run `flutter pub get` and `flutter run` from this folder.
3. Keep the device online to load questions and sync a score. If Open Trivia DB rate limits the request, wait five seconds and tap Try Again.

The Android client configuration points to `dr-inc15-trivia-4360`. Open Trivia DB needs no key. The first score sync uses anonymous Firebase sign-in, so there’s no registration screen.

## How it works

The GET request asks Open Trivia DB for five easy multiple-choice questions in category 9. HTTP 200 means the request succeeded. I also check for response code 0 and five usable results. Question.fromJson decodes the text and shuffles the right answer with three wrong ones. The spinner stays up while the request runs. A failed request shows an error and a retry button.

Sync Score to Leaderboard saves the score, total and server time at `users/{uid}/scores/{roundId}`. The app checks that document on the server before showing a receipt. Retry uses the same round ID. The starter’s delay only changed the screen and couldn’t save a score. The rules allow players to create and check their own results. The score is calculated on the phone.
