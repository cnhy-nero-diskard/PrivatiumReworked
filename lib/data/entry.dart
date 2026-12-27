import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'columns.dart';
import 'day.dart';

/// What someone can change about an entry or a quick note.
@immutable
final class EntryContent {
  const EntryContent({
    required this.kind,
    required this.day,
    this.time,
    this.title = '',
    this.body = EntryBody.empty,
    this.mood,
    this.folderId,
    this.tagIds = const [],
  });

  final EntryKind kind;

  /// The day it is about, and maybe the time. Not when it was written down.
  final Day day;
  final ClockTime? time;

  /// The text of a quick note, which is one line without a [body].
  final String title;
  final EntryBody body;
  final Mood? mood;
  final String? folderId;
  final List<String> tagIds;

  /// Whether there is nothing here that someone would miss.
  bool get isBlank =>
      title.trim().isEmpty &&
      body.text.isEmpty &&
      mood == null &&
      tagIds.isEmpty;

  /// With some of it changed. What can be nothing is given as a function, which
  /// may return null.
  EntryContent copyWith({
    EntryKind? kind,
    Day? day,
    ClockTime? Function()? time,
    String? title,
    EntryBody? body,
    Mood? Function()? mood,
    String? Function()? folderId,
    List<String>? tagIds,
  }) => EntryContent(
    kind: kind ?? this.kind,
    day: day ?? this.day,
    time: time == null ? this.time : time(),
    title: title ?? this.title,
    body: body ?? this.body,
    mood: mood == null ? this.mood : mood(),
    folderId: folderId == null ? this.folderId : folderId(),
    tagIds: tagIds ?? this.tagIds,
  );

  @override
  bool operator ==(Object other) =>
      other is EntryContent &&
      other.kind == kind &&
      other.day == day &&
      other.time == time &&
      other.title == title &&
      other.body == body &&
      other.mood == mood &&
      other.folderId == folderId &&
      listEquals(other.tagIds, tagIds);

  @override
  int get hashCode => Object.hash(
    kind,
    day,
    time,
    title,
    body,
    mood,
    folderId,
    Object.hashAll(tagIds),
  );
}

/// Rich text, and the same without its formatting, which is what search reads.
@immutable
final class EntryBody {
  const EntryBody({required this.delta, required this.text});

  /// [text] as it is, without any formatting. Quill ends it with a line break.
  EntryBody.plain(this.text)
    : delta = jsonEncode([
        {'insert': '$text\n'},
      ]);

  /// Quill writes no text as one empty line.
  static const empty = EntryBody(delta: r'[{"insert":"\n"}]', text: '');

  /// A Quill Delta, as JSON.
  final String delta;
  final String text;

  @override
  bool operator ==(Object other) => other is EntryBody && other.delta == delta;

  @override
  int get hashCode => delta.hashCode;
}
