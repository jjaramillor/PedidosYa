class OtpCooldown {
  OtpCooldown(this.now);
  final DateTime Function() now;
  final _deadlines = <String, DateTime>{};
  int remaining(String email) {
    final until = _deadlines[email.trim().toLowerCase()];
    if (until == null) return 0;
    final milliseconds = until.difference(now()).inMilliseconds;
    return milliseconds <= 0 ? 0 : (milliseconds / 1000).ceil();
  }

  void wait(String email, int seconds) {
    final key = email.trim().toLowerCase();
    final until = now().add(Duration(seconds: seconds.clamp(1, 3600)));
    if (_deadlines[key] == null || until.isAfter(_deadlines[key]!)) {
      _deadlines[key] = until;
    }
  }
}
