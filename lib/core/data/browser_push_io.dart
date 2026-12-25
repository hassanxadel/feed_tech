// The phone apps: Firebase Messaging tells them about taps, and the phone makes the sound.

Stream<Map<String, String>> tappedInWorker() => const Stream.empty();
Map<String, String>? takeTappedLink() => null;
void beep() {}
