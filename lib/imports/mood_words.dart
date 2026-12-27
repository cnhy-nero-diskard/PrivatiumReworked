import '../data/columns.dart';

/// The mood that [word] stands for in Diaro or in the old Privatium, or null if
/// it isn't a word that they are known to use. It is never guessed.
Mood? moodCalled(String word) =>
    _moods[word.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), ' ').trim()];

const _moods = {
  'very happy': Mood.veryHappy,
  'awesome': Mood.veryHappy,

  'happy': Mood.happy,
  'excited': Mood.happy,
  'joy': Mood.happy,
  'joyful': Mood.happy,
  'calm': Mood.happy,
  'peaceful': Mood.happy,
  'relaxed': Mood.happy,

  'neutral': Mood.neutral,
  'fine': Mood.neutral,
  'ok': Mood.neutral,
  'okay': Mood.neutral,

  'sad': Mood.sad,
  'bad': Mood.sad,
  'down': Mood.sad,
  'depressed': Mood.sad,
  'unhappy': Mood.sad,
  'anxious': Mood.sad,
  'nervous': Mood.sad,
  'worried': Mood.sad,

  'very sad': Mood.verySad,
  'awful': Mood.verySad,
  'angry': Mood.verySad,
  'frustrated': Mood.verySad,
  'mad': Mood.verySad,
};
