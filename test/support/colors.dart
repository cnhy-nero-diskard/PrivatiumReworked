import 'package:flutter/painting.dart';

/// How well [ink] can be seen on [paper], from 1 to 21. The rules for the web ask
/// for 4.5 for words, and for 3 for anything else.
double contrast(Color ink, Color paper) {
  final lights = [
    Color.alphaBlend(ink, paper).computeLuminance(),
    paper.computeLuminance(),
  ]..sort();
  return (lights.last + 0.05) / (lights.first + 0.05);
}
