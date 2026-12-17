import '../models/song.dart';

class SongRecommendation {
  final Song song;
  final int score;

  SongRecommendation({required this.song, required this.score});
}

class RecommendationService {
  List<SongRecommendation> recommend({
    required Song currentSong,
    required List<Song> songs,
    int limit = 3,
  }) {
    final recommendations = songs
        .where((song) => song.id != currentSong.id)
        .map((song) {
          final score = _calculateScore(
            currentSong: currentSong,
            candidate: song,
          );

          return SongRecommendation(song: song, score: score);
        })
        .toList();

    recommendations.sort((a, b) {
      final scoreComparison = b.score.compareTo(a.score);

      if (scoreComparison != 0) {
        return scoreComparison;
      }

      final aBpmDifference = _hasBpm(currentSong) && _hasBpm(a.song)
          ? (currentSong.bpm - a.song.bpm).abs()
          : 1000;
      final bBpmDifference = _hasBpm(currentSong) && _hasBpm(b.song)
          ? (currentSong.bpm - b.song.bpm).abs()
          : 1000;

      final bpmComparison = aBpmDifference.compareTo(bBpmDifference);

      if (bpmComparison != 0) {
        return bpmComparison;
      }

      final aEnergyDifference =
          currentSong.hasMetadata('energy') && a.song.hasMetadata('energy')
          ? (currentSong.energy - a.song.energy).abs()
          : 1000;
      final bEnergyDifference =
          currentSong.hasMetadata('energy') && b.song.hasMetadata('energy')
          ? (currentSong.energy - b.song.energy).abs()
          : 1000;

      final energyComparison = aEnergyDifference.compareTo(bEnergyDifference);

      if (energyComparison != 0) {
        return energyComparison;
      }

      return a.song.id.compareTo(b.song.id);
    });

    return recommendations.take(limit).toList();
  }

  int _calculateScore({required Song currentSong, required Song candidate}) {
    var score = 0;

    if (currentSong.hasMetadata('genre') &&
        candidate.hasMetadata('genre') &&
        currentSong.genre.toLowerCase() == candidate.genre.toLowerCase()) {
      score += 40;
    }

    final bpmDifference = _hasBpm(currentSong) && _hasBpm(candidate)
        ? (currentSong.bpm - candidate.bpm).abs()
        : null;

    if (bpmDifference != null && bpmDifference <= 3) {
      score += 30;
    } else if (bpmDifference != null && bpmDifference <= 6) {
      score += 20;
    } else if (bpmDifference != null && bpmDifference <= 10) {
      score += 10;
    }

    if (currentSong.hasMetadata('key') &&
        candidate.hasMetadata('key') &&
        _isKeyCompatible(currentSong.key, candidate.key)) {
      score += 20;
    }

    final energyDifference =
        currentSong.hasMetadata('energy') && candidate.hasMetadata('energy')
        ? (currentSong.energy - candidate.energy).abs()
        : null;

    if (energyDifference == 0) {
      score += 10;
    } else if (energyDifference == 1) {
      score += 7;
    } else if (energyDifference == 2) {
      score += 4;
    }

    return score;
  }

  bool _isKeyCompatible(String currentKey, String candidateKey) {
    final camelot = RegExp(r'^(?:[1-9]|1[0-2])[AB]$');
    if (!camelot.hasMatch(currentKey) || !camelot.hasMatch(candidateKey)) {
      return false;
    }
    if (currentKey == candidateKey) {
      return true;
    }

    final currentNumber = int.tryParse(
      currentKey.substring(0, currentKey.length - 1),
    );
    final candidateNumber = int.tryParse(
      candidateKey.substring(0, candidateKey.length - 1),
    );

    final currentLetter = currentKey
        .substring(currentKey.length - 1)
        .toUpperCase();

    final candidateLetter = candidateKey
        .substring(candidateKey.length - 1)
        .toUpperCase();

    if (currentNumber == null || candidateNumber == null) {
      return false;
    }

    if (currentNumber == candidateNumber && currentLetter != candidateLetter) {
      return true;
    }

    if (currentLetter == candidateLetter) {
      final next = currentNumber == 12 ? 1 : currentNumber + 1;

      final previous = currentNumber == 1 ? 12 : currentNumber - 1;

      if (candidateNumber == next || candidateNumber == previous) {
        return true;
      }
    }

    return false;
  }

  bool _hasBpm(Song song) =>
      song.hasMetadata('bpm') && song.bpm >= 40 && song.bpm <= 240;
}
