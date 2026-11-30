/// A dotted numeric version such as `1.4.2` or `2.0`.
///
/// Versions are compared component by component, numerically — `1.10.0` is
/// newer than `1.9.9`, which string comparison would get wrong. A pre-release
/// suffix (`-beta.2`) sorts **below** the plain release, matching semver, so a
/// beta never looks newer than the stable build it precedes.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion._(this._parts, this._preRelease);

  final List<int> _parts;
  final String? _preRelease;

  /// The version string as published.
  String get raw =>
      _parts.join('.') + (_preRelease == null ? '' : '-$_preRelease');

  /// Parses [raw], or returns `null` when it is not a usable version.
  ///
  /// Tolerates a leading `v` and trailing build metadata (`+3`), which real
  /// release tags carry; rejects anything else rather than guessing.
  static AppVersion? tryParse(String raw) {
    var text = raw.trim();
    if (text.startsWith('v') || text.startsWith('V')) {
      text = text.substring(1);
    }
    // Drop build metadata, which does not affect precedence.
    final plus = text.indexOf('+');
    if (plus >= 0) {
      text = text.substring(0, plus);
    }
    String? preRelease;
    final dash = text.indexOf('-');
    if (dash >= 0) {
      preRelease = text.substring(dash + 1);
      text = text.substring(0, dash);
    }
    if (text.isEmpty) {
      return null;
    }
    final parts = <int>[];
    for (final segment in text.split('.')) {
      final value = int.tryParse(segment);
      if (value == null || value < 0) {
        return null;
      }
      parts.add(value);
    }
    return AppVersion._(parts, preRelease);
  }

  /// Lexicographic comparison with missing components treated as 0.
  @override
  int compareTo(AppVersion other) {
    final length = _parts.length > other._parts.length
        ? _parts.length
        : other._parts.length;
    for (var i = 0; i < length; i++) {
      final mine = i < _parts.length ? _parts[i] : 0;
      final theirs = i < other._parts.length ? other._parts[i] : 0;
      if (mine != theirs) {
        return mine.compareTo(theirs);
      }
    }
    return _comparePreRelease(other);
  }

  /// A pre-release sorts below its release; two pre-releases compare as text.
  int _comparePreRelease(AppVersion other) {
    if (_preRelease == null && other._preRelease == null) {
      return 0;
    }
    final mine = _preRelease;
    final theirs = other._preRelease;
    if (mine == null) {
      return 1;
    }
    if (theirs == null) {
      return -1;
    }
    return mine.compareTo(theirs);
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;
  bool operator <(AppVersion other) => compareTo(other) < 0;
  bool operator >=(AppVersion other) => compareTo(other) >= 0;
  bool operator <=(AppVersion other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  /// Hash of the *normalised* form, so `1.2` and `1.2.0` — which compare equal
  /// — also land in the same bucket. Hashing the raw parts would break that.
  @override
  int get hashCode => Object.hash(Object.hashAll(_trimmed()), _preRelease);

  /// Components with trailing zeros removed, the canonical comparison form.
  List<int> _trimmed() {
    final parts = List<int>.of(_parts);
    while (parts.length > 1 && parts.last == 0) {
      parts.removeLast();
    }
    return parts;
  }

  @override
  String toString() => raw;
}
