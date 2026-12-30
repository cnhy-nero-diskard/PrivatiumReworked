// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'journal_database.dart';

// ignore_for_file: type=lint
class Entries extends Table with TableInfo<Entries, EntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Entries(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _localIdMeta = const VerificationMeta(
    'localId',
  );
  late final GeneratedColumn<int> localId = GeneratedColumn<int>(
    'local_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY',
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL UNIQUE',
  );
  late final GeneratedColumnWithTypeConverter<EntryKind, String> kind =
      GeneratedColumn<String>(
        'kind',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL',
      ).withConverter<EntryKind>(Entries.$converterkind);
  late final GeneratedColumnWithTypeConverter<Day, String> entryDate =
      GeneratedColumn<String>(
        'entry_date',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL',
      ).withConverter<Day>(Entries.$converterentryDate);
  late final GeneratedColumnWithTypeConverter<ClockTime?, String> entryTime =
      GeneratedColumn<String>(
        'entry_time',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints: '',
      ).withConverter<ClockTime?>(Entries.$converterentryTimen);
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _bodyDeltaMeta = const VerificationMeta(
    'bodyDelta',
  );
  late final GeneratedColumn<String> bodyDelta = GeneratedColumn<String>(
    'body_delta',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _bodyTextMeta = const VerificationMeta(
    'bodyText',
  );
  late final GeneratedColumn<String> bodyText = GeneratedColumn<String>(
    'body_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  late final GeneratedColumnWithTypeConverter<Mood?, int> mood =
      GeneratedColumn<int>(
        'mood',
        aliasedName,
        true,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
        $customConstraints: '',
      ).withConverter<Mood?>(Entries.$convertermoodn);
  static const VerificationMeta _folderIdMeta = const VerificationMeta(
    'folderId',
  );
  late final GeneratedColumn<String> folderId = GeneratedColumn<String>(
    'folder_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  late final GeneratedColumnWithTypeConverter<List<String>, String> tagIds =
      GeneratedColumn<String>(
        'tag_ids',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL',
      ).withConverter<List<String>>(Entries.$convertertagIds);
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL',
      ).withConverter<DateTime>(Entries.$convertercreatedAt);
  static const VerificationMeta _updatedHlcMeta = const VerificationMeta(
    'updatedHlc',
  );
  late final GeneratedColumn<String> updatedHlc = GeneratedColumn<String>(
    'updated_hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _deletedHlcMeta = const VerificationMeta(
    'deletedHlc',
  );
  late final GeneratedColumn<String> deletedHlc = GeneratedColumn<String>(
    'deleted_hlc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  late final GeneratedColumnWithTypeConverter<EntrySource, String> source =
      GeneratedColumn<String>(
        'source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL',
      ).withConverter<EntrySource>(Entries.$convertersource);
  static const VerificationMeta _sourceRefMeta = const VerificationMeta(
    'sourceRef',
  );
  late final GeneratedColumn<String> sourceRef = GeneratedColumn<String>(
    'source_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _extrasMeta = const VerificationMeta('extras');
  late final GeneratedColumn<String> extras = GeneratedColumn<String>(
    'extras',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  late final GeneratedColumnWithTypeConverter<List<String>, String> madeFrom =
      GeneratedColumn<String>(
        'made_from',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints: 'NOT NULL DEFAULT \'[]\'',
        defaultValue: const CustomExpression('\'[]\''),
      ).withConverter<List<String>>(Entries.$convertermadeFrom);
  @override
  List<GeneratedColumn> get $columns => [
    localId,
    id,
    kind,
    entryDate,
    entryTime,
    title,
    bodyDelta,
    bodyText,
    mood,
    folderId,
    tagIds,
    createdAt,
    updatedHlc,
    deletedHlc,
    source,
    sourceRef,
    extras,
    madeFrom,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<EntryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('local_id')) {
      context.handle(
        _localIdMeta,
        localId.isAcceptableOrUnknown(data['local_id']!, _localIdMeta),
      );
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('body_delta')) {
      context.handle(
        _bodyDeltaMeta,
        bodyDelta.isAcceptableOrUnknown(data['body_delta']!, _bodyDeltaMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyDeltaMeta);
    }
    if (data.containsKey('body_text')) {
      context.handle(
        _bodyTextMeta,
        bodyText.isAcceptableOrUnknown(data['body_text']!, _bodyTextMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyTextMeta);
    }
    if (data.containsKey('folder_id')) {
      context.handle(
        _folderIdMeta,
        folderId.isAcceptableOrUnknown(data['folder_id']!, _folderIdMeta),
      );
    }
    if (data.containsKey('updated_hlc')) {
      context.handle(
        _updatedHlcMeta,
        updatedHlc.isAcceptableOrUnknown(data['updated_hlc']!, _updatedHlcMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedHlcMeta);
    }
    if (data.containsKey('deleted_hlc')) {
      context.handle(
        _deletedHlcMeta,
        deletedHlc.isAcceptableOrUnknown(data['deleted_hlc']!, _deletedHlcMeta),
      );
    }
    if (data.containsKey('source_ref')) {
      context.handle(
        _sourceRefMeta,
        sourceRef.isAcceptableOrUnknown(data['source_ref']!, _sourceRefMeta),
      );
    }
    if (data.containsKey('extras')) {
      context.handle(
        _extrasMeta,
        extras.isAcceptableOrUnknown(data['extras']!, _extrasMeta),
      );
    } else if (isInserting) {
      context.missing(_extrasMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {localId};
  @override
  EntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntryRow(
      localId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}local_id'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      kind: Entries.$converterkind.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}kind'],
        )!,
      ),
      entryDate: Entries.$converterentryDate.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}entry_date'],
        )!,
      ),
      entryTime: Entries.$converterentryTimen.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}entry_time'],
        ),
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      bodyDelta: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_delta'],
      )!,
      bodyText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_text'],
      )!,
      mood: Entries.$convertermoodn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}mood'],
        ),
      ),
      folderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}folder_id'],
      ),
      tagIds: Entries.$convertertagIds.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}tag_ids'],
        )!,
      ),
      createdAt: Entries.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      updatedHlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_hlc'],
      )!,
      deletedHlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_hlc'],
      ),
      source: Entries.$convertersource.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}source'],
        )!,
      ),
      sourceRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_ref'],
      ),
      extras: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extras'],
      )!,
      madeFrom: Entries.$convertermadeFrom.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}made_from'],
        )!,
      ),
    );
  }

  @override
  Entries createAlias(String alias) {
    return Entries(attachedDatabase, alias);
  }

  static TypeConverter<EntryKind, String> $converterkind =
      const EntryKindColumn();
  static TypeConverter<Day, String> $converterentryDate = const DayColumn();
  static TypeConverter<ClockTime, String> $converterentryTime =
      const ClockTimeColumn();
  static TypeConverter<ClockTime?, String?> $converterentryTimen =
      NullAwareTypeConverter.wrap($converterentryTime);
  static TypeConverter<Mood, int> $convertermood = const MoodColumn();
  static TypeConverter<Mood?, int?> $convertermoodn =
      NullAwareTypeConverter.wrap($convertermood);
  static TypeConverter<List<String>, String> $convertertagIds =
      const TextListColumn();
  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MomentColumn();
  static TypeConverter<EntrySource, String> $convertersource =
      const EntrySourceColumn();
  static TypeConverter<List<String>, String> $convertermadeFrom =
      const TextListColumn();
  @override
  bool get dontWriteConstraints => true;
}

class EntryRow extends DataClass implements Insertable<EntryRow> {
  /// What entries_fts knows the row by. Without a number of its own, SQLite may
  /// give a row another one. It is never synced.
  final int localId;
  final String id;
  final EntryKind kind;

  /// The day it is about, which can be changed.
  final Day entryDate;
  final ClockTime? entryTime;

  /// When the last page of a long row is damaged, SQLCipher reads it as zeros and
  /// says nothing. So whoever reads these texts also reads source, which is
  /// behind them and then is no source any more.
  final String title;
  final String bodyDelta;
  final String bodyText;
  final Mood? mood;
  final String? folderId;
  final List<String> tagIds;

  /// When the row was made, which never changes.
  final DateTime createdAt;
  final String updatedHlc;
  final String? deletedHlc;
  final EntrySource source;
  final String? sourceRef;
  final String extras;

  /// The stamps of the versions that this one was made from, as the other devices
  /// know them. The last one comes first, and only so many are kept. When two
  /// versions meet, it tells whether one follows from the other. If not, both
  /// have words that nobody replaced.
  final List<String> madeFrom;
  const EntryRow({
    required this.localId,
    required this.id,
    required this.kind,
    required this.entryDate,
    this.entryTime,
    required this.title,
    required this.bodyDelta,
    required this.bodyText,
    this.mood,
    this.folderId,
    required this.tagIds,
    required this.createdAt,
    required this.updatedHlc,
    this.deletedHlc,
    required this.source,
    this.sourceRef,
    required this.extras,
    required this.madeFrom,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['local_id'] = Variable<int>(localId);
    map['id'] = Variable<String>(id);
    {
      map['kind'] = Variable<String>(Entries.$converterkind.toSql(kind));
    }
    {
      map['entry_date'] = Variable<String>(
        Entries.$converterentryDate.toSql(entryDate),
      );
    }
    if (!nullToAbsent || entryTime != null) {
      map['entry_time'] = Variable<String>(
        Entries.$converterentryTimen.toSql(entryTime),
      );
    }
    map['title'] = Variable<String>(title);
    map['body_delta'] = Variable<String>(bodyDelta);
    map['body_text'] = Variable<String>(bodyText);
    if (!nullToAbsent || mood != null) {
      map['mood'] = Variable<int>(Entries.$convertermoodn.toSql(mood));
    }
    if (!nullToAbsent || folderId != null) {
      map['folder_id'] = Variable<String>(folderId);
    }
    {
      map['tag_ids'] = Variable<String>(Entries.$convertertagIds.toSql(tagIds));
    }
    {
      map['created_at'] = Variable<int>(
        Entries.$convertercreatedAt.toSql(createdAt),
      );
    }
    map['updated_hlc'] = Variable<String>(updatedHlc);
    if (!nullToAbsent || deletedHlc != null) {
      map['deleted_hlc'] = Variable<String>(deletedHlc);
    }
    {
      map['source'] = Variable<String>(Entries.$convertersource.toSql(source));
    }
    if (!nullToAbsent || sourceRef != null) {
      map['source_ref'] = Variable<String>(sourceRef);
    }
    map['extras'] = Variable<String>(extras);
    {
      map['made_from'] = Variable<String>(
        Entries.$convertermadeFrom.toSql(madeFrom),
      );
    }
    return map;
  }

  EntriesCompanion toCompanion(bool nullToAbsent) {
    return EntriesCompanion(
      localId: Value(localId),
      id: Value(id),
      kind: Value(kind),
      entryDate: Value(entryDate),
      entryTime: entryTime == null && nullToAbsent
          ? const Value.absent()
          : Value(entryTime),
      title: Value(title),
      bodyDelta: Value(bodyDelta),
      bodyText: Value(bodyText),
      mood: mood == null && nullToAbsent ? const Value.absent() : Value(mood),
      folderId: folderId == null && nullToAbsent
          ? const Value.absent()
          : Value(folderId),
      tagIds: Value(tagIds),
      createdAt: Value(createdAt),
      updatedHlc: Value(updatedHlc),
      deletedHlc: deletedHlc == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedHlc),
      source: Value(source),
      sourceRef: sourceRef == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceRef),
      extras: Value(extras),
      madeFrom: Value(madeFrom),
    );
  }

  factory EntryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntryRow(
      localId: serializer.fromJson<int>(json['local_id']),
      id: serializer.fromJson<String>(json['id']),
      kind: serializer.fromJson<EntryKind>(json['kind']),
      entryDate: serializer.fromJson<Day>(json['entry_date']),
      entryTime: serializer.fromJson<ClockTime?>(json['entry_time']),
      title: serializer.fromJson<String>(json['title']),
      bodyDelta: serializer.fromJson<String>(json['body_delta']),
      bodyText: serializer.fromJson<String>(json['body_text']),
      mood: serializer.fromJson<Mood?>(json['mood']),
      folderId: serializer.fromJson<String?>(json['folder_id']),
      tagIds: serializer.fromJson<List<String>>(json['tag_ids']),
      createdAt: serializer.fromJson<DateTime>(json['created_at']),
      updatedHlc: serializer.fromJson<String>(json['updated_hlc']),
      deletedHlc: serializer.fromJson<String?>(json['deleted_hlc']),
      source: serializer.fromJson<EntrySource>(json['source']),
      sourceRef: serializer.fromJson<String?>(json['source_ref']),
      extras: serializer.fromJson<String>(json['extras']),
      madeFrom: serializer.fromJson<List<String>>(json['made_from']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'local_id': serializer.toJson<int>(localId),
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<EntryKind>(kind),
      'entry_date': serializer.toJson<Day>(entryDate),
      'entry_time': serializer.toJson<ClockTime?>(entryTime),
      'title': serializer.toJson<String>(title),
      'body_delta': serializer.toJson<String>(bodyDelta),
      'body_text': serializer.toJson<String>(bodyText),
      'mood': serializer.toJson<Mood?>(mood),
      'folder_id': serializer.toJson<String?>(folderId),
      'tag_ids': serializer.toJson<List<String>>(tagIds),
      'created_at': serializer.toJson<DateTime>(createdAt),
      'updated_hlc': serializer.toJson<String>(updatedHlc),
      'deleted_hlc': serializer.toJson<String?>(deletedHlc),
      'source': serializer.toJson<EntrySource>(source),
      'source_ref': serializer.toJson<String?>(sourceRef),
      'extras': serializer.toJson<String>(extras),
      'made_from': serializer.toJson<List<String>>(madeFrom),
    };
  }

  EntryRow copyWith({
    int? localId,
    String? id,
    EntryKind? kind,
    Day? entryDate,
    Value<ClockTime?> entryTime = const Value.absent(),
    String? title,
    String? bodyDelta,
    String? bodyText,
    Value<Mood?> mood = const Value.absent(),
    Value<String?> folderId = const Value.absent(),
    List<String>? tagIds,
    DateTime? createdAt,
    String? updatedHlc,
    Value<String?> deletedHlc = const Value.absent(),
    EntrySource? source,
    Value<String?> sourceRef = const Value.absent(),
    String? extras,
    List<String>? madeFrom,
  }) => EntryRow(
    localId: localId ?? this.localId,
    id: id ?? this.id,
    kind: kind ?? this.kind,
    entryDate: entryDate ?? this.entryDate,
    entryTime: entryTime.present ? entryTime.value : this.entryTime,
    title: title ?? this.title,
    bodyDelta: bodyDelta ?? this.bodyDelta,
    bodyText: bodyText ?? this.bodyText,
    mood: mood.present ? mood.value : this.mood,
    folderId: folderId.present ? folderId.value : this.folderId,
    tagIds: tagIds ?? this.tagIds,
    createdAt: createdAt ?? this.createdAt,
    updatedHlc: updatedHlc ?? this.updatedHlc,
    deletedHlc: deletedHlc.present ? deletedHlc.value : this.deletedHlc,
    source: source ?? this.source,
    sourceRef: sourceRef.present ? sourceRef.value : this.sourceRef,
    extras: extras ?? this.extras,
    madeFrom: madeFrom ?? this.madeFrom,
  );
  EntryRow copyWithCompanion(EntriesCompanion data) {
    return EntryRow(
      localId: data.localId.present ? data.localId.value : this.localId,
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      entryDate: data.entryDate.present ? data.entryDate.value : this.entryDate,
      entryTime: data.entryTime.present ? data.entryTime.value : this.entryTime,
      title: data.title.present ? data.title.value : this.title,
      bodyDelta: data.bodyDelta.present ? data.bodyDelta.value : this.bodyDelta,
      bodyText: data.bodyText.present ? data.bodyText.value : this.bodyText,
      mood: data.mood.present ? data.mood.value : this.mood,
      folderId: data.folderId.present ? data.folderId.value : this.folderId,
      tagIds: data.tagIds.present ? data.tagIds.value : this.tagIds,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedHlc: data.updatedHlc.present
          ? data.updatedHlc.value
          : this.updatedHlc,
      deletedHlc: data.deletedHlc.present
          ? data.deletedHlc.value
          : this.deletedHlc,
      source: data.source.present ? data.source.value : this.source,
      sourceRef: data.sourceRef.present ? data.sourceRef.value : this.sourceRef,
      extras: data.extras.present ? data.extras.value : this.extras,
      madeFrom: data.madeFrom.present ? data.madeFrom.value : this.madeFrom,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntryRow(')
          ..write('localId: $localId, ')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('entryDate: $entryDate, ')
          ..write('entryTime: $entryTime, ')
          ..write('title: $title, ')
          ..write('bodyDelta: $bodyDelta, ')
          ..write('bodyText: $bodyText, ')
          ..write('mood: $mood, ')
          ..write('folderId: $folderId, ')
          ..write('tagIds: $tagIds, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedHlc: $updatedHlc, ')
          ..write('deletedHlc: $deletedHlc, ')
          ..write('source: $source, ')
          ..write('sourceRef: $sourceRef, ')
          ..write('extras: $extras, ')
          ..write('madeFrom: $madeFrom')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    localId,
    id,
    kind,
    entryDate,
    entryTime,
    title,
    bodyDelta,
    bodyText,
    mood,
    folderId,
    tagIds,
    createdAt,
    updatedHlc,
    deletedHlc,
    source,
    sourceRef,
    extras,
    madeFrom,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntryRow &&
          other.localId == this.localId &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.entryDate == this.entryDate &&
          other.entryTime == this.entryTime &&
          other.title == this.title &&
          other.bodyDelta == this.bodyDelta &&
          other.bodyText == this.bodyText &&
          other.mood == this.mood &&
          other.folderId == this.folderId &&
          other.tagIds == this.tagIds &&
          other.createdAt == this.createdAt &&
          other.updatedHlc == this.updatedHlc &&
          other.deletedHlc == this.deletedHlc &&
          other.source == this.source &&
          other.sourceRef == this.sourceRef &&
          other.extras == this.extras &&
          other.madeFrom == this.madeFrom);
}

class EntriesCompanion extends UpdateCompanion<EntryRow> {
  final Value<int> localId;
  final Value<String> id;
  final Value<EntryKind> kind;
  final Value<Day> entryDate;
  final Value<ClockTime?> entryTime;
  final Value<String> title;
  final Value<String> bodyDelta;
  final Value<String> bodyText;
  final Value<Mood?> mood;
  final Value<String?> folderId;
  final Value<List<String>> tagIds;
  final Value<DateTime> createdAt;
  final Value<String> updatedHlc;
  final Value<String?> deletedHlc;
  final Value<EntrySource> source;
  final Value<String?> sourceRef;
  final Value<String> extras;
  final Value<List<String>> madeFrom;
  const EntriesCompanion({
    this.localId = const Value.absent(),
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.entryDate = const Value.absent(),
    this.entryTime = const Value.absent(),
    this.title = const Value.absent(),
    this.bodyDelta = const Value.absent(),
    this.bodyText = const Value.absent(),
    this.mood = const Value.absent(),
    this.folderId = const Value.absent(),
    this.tagIds = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedHlc = const Value.absent(),
    this.deletedHlc = const Value.absent(),
    this.source = const Value.absent(),
    this.sourceRef = const Value.absent(),
    this.extras = const Value.absent(),
    this.madeFrom = const Value.absent(),
  });
  EntriesCompanion.insert({
    this.localId = const Value.absent(),
    required String id,
    required EntryKind kind,
    required Day entryDate,
    this.entryTime = const Value.absent(),
    required String title,
    required String bodyDelta,
    required String bodyText,
    this.mood = const Value.absent(),
    this.folderId = const Value.absent(),
    required List<String> tagIds,
    required DateTime createdAt,
    required String updatedHlc,
    this.deletedHlc = const Value.absent(),
    required EntrySource source,
    this.sourceRef = const Value.absent(),
    required String extras,
    this.madeFrom = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       entryDate = Value(entryDate),
       title = Value(title),
       bodyDelta = Value(bodyDelta),
       bodyText = Value(bodyText),
       tagIds = Value(tagIds),
       createdAt = Value(createdAt),
       updatedHlc = Value(updatedHlc),
       source = Value(source),
       extras = Value(extras);
  static Insertable<EntryRow> custom({
    Expression<int>? localId,
    Expression<String>? id,
    Expression<String>? kind,
    Expression<String>? entryDate,
    Expression<String>? entryTime,
    Expression<String>? title,
    Expression<String>? bodyDelta,
    Expression<String>? bodyText,
    Expression<int>? mood,
    Expression<String>? folderId,
    Expression<String>? tagIds,
    Expression<int>? createdAt,
    Expression<String>? updatedHlc,
    Expression<String>? deletedHlc,
    Expression<String>? source,
    Expression<String>? sourceRef,
    Expression<String>? extras,
    Expression<String>? madeFrom,
  }) {
    return RawValuesInsertable({
      if (localId != null) 'local_id': localId,
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (entryDate != null) 'entry_date': entryDate,
      if (entryTime != null) 'entry_time': entryTime,
      if (title != null) 'title': title,
      if (bodyDelta != null) 'body_delta': bodyDelta,
      if (bodyText != null) 'body_text': bodyText,
      if (mood != null) 'mood': mood,
      if (folderId != null) 'folder_id': folderId,
      if (tagIds != null) 'tag_ids': tagIds,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedHlc != null) 'updated_hlc': updatedHlc,
      if (deletedHlc != null) 'deleted_hlc': deletedHlc,
      if (source != null) 'source': source,
      if (sourceRef != null) 'source_ref': sourceRef,
      if (extras != null) 'extras': extras,
      if (madeFrom != null) 'made_from': madeFrom,
    });
  }

  EntriesCompanion copyWith({
    Value<int>? localId,
    Value<String>? id,
    Value<EntryKind>? kind,
    Value<Day>? entryDate,
    Value<ClockTime?>? entryTime,
    Value<String>? title,
    Value<String>? bodyDelta,
    Value<String>? bodyText,
    Value<Mood?>? mood,
    Value<String?>? folderId,
    Value<List<String>>? tagIds,
    Value<DateTime>? createdAt,
    Value<String>? updatedHlc,
    Value<String?>? deletedHlc,
    Value<EntrySource>? source,
    Value<String?>? sourceRef,
    Value<String>? extras,
    Value<List<String>>? madeFrom,
  }) {
    return EntriesCompanion(
      localId: localId ?? this.localId,
      id: id ?? this.id,
      kind: kind ?? this.kind,
      entryDate: entryDate ?? this.entryDate,
      entryTime: entryTime ?? this.entryTime,
      title: title ?? this.title,
      bodyDelta: bodyDelta ?? this.bodyDelta,
      bodyText: bodyText ?? this.bodyText,
      mood: mood ?? this.mood,
      folderId: folderId ?? this.folderId,
      tagIds: tagIds ?? this.tagIds,
      createdAt: createdAt ?? this.createdAt,
      updatedHlc: updatedHlc ?? this.updatedHlc,
      deletedHlc: deletedHlc ?? this.deletedHlc,
      source: source ?? this.source,
      sourceRef: sourceRef ?? this.sourceRef,
      extras: extras ?? this.extras,
      madeFrom: madeFrom ?? this.madeFrom,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (localId.present) {
      map['local_id'] = Variable<int>(localId.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(Entries.$converterkind.toSql(kind.value));
    }
    if (entryDate.present) {
      map['entry_date'] = Variable<String>(
        Entries.$converterentryDate.toSql(entryDate.value),
      );
    }
    if (entryTime.present) {
      map['entry_time'] = Variable<String>(
        Entries.$converterentryTimen.toSql(entryTime.value),
      );
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (bodyDelta.present) {
      map['body_delta'] = Variable<String>(bodyDelta.value);
    }
    if (bodyText.present) {
      map['body_text'] = Variable<String>(bodyText.value);
    }
    if (mood.present) {
      map['mood'] = Variable<int>(Entries.$convertermoodn.toSql(mood.value));
    }
    if (folderId.present) {
      map['folder_id'] = Variable<String>(folderId.value);
    }
    if (tagIds.present) {
      map['tag_ids'] = Variable<String>(
        Entries.$convertertagIds.toSql(tagIds.value),
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        Entries.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (updatedHlc.present) {
      map['updated_hlc'] = Variable<String>(updatedHlc.value);
    }
    if (deletedHlc.present) {
      map['deleted_hlc'] = Variable<String>(deletedHlc.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(
        Entries.$convertersource.toSql(source.value),
      );
    }
    if (sourceRef.present) {
      map['source_ref'] = Variable<String>(sourceRef.value);
    }
    if (extras.present) {
      map['extras'] = Variable<String>(extras.value);
    }
    if (madeFrom.present) {
      map['made_from'] = Variable<String>(
        Entries.$convertermadeFrom.toSql(madeFrom.value),
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntriesCompanion(')
          ..write('localId: $localId, ')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('entryDate: $entryDate, ')
          ..write('entryTime: $entryTime, ')
          ..write('title: $title, ')
          ..write('bodyDelta: $bodyDelta, ')
          ..write('bodyText: $bodyText, ')
          ..write('mood: $mood, ')
          ..write('folderId: $folderId, ')
          ..write('tagIds: $tagIds, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedHlc: $updatedHlc, ')
          ..write('deletedHlc: $deletedHlc, ')
          ..write('source: $source, ')
          ..write('sourceRef: $sourceRef, ')
          ..write('extras: $extras, ')
          ..write('madeFrom: $madeFrom')
          ..write(')'))
        .toString();
  }
}

class Folders extends Table with TableInfo<Folders, FolderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Folders(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  late final GeneratedColumnWithTypeConverter<int, String> color =
      GeneratedColumn<String>(
        'color',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL',
      ).withConverter<int>(Folders.$convertercolor);
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL',
      ).withConverter<DateTime>(Folders.$convertercreatedAt);
  static const VerificationMeta _updatedHlcMeta = const VerificationMeta(
    'updatedHlc',
  );
  late final GeneratedColumn<String> updatedHlc = GeneratedColumn<String>(
    'updated_hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _deletedHlcMeta = const VerificationMeta(
    'deletedHlc',
  );
  late final GeneratedColumn<String> deletedHlc = GeneratedColumn<String>(
    'deleted_hlc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _mergedIntoMeta = const VerificationMeta(
    'mergedInto',
  );
  late final GeneratedColumn<String> mergedInto = GeneratedColumn<String>(
    'merged_into',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    color,
    sortOrder,
    createdAt,
    updatedHlc,
    deletedHlc,
    mergedInto,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'folders';
  @override
  VerificationContext validateIntegrity(
    Insertable<FolderRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('updated_hlc')) {
      context.handle(
        _updatedHlcMeta,
        updatedHlc.isAcceptableOrUnknown(data['updated_hlc']!, _updatedHlcMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedHlcMeta);
    }
    if (data.containsKey('deleted_hlc')) {
      context.handle(
        _deletedHlcMeta,
        deletedHlc.isAcceptableOrUnknown(data['deleted_hlc']!, _deletedHlcMeta),
      );
    }
    if (data.containsKey('merged_into')) {
      context.handle(
        _mergedIntoMeta,
        mergedInto.isAcceptableOrUnknown(data['merged_into']!, _mergedIntoMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  FolderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FolderRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      color: Folders.$convertercolor.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}color'],
        )!,
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAt: Folders.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      updatedHlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_hlc'],
      )!,
      deletedHlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_hlc'],
      ),
      mergedInto: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}merged_into'],
      ),
    );
  }

  @override
  Folders createAlias(String alias) {
    return Folders(attachedDatabase, alias);
  }

  static TypeConverter<int, String> $convertercolor = const ColorColumn();
  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MomentColumn();
  @override
  bool get dontWriteConstraints => true;
}

class FolderRow extends DataClass implements Insertable<FolderRow> {
  final String id;
  final String name;
  final int color;
  final int sortOrder;
  final DateTime createdAt;
  final String updatedHlc;
  final String? deletedHlc;

  /// The folder that took this one's place, when two devices had made the same.
  final String? mergedInto;
  const FolderRow({
    required this.id,
    required this.name,
    required this.color,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedHlc,
    this.deletedHlc,
    this.mergedInto,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    {
      map['color'] = Variable<String>(Folders.$convertercolor.toSql(color));
    }
    map['sort_order'] = Variable<int>(sortOrder);
    {
      map['created_at'] = Variable<int>(
        Folders.$convertercreatedAt.toSql(createdAt),
      );
    }
    map['updated_hlc'] = Variable<String>(updatedHlc);
    if (!nullToAbsent || deletedHlc != null) {
      map['deleted_hlc'] = Variable<String>(deletedHlc);
    }
    if (!nullToAbsent || mergedInto != null) {
      map['merged_into'] = Variable<String>(mergedInto);
    }
    return map;
  }

  FoldersCompanion toCompanion(bool nullToAbsent) {
    return FoldersCompanion(
      id: Value(id),
      name: Value(name),
      color: Value(color),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedHlc: Value(updatedHlc),
      deletedHlc: deletedHlc == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedHlc),
      mergedInto: mergedInto == null && nullToAbsent
          ? const Value.absent()
          : Value(mergedInto),
    );
  }

  factory FolderRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FolderRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      color: serializer.fromJson<int>(json['color']),
      sortOrder: serializer.fromJson<int>(json['sort_order']),
      createdAt: serializer.fromJson<DateTime>(json['created_at']),
      updatedHlc: serializer.fromJson<String>(json['updated_hlc']),
      deletedHlc: serializer.fromJson<String?>(json['deleted_hlc']),
      mergedInto: serializer.fromJson<String?>(json['merged_into']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'color': serializer.toJson<int>(color),
      'sort_order': serializer.toJson<int>(sortOrder),
      'created_at': serializer.toJson<DateTime>(createdAt),
      'updated_hlc': serializer.toJson<String>(updatedHlc),
      'deleted_hlc': serializer.toJson<String?>(deletedHlc),
      'merged_into': serializer.toJson<String?>(mergedInto),
    };
  }

  FolderRow copyWith({
    String? id,
    String? name,
    int? color,
    int? sortOrder,
    DateTime? createdAt,
    String? updatedHlc,
    Value<String?> deletedHlc = const Value.absent(),
    Value<String?> mergedInto = const Value.absent(),
  }) => FolderRow(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedHlc: updatedHlc ?? this.updatedHlc,
    deletedHlc: deletedHlc.present ? deletedHlc.value : this.deletedHlc,
    mergedInto: mergedInto.present ? mergedInto.value : this.mergedInto,
  );
  FolderRow copyWithCompanion(FoldersCompanion data) {
    return FolderRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      color: data.color.present ? data.color.value : this.color,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedHlc: data.updatedHlc.present
          ? data.updatedHlc.value
          : this.updatedHlc,
      deletedHlc: data.deletedHlc.present
          ? data.deletedHlc.value
          : this.deletedHlc,
      mergedInto: data.mergedInto.present
          ? data.mergedInto.value
          : this.mergedInto,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FolderRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedHlc: $updatedHlc, ')
          ..write('deletedHlc: $deletedHlc, ')
          ..write('mergedInto: $mergedInto')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    color,
    sortOrder,
    createdAt,
    updatedHlc,
    deletedHlc,
    mergedInto,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FolderRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.color == this.color &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedHlc == this.updatedHlc &&
          other.deletedHlc == this.deletedHlc &&
          other.mergedInto == this.mergedInto);
}

class FoldersCompanion extends UpdateCompanion<FolderRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<int> color;
  final Value<int> sortOrder;
  final Value<DateTime> createdAt;
  final Value<String> updatedHlc;
  final Value<String?> deletedHlc;
  final Value<String?> mergedInto;
  final Value<int> rowid;
  const FoldersCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.color = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedHlc = const Value.absent(),
    this.deletedHlc = const Value.absent(),
    this.mergedInto = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  FoldersCompanion.insert({
    required String id,
    required String name,
    required int color,
    required int sortOrder,
    required DateTime createdAt,
    required String updatedHlc,
    this.deletedHlc = const Value.absent(),
    this.mergedInto = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       color = Value(color),
       sortOrder = Value(sortOrder),
       createdAt = Value(createdAt),
       updatedHlc = Value(updatedHlc);
  static Insertable<FolderRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? color,
    Expression<int>? sortOrder,
    Expression<int>? createdAt,
    Expression<String>? updatedHlc,
    Expression<String>? deletedHlc,
    Expression<String>? mergedInto,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (color != null) 'color': color,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedHlc != null) 'updated_hlc': updatedHlc,
      if (deletedHlc != null) 'deleted_hlc': deletedHlc,
      if (mergedInto != null) 'merged_into': mergedInto,
      if (rowid != null) 'rowid': rowid,
    });
  }

  FoldersCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<int>? color,
    Value<int>? sortOrder,
    Value<DateTime>? createdAt,
    Value<String>? updatedHlc,
    Value<String?>? deletedHlc,
    Value<String?>? mergedInto,
    Value<int>? rowid,
  }) {
    return FoldersCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedHlc: updatedHlc ?? this.updatedHlc,
      deletedHlc: deletedHlc ?? this.deletedHlc,
      mergedInto: mergedInto ?? this.mergedInto,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (color.present) {
      map['color'] = Variable<String>(
        Folders.$convertercolor.toSql(color.value),
      );
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        Folders.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (updatedHlc.present) {
      map['updated_hlc'] = Variable<String>(updatedHlc.value);
    }
    if (deletedHlc.present) {
      map['deleted_hlc'] = Variable<String>(deletedHlc.value);
    }
    if (mergedInto.present) {
      map['merged_into'] = Variable<String>(mergedInto.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FoldersCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedHlc: $updatedHlc, ')
          ..write('deletedHlc: $deletedHlc, ')
          ..write('mergedInto: $mergedInto, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Tags extends Table with TableInfo<Tags, TagRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Tags(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _nameKeyMeta = const VerificationMeta(
    'nameKey',
  );
  late final GeneratedColumn<String> nameKey = GeneratedColumn<String>(
    'name_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  late final GeneratedColumnWithTypeConverter<DateTime, int> createdAt =
      GeneratedColumn<int>(
        'created_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL',
      ).withConverter<DateTime>(Tags.$convertercreatedAt);
  static const VerificationMeta _updatedHlcMeta = const VerificationMeta(
    'updatedHlc',
  );
  late final GeneratedColumn<String> updatedHlc = GeneratedColumn<String>(
    'updated_hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _deletedHlcMeta = const VerificationMeta(
    'deletedHlc',
  );
  late final GeneratedColumn<String> deletedHlc = GeneratedColumn<String>(
    'deleted_hlc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _mergedIntoMeta = const VerificationMeta(
    'mergedInto',
  );
  late final GeneratedColumn<String> mergedInto = GeneratedColumn<String>(
    'merged_into',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    nameKey,
    createdAt,
    updatedHlc,
    deletedHlc,
    mergedInto,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<TagRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('name_key')) {
      context.handle(
        _nameKeyMeta,
        nameKey.isAcceptableOrUnknown(data['name_key']!, _nameKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_nameKeyMeta);
    }
    if (data.containsKey('updated_hlc')) {
      context.handle(
        _updatedHlcMeta,
        updatedHlc.isAcceptableOrUnknown(data['updated_hlc']!, _updatedHlcMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedHlcMeta);
    }
    if (data.containsKey('deleted_hlc')) {
      context.handle(
        _deletedHlcMeta,
        deletedHlc.isAcceptableOrUnknown(data['deleted_hlc']!, _deletedHlcMeta),
      );
    }
    if (data.containsKey('merged_into')) {
      context.handle(
        _mergedIntoMeta,
        mergedInto.isAcceptableOrUnknown(data['merged_into']!, _mergedIntoMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TagRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TagRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      nameKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name_key'],
      )!,
      createdAt: Tags.$convertercreatedAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}created_at'],
        )!,
      ),
      updatedHlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_hlc'],
      )!,
      deletedHlc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_hlc'],
      ),
      mergedInto: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}merged_into'],
      ),
    );
  }

  @override
  Tags createAlias(String alias) {
    return Tags(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $convertercreatedAt =
      const MomentColumn();
  @override
  bool get dontWriteConstraints => true;
}

class TagRow extends DataClass implements Insertable<TagRow> {
  final String id;
  final String name;

  /// The name in lowercase and trimmed. Two tags with the same one are the same.
  final String nameKey;
  final DateTime createdAt;
  final String updatedHlc;
  final String? deletedHlc;

  /// The tag that took this one's place, when two devices had made the same.
  final String? mergedInto;
  const TagRow({
    required this.id,
    required this.name,
    required this.nameKey,
    required this.createdAt,
    required this.updatedHlc,
    this.deletedHlc,
    this.mergedInto,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['name_key'] = Variable<String>(nameKey);
    {
      map['created_at'] = Variable<int>(
        Tags.$convertercreatedAt.toSql(createdAt),
      );
    }
    map['updated_hlc'] = Variable<String>(updatedHlc);
    if (!nullToAbsent || deletedHlc != null) {
      map['deleted_hlc'] = Variable<String>(deletedHlc);
    }
    if (!nullToAbsent || mergedInto != null) {
      map['merged_into'] = Variable<String>(mergedInto);
    }
    return map;
  }

  TagsCompanion toCompanion(bool nullToAbsent) {
    return TagsCompanion(
      id: Value(id),
      name: Value(name),
      nameKey: Value(nameKey),
      createdAt: Value(createdAt),
      updatedHlc: Value(updatedHlc),
      deletedHlc: deletedHlc == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedHlc),
      mergedInto: mergedInto == null && nullToAbsent
          ? const Value.absent()
          : Value(mergedInto),
    );
  }

  factory TagRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TagRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      nameKey: serializer.fromJson<String>(json['name_key']),
      createdAt: serializer.fromJson<DateTime>(json['created_at']),
      updatedHlc: serializer.fromJson<String>(json['updated_hlc']),
      deletedHlc: serializer.fromJson<String?>(json['deleted_hlc']),
      mergedInto: serializer.fromJson<String?>(json['merged_into']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'name_key': serializer.toJson<String>(nameKey),
      'created_at': serializer.toJson<DateTime>(createdAt),
      'updated_hlc': serializer.toJson<String>(updatedHlc),
      'deleted_hlc': serializer.toJson<String?>(deletedHlc),
      'merged_into': serializer.toJson<String?>(mergedInto),
    };
  }

  TagRow copyWith({
    String? id,
    String? name,
    String? nameKey,
    DateTime? createdAt,
    String? updatedHlc,
    Value<String?> deletedHlc = const Value.absent(),
    Value<String?> mergedInto = const Value.absent(),
  }) => TagRow(
    id: id ?? this.id,
    name: name ?? this.name,
    nameKey: nameKey ?? this.nameKey,
    createdAt: createdAt ?? this.createdAt,
    updatedHlc: updatedHlc ?? this.updatedHlc,
    deletedHlc: deletedHlc.present ? deletedHlc.value : this.deletedHlc,
    mergedInto: mergedInto.present ? mergedInto.value : this.mergedInto,
  );
  TagRow copyWithCompanion(TagsCompanion data) {
    return TagRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      nameKey: data.nameKey.present ? data.nameKey.value : this.nameKey,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedHlc: data.updatedHlc.present
          ? data.updatedHlc.value
          : this.updatedHlc,
      deletedHlc: data.deletedHlc.present
          ? data.deletedHlc.value
          : this.deletedHlc,
      mergedInto: data.mergedInto.present
          ? data.mergedInto.value
          : this.mergedInto,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TagRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedHlc: $updatedHlc, ')
          ..write('deletedHlc: $deletedHlc, ')
          ..write('mergedInto: $mergedInto')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    nameKey,
    createdAt,
    updatedHlc,
    deletedHlc,
    mergedInto,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TagRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.nameKey == this.nameKey &&
          other.createdAt == this.createdAt &&
          other.updatedHlc == this.updatedHlc &&
          other.deletedHlc == this.deletedHlc &&
          other.mergedInto == this.mergedInto);
}

class TagsCompanion extends UpdateCompanion<TagRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> nameKey;
  final Value<DateTime> createdAt;
  final Value<String> updatedHlc;
  final Value<String?> deletedHlc;
  final Value<String?> mergedInto;
  final Value<int> rowid;
  const TagsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.nameKey = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedHlc = const Value.absent(),
    this.deletedHlc = const Value.absent(),
    this.mergedInto = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TagsCompanion.insert({
    required String id,
    required String name,
    required String nameKey,
    required DateTime createdAt,
    required String updatedHlc,
    this.deletedHlc = const Value.absent(),
    this.mergedInto = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       nameKey = Value(nameKey),
       createdAt = Value(createdAt),
       updatedHlc = Value(updatedHlc);
  static Insertable<TagRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? nameKey,
    Expression<int>? createdAt,
    Expression<String>? updatedHlc,
    Expression<String>? deletedHlc,
    Expression<String>? mergedInto,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (nameKey != null) 'name_key': nameKey,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedHlc != null) 'updated_hlc': updatedHlc,
      if (deletedHlc != null) 'deleted_hlc': deletedHlc,
      if (mergedInto != null) 'merged_into': mergedInto,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TagsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? nameKey,
    Value<DateTime>? createdAt,
    Value<String>? updatedHlc,
    Value<String?>? deletedHlc,
    Value<String?>? mergedInto,
    Value<int>? rowid,
  }) {
    return TagsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      nameKey: nameKey ?? this.nameKey,
      createdAt: createdAt ?? this.createdAt,
      updatedHlc: updatedHlc ?? this.updatedHlc,
      deletedHlc: deletedHlc ?? this.deletedHlc,
      mergedInto: mergedInto ?? this.mergedInto,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nameKey.present) {
      map['name_key'] = Variable<String>(nameKey.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(
        Tags.$convertercreatedAt.toSql(createdAt.value),
      );
    }
    if (updatedHlc.present) {
      map['updated_hlc'] = Variable<String>(updatedHlc.value);
    }
    if (deletedHlc.present) {
      map['deleted_hlc'] = Variable<String>(deletedHlc.value);
    }
    if (mergedInto.present) {
      map['merged_into'] = Variable<String>(mergedInto.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TagsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedHlc: $updatedHlc, ')
          ..write('deletedHlc: $deletedHlc, ')
          ..write('mergedInto: $mergedInto, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class ReplacedName extends DataClass {
  final String id;
  final String? target;
  const ReplacedName({required this.id, this.target});
  factory ReplacedName.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReplacedName(
      id: serializer.fromJson<String>(json['id']),
      target: serializer.fromJson<String?>(json['target']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'target': serializer.toJson<String?>(target),
    };
  }

  ReplacedName copyWith({
    String? id,
    Value<String?> target = const Value.absent(),
  }) => ReplacedName(
    id: id ?? this.id,
    target: target.present ? target.value : this.target,
  );
  @override
  String toString() {
    return (StringBuffer('ReplacedName(')
          ..write('id: $id, ')
          ..write('target: $target')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, target);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReplacedName &&
          other.id == this.id &&
          other.target == this.target);
}

class ReplacedNames extends ViewInfo<ReplacedNames, ReplacedName>
    implements HasResultSet {
  final String? _alias;
  @override
  final _$JournalDatabase attachedDatabase;
  ReplacedNames(this.attachedDatabase, [this._alias]);
  @override
  List<GeneratedColumn> get $columns => [id, target];
  @override
  String get aliasedName => _alias ?? entityName;
  @override
  String get entityName => 'replaced_names';
  @override
  Map<SqlDialect, String> get createViewStatements => {
    SqlDialect.sqlite: 'CREATE VIEW replaced_names AS WITH RECURSIVE merged (id, target) AS (SELECT id, merged_into FROM folders WHERE merged_into IS NOT NULL UNION ALL SELECT id, merged_into FROM tags WHERE merged_into IS NOT NULL), followed (id, target) AS (SELECT id, target FROM merged UNION SELECT followed.id, merged.target FROM followed JOIN merged ON merged.id = followed.target) SELECT id, target FROM followed WHERE target NOT IN (SELECT id FROM merged)',
  };
  @override
  ReplacedNames get asDslTable => this;
  @override
  ReplacedName map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReplacedName(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      target: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target'],
      ),
    );
  }

  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> target = GeneratedColumn<String>(
    'target',
    aliasedName,
    true,
    type: DriftSqlType.string,
  );
  @override
  ReplacedNames createAlias(String alias) {
    return ReplacedNames(attachedDatabase, alias);
  }

  @override
  Query? get query => null;
  @override
  Set<String> get readTables => const {'folders', 'tags'};
}

class EntryTags extends Table with TableInfo<EntryTags, EntryTagRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  EntryTags(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _entryIdMeta = const VerificationMeta(
    'entryId',
  );
  late final GeneratedColumn<String> entryId = GeneratedColumn<String>(
    'entry_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _tagIdMeta = const VerificationMeta('tagId');
  late final GeneratedColumn<String> tagId = GeneratedColumn<String>(
    'tag_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [entryId, tagId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'entry_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<EntryTagRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('entry_id')) {
      context.handle(
        _entryIdMeta,
        entryId.isAcceptableOrUnknown(data['entry_id']!, _entryIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entryIdMeta);
    }
    if (data.containsKey('tag_id')) {
      context.handle(
        _tagIdMeta,
        tagId.isAcceptableOrUnknown(data['tag_id']!, _tagIdMeta),
      );
    } else if (isInserting) {
      context.missing(_tagIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {entryId, tagId};
  @override
  EntryTagRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntryTagRow(
      entryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entry_id'],
      )!,
      tagId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tag_id'],
      )!,
    );
  }

  @override
  EntryTags createAlias(String alias) {
    return EntryTags(attachedDatabase, alias);
  }

  @override
  bool get withoutRowId => true;
  @override
  List<String> get customConstraints => const [
    'PRIMARY KEY (entry_id, tag_id)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class EntryTagRow extends DataClass implements Insertable<EntryTagRow> {
  final String entryId;
  final String tagId;
  const EntryTagRow({required this.entryId, required this.tagId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['entry_id'] = Variable<String>(entryId);
    map['tag_id'] = Variable<String>(tagId);
    return map;
  }

  EntryTagsCompanion toCompanion(bool nullToAbsent) {
    return EntryTagsCompanion(entryId: Value(entryId), tagId: Value(tagId));
  }

  factory EntryTagRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntryTagRow(
      entryId: serializer.fromJson<String>(json['entry_id']),
      tagId: serializer.fromJson<String>(json['tag_id']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'entry_id': serializer.toJson<String>(entryId),
      'tag_id': serializer.toJson<String>(tagId),
    };
  }

  EntryTagRow copyWith({String? entryId, String? tagId}) =>
      EntryTagRow(entryId: entryId ?? this.entryId, tagId: tagId ?? this.tagId);
  EntryTagRow copyWithCompanion(EntryTagsCompanion data) {
    return EntryTagRow(
      entryId: data.entryId.present ? data.entryId.value : this.entryId,
      tagId: data.tagId.present ? data.tagId.value : this.tagId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntryTagRow(')
          ..write('entryId: $entryId, ')
          ..write('tagId: $tagId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(entryId, tagId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntryTagRow &&
          other.entryId == this.entryId &&
          other.tagId == this.tagId);
}

class EntryTagsCompanion extends UpdateCompanion<EntryTagRow> {
  final Value<String> entryId;
  final Value<String> tagId;
  const EntryTagsCompanion({
    this.entryId = const Value.absent(),
    this.tagId = const Value.absent(),
  });
  EntryTagsCompanion.insert({required String entryId, required String tagId})
    : entryId = Value(entryId),
      tagId = Value(tagId);
  static Insertable<EntryTagRow> custom({
    Expression<String>? entryId,
    Expression<String>? tagId,
  }) {
    return RawValuesInsertable({
      if (entryId != null) 'entry_id': entryId,
      if (tagId != null) 'tag_id': tagId,
    });
  }

  EntryTagsCompanion copyWith({Value<String>? entryId, Value<String>? tagId}) {
    return EntryTagsCompanion(
      entryId: entryId ?? this.entryId,
      tagId: tagId ?? this.tagId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (entryId.present) {
      map['entry_id'] = Variable<String>(entryId.value);
    }
    if (tagId.present) {
      map['tag_id'] = Variable<String>(tagId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntryTagsCompanion(')
          ..write('entryId: $entryId, ')
          ..write('tagId: $tagId')
          ..write(')'))
        .toString();
  }
}

class EntriesFts extends Table
    with
        TableInfo<EntriesFts, EntriesFt>,
        VirtualTableInfo<EntriesFts, EntriesFt> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  EntriesFts(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: '',
  );
  static const VerificationMeta _bodyTextMeta = const VerificationMeta(
    'bodyText',
  );
  late final GeneratedColumn<String> bodyText = GeneratedColumn<String>(
    'body_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: '',
  );
  @override
  List<GeneratedColumn> get $columns => [title, bodyText];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'entries_fts';
  @override
  VerificationContext validateIntegrity(
    Insertable<EntriesFt> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('body_text')) {
      context.handle(
        _bodyTextMeta,
        bodyText.isAcceptableOrUnknown(data['body_text']!, _bodyTextMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyTextMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => const {};
  @override
  EntriesFt map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntriesFt(
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      bodyText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_text'],
      )!,
    );
  }

  @override
  EntriesFts createAlias(String alias) {
    return EntriesFts(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
  @override
  String get moduleAndArgs =>
      'fts5(title, body_text, content = \'entries\', content_rowid = \'local_id\', tokenize = \'unicode61 remove_diacritics 2\', prefix = \'1 2\')';
}

class EntriesFt extends DataClass implements Insertable<EntriesFt> {
  final String title;
  final String bodyText;
  const EntriesFt({required this.title, required this.bodyText});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['title'] = Variable<String>(title);
    map['body_text'] = Variable<String>(bodyText);
    return map;
  }

  EntriesFtsCompanion toCompanion(bool nullToAbsent) {
    return EntriesFtsCompanion(title: Value(title), bodyText: Value(bodyText));
  }

  factory EntriesFt.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntriesFt(
      title: serializer.fromJson<String>(json['title']),
      bodyText: serializer.fromJson<String>(json['body_text']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'title': serializer.toJson<String>(title),
      'body_text': serializer.toJson<String>(bodyText),
    };
  }

  EntriesFt copyWith({String? title, String? bodyText}) => EntriesFt(
    title: title ?? this.title,
    bodyText: bodyText ?? this.bodyText,
  );
  EntriesFt copyWithCompanion(EntriesFtsCompanion data) {
    return EntriesFt(
      title: data.title.present ? data.title.value : this.title,
      bodyText: data.bodyText.present ? data.bodyText.value : this.bodyText,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntriesFt(')
          ..write('title: $title, ')
          ..write('bodyText: $bodyText')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(title, bodyText);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntriesFt &&
          other.title == this.title &&
          other.bodyText == this.bodyText);
}

class EntriesFtsCompanion extends UpdateCompanion<EntriesFt> {
  final Value<String> title;
  final Value<String> bodyText;
  final Value<int> rowid;
  const EntriesFtsCompanion({
    this.title = const Value.absent(),
    this.bodyText = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EntriesFtsCompanion.insert({
    required String title,
    required String bodyText,
    this.rowid = const Value.absent(),
  }) : title = Value(title),
       bodyText = Value(bodyText);
  static Insertable<EntriesFt> custom({
    Expression<String>? title,
    Expression<String>? bodyText,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (title != null) 'title': title,
      if (bodyText != null) 'body_text': bodyText,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EntriesFtsCompanion copyWith({
    Value<String>? title,
    Value<String>? bodyText,
    Value<int>? rowid,
  }) {
    return EntriesFtsCompanion(
      title: title ?? this.title,
      bodyText: bodyText ?? this.bodyText,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (bodyText.present) {
      map['body_text'] = Variable<String>(bodyText.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntriesFtsCompanion(')
          ..write('title: $title, ')
          ..write('bodyText: $bodyText, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class SyncCursor extends Table with TableInfo<SyncCursor, SyncCursorRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  SyncCursor(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _deviceIdMeta = const VerificationMeta(
    'deviceId',
  );
  late final GeneratedColumn<String> deviceId = GeneratedColumn<String>(
    'device_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY',
  );
  static const VerificationMeta _lastSeqAppliedMeta = const VerificationMeta(
    'lastSeqApplied',
  );
  late final GeneratedColumn<int> lastSeqApplied = GeneratedColumn<int>(
    'last_seq_applied',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [deviceId, lastSeqApplied];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_cursor';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncCursorRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('device_id')) {
      context.handle(
        _deviceIdMeta,
        deviceId.isAcceptableOrUnknown(data['device_id']!, _deviceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deviceIdMeta);
    }
    if (data.containsKey('last_seq_applied')) {
      context.handle(
        _lastSeqAppliedMeta,
        lastSeqApplied.isAcceptableOrUnknown(
          data['last_seq_applied']!,
          _lastSeqAppliedMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastSeqAppliedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {deviceId};
  @override
  SyncCursorRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncCursorRow(
      deviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}device_id'],
      )!,
      lastSeqApplied: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_seq_applied'],
      )!,
    );
  }

  @override
  SyncCursor createAlias(String alias) {
    return SyncCursor(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class SyncCursorRow extends DataClass implements Insertable<SyncCursorRow> {
  final String deviceId;
  final int lastSeqApplied;
  const SyncCursorRow({required this.deviceId, required this.lastSeqApplied});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['device_id'] = Variable<String>(deviceId);
    map['last_seq_applied'] = Variable<int>(lastSeqApplied);
    return map;
  }

  SyncCursorCompanion toCompanion(bool nullToAbsent) {
    return SyncCursorCompanion(
      deviceId: Value(deviceId),
      lastSeqApplied: Value(lastSeqApplied),
    );
  }

  factory SyncCursorRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncCursorRow(
      deviceId: serializer.fromJson<String>(json['device_id']),
      lastSeqApplied: serializer.fromJson<int>(json['last_seq_applied']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'device_id': serializer.toJson<String>(deviceId),
      'last_seq_applied': serializer.toJson<int>(lastSeqApplied),
    };
  }

  SyncCursorRow copyWith({String? deviceId, int? lastSeqApplied}) =>
      SyncCursorRow(
        deviceId: deviceId ?? this.deviceId,
        lastSeqApplied: lastSeqApplied ?? this.lastSeqApplied,
      );
  SyncCursorRow copyWithCompanion(SyncCursorCompanion data) {
    return SyncCursorRow(
      deviceId: data.deviceId.present ? data.deviceId.value : this.deviceId,
      lastSeqApplied: data.lastSeqApplied.present
          ? data.lastSeqApplied.value
          : this.lastSeqApplied,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncCursorRow(')
          ..write('deviceId: $deviceId, ')
          ..write('lastSeqApplied: $lastSeqApplied')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(deviceId, lastSeqApplied);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncCursorRow &&
          other.deviceId == this.deviceId &&
          other.lastSeqApplied == this.lastSeqApplied);
}

class SyncCursorCompanion extends UpdateCompanion<SyncCursorRow> {
  final Value<String> deviceId;
  final Value<int> lastSeqApplied;
  final Value<int> rowid;
  const SyncCursorCompanion({
    this.deviceId = const Value.absent(),
    this.lastSeqApplied = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncCursorCompanion.insert({
    required String deviceId,
    required int lastSeqApplied,
    this.rowid = const Value.absent(),
  }) : deviceId = Value(deviceId),
       lastSeqApplied = Value(lastSeqApplied);
  static Insertable<SyncCursorRow> custom({
    Expression<String>? deviceId,
    Expression<int>? lastSeqApplied,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (deviceId != null) 'device_id': deviceId,
      if (lastSeqApplied != null) 'last_seq_applied': lastSeqApplied,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncCursorCompanion copyWith({
    Value<String>? deviceId,
    Value<int>? lastSeqApplied,
    Value<int>? rowid,
  }) {
    return SyncCursorCompanion(
      deviceId: deviceId ?? this.deviceId,
      lastSeqApplied: lastSeqApplied ?? this.lastSeqApplied,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (deviceId.present) {
      map['device_id'] = Variable<String>(deviceId.value);
    }
    if (lastSeqApplied.present) {
      map['last_seq_applied'] = Variable<int>(lastSeqApplied.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncCursorCompanion(')
          ..write('deviceId: $deviceId, ')
          ..write('lastSeqApplied: $lastSeqApplied, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Outbox extends Table with TableInfo<Outbox, OutboxRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Outbox(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY AUTOINCREMENT',
  );
  static const VerificationMeta _recordTypeMeta = const VerificationMeta(
    'recordType',
  );
  late final GeneratedColumn<String> recordType = GeneratedColumn<String>(
    'record_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _recordIdMeta = const VerificationMeta(
    'recordId',
  );
  late final GeneratedColumn<String> recordId = GeneratedColumn<String>(
    'record_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  late final GeneratedColumnWithTypeConverter<DateTime, int> writtenAt =
      GeneratedColumn<int>(
        'written_at',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
        $customConstraints: 'NOT NULL',
      ).withConverter<DateTime>(Outbox.$converterwrittenAt);
  @override
  List<GeneratedColumn> get $columns => [
    seq,
    recordType,
    recordId,
    payload,
    writtenAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<OutboxRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('seq')) {
      context.handle(
        _seqMeta,
        seq.isAcceptableOrUnknown(data['seq']!, _seqMeta),
      );
    }
    if (data.containsKey('record_type')) {
      context.handle(
        _recordTypeMeta,
        recordType.isAcceptableOrUnknown(data['record_type']!, _recordTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_recordTypeMeta);
    }
    if (data.containsKey('record_id')) {
      context.handle(
        _recordIdMeta,
        recordId.isAcceptableOrUnknown(data['record_id']!, _recordIdMeta),
      );
    } else if (isInserting) {
      context.missing(_recordIdMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {seq};
  @override
  OutboxRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OutboxRow(
      seq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seq'],
      )!,
      recordType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}record_type'],
      )!,
      recordId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}record_id'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      writtenAt: Outbox.$converterwrittenAt.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}written_at'],
        )!,
      ),
    );
  }

  @override
  Outbox createAlias(String alias) {
    return Outbox(attachedDatabase, alias);
  }

  static TypeConverter<DateTime, int> $converterwrittenAt =
      const MomentColumn();
  @override
  bool get dontWriteConstraints => true;
}

class OutboxRow extends DataClass implements Insertable<OutboxRow> {
  final int seq;
  final String recordType;
  final String recordId;

  /// The whole record as JSON.
  final String payload;
  final DateTime writtenAt;
  const OutboxRow({
    required this.seq,
    required this.recordType,
    required this.recordId,
    required this.payload,
    required this.writtenAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['seq'] = Variable<int>(seq);
    map['record_type'] = Variable<String>(recordType);
    map['record_id'] = Variable<String>(recordId);
    map['payload'] = Variable<String>(payload);
    {
      map['written_at'] = Variable<int>(
        Outbox.$converterwrittenAt.toSql(writtenAt),
      );
    }
    return map;
  }

  OutboxCompanion toCompanion(bool nullToAbsent) {
    return OutboxCompanion(
      seq: Value(seq),
      recordType: Value(recordType),
      recordId: Value(recordId),
      payload: Value(payload),
      writtenAt: Value(writtenAt),
    );
  }

  factory OutboxRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OutboxRow(
      seq: serializer.fromJson<int>(json['seq']),
      recordType: serializer.fromJson<String>(json['record_type']),
      recordId: serializer.fromJson<String>(json['record_id']),
      payload: serializer.fromJson<String>(json['payload']),
      writtenAt: serializer.fromJson<DateTime>(json['written_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'seq': serializer.toJson<int>(seq),
      'record_type': serializer.toJson<String>(recordType),
      'record_id': serializer.toJson<String>(recordId),
      'payload': serializer.toJson<String>(payload),
      'written_at': serializer.toJson<DateTime>(writtenAt),
    };
  }

  OutboxRow copyWith({
    int? seq,
    String? recordType,
    String? recordId,
    String? payload,
    DateTime? writtenAt,
  }) => OutboxRow(
    seq: seq ?? this.seq,
    recordType: recordType ?? this.recordType,
    recordId: recordId ?? this.recordId,
    payload: payload ?? this.payload,
    writtenAt: writtenAt ?? this.writtenAt,
  );
  OutboxRow copyWithCompanion(OutboxCompanion data) {
    return OutboxRow(
      seq: data.seq.present ? data.seq.value : this.seq,
      recordType: data.recordType.present
          ? data.recordType.value
          : this.recordType,
      recordId: data.recordId.present ? data.recordId.value : this.recordId,
      payload: data.payload.present ? data.payload.value : this.payload,
      writtenAt: data.writtenAt.present ? data.writtenAt.value : this.writtenAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OutboxRow(')
          ..write('seq: $seq, ')
          ..write('recordType: $recordType, ')
          ..write('recordId: $recordId, ')
          ..write('payload: $payload, ')
          ..write('writtenAt: $writtenAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(seq, recordType, recordId, payload, writtenAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutboxRow &&
          other.seq == this.seq &&
          other.recordType == this.recordType &&
          other.recordId == this.recordId &&
          other.payload == this.payload &&
          other.writtenAt == this.writtenAt);
}

class OutboxCompanion extends UpdateCompanion<OutboxRow> {
  final Value<int> seq;
  final Value<String> recordType;
  final Value<String> recordId;
  final Value<String> payload;
  final Value<DateTime> writtenAt;
  const OutboxCompanion({
    this.seq = const Value.absent(),
    this.recordType = const Value.absent(),
    this.recordId = const Value.absent(),
    this.payload = const Value.absent(),
    this.writtenAt = const Value.absent(),
  });
  OutboxCompanion.insert({
    this.seq = const Value.absent(),
    required String recordType,
    required String recordId,
    required String payload,
    required DateTime writtenAt,
  }) : recordType = Value(recordType),
       recordId = Value(recordId),
       payload = Value(payload),
       writtenAt = Value(writtenAt);
  static Insertable<OutboxRow> custom({
    Expression<int>? seq,
    Expression<String>? recordType,
    Expression<String>? recordId,
    Expression<String>? payload,
    Expression<int>? writtenAt,
  }) {
    return RawValuesInsertable({
      if (seq != null) 'seq': seq,
      if (recordType != null) 'record_type': recordType,
      if (recordId != null) 'record_id': recordId,
      if (payload != null) 'payload': payload,
      if (writtenAt != null) 'written_at': writtenAt,
    });
  }

  OutboxCompanion copyWith({
    Value<int>? seq,
    Value<String>? recordType,
    Value<String>? recordId,
    Value<String>? payload,
    Value<DateTime>? writtenAt,
  }) {
    return OutboxCompanion(
      seq: seq ?? this.seq,
      recordType: recordType ?? this.recordType,
      recordId: recordId ?? this.recordId,
      payload: payload ?? this.payload,
      writtenAt: writtenAt ?? this.writtenAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (recordType.present) {
      map['record_type'] = Variable<String>(recordType.value);
    }
    if (recordId.present) {
      map['record_id'] = Variable<String>(recordId.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (writtenAt.present) {
      map['written_at'] = Variable<int>(
        Outbox.$converterwrittenAt.toSql(writtenAt.value),
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutboxCompanion(')
          ..write('seq: $seq, ')
          ..write('recordType: $recordType, ')
          ..write('recordId: $recordId, ')
          ..write('payload: $payload, ')
          ..write('writtenAt: $writtenAt')
          ..write(')'))
        .toString();
  }
}

class Uploads extends Table with TableInfo<Uploads, UploadRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Uploads(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL PRIMARY KEY',
  );
  static const VerificationMeta _fileMeta = const VerificationMeta('file');
  late final GeneratedColumn<Uint8List> file = GeneratedColumn<Uint8List>(
    'file',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  @override
  List<GeneratedColumn> get $columns => [seq, file];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'uploads';
  @override
  VerificationContext validateIntegrity(
    Insertable<UploadRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('seq')) {
      context.handle(
        _seqMeta,
        seq.isAcceptableOrUnknown(data['seq']!, _seqMeta),
      );
    }
    if (data.containsKey('file')) {
      context.handle(
        _fileMeta,
        file.isAcceptableOrUnknown(data['file']!, _fileMeta),
      );
    } else if (isInserting) {
      context.missing(_fileMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {seq};
  @override
  UploadRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UploadRow(
      seq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seq'],
      )!,
      file: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}file'],
      )!,
    );
  }

  @override
  Uploads createAlias(String alias) {
    return Uploads(attachedDatabase, alias);
  }

  @override
  bool get dontWriteConstraints => true;
}

class UploadRow extends DataClass implements Insertable<UploadRow> {
  final int seq;
  final Uint8List file;
  const UploadRow({required this.seq, required this.file});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['seq'] = Variable<int>(seq);
    map['file'] = Variable<Uint8List>(file);
    return map;
  }

  UploadsCompanion toCompanion(bool nullToAbsent) {
    return UploadsCompanion(seq: Value(seq), file: Value(file));
  }

  factory UploadRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UploadRow(
      seq: serializer.fromJson<int>(json['seq']),
      file: serializer.fromJson<Uint8List>(json['file']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'seq': serializer.toJson<int>(seq),
      'file': serializer.toJson<Uint8List>(file),
    };
  }

  UploadRow copyWith({int? seq, Uint8List? file}) =>
      UploadRow(seq: seq ?? this.seq, file: file ?? this.file);
  UploadRow copyWithCompanion(UploadsCompanion data) {
    return UploadRow(
      seq: data.seq.present ? data.seq.value : this.seq,
      file: data.file.present ? data.file.value : this.file,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UploadRow(')
          ..write('seq: $seq, ')
          ..write('file: $file')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(seq, $driftBlobEquality.hash(file));
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UploadRow &&
          other.seq == this.seq &&
          $driftBlobEquality.equals(other.file, this.file));
}

class UploadsCompanion extends UpdateCompanion<UploadRow> {
  final Value<int> seq;
  final Value<Uint8List> file;
  const UploadsCompanion({
    this.seq = const Value.absent(),
    this.file = const Value.absent(),
  });
  UploadsCompanion.insert({
    this.seq = const Value.absent(),
    required Uint8List file,
  }) : file = Value(file);
  static Insertable<UploadRow> custom({
    Expression<int>? seq,
    Expression<Uint8List>? file,
  }) {
    return RawValuesInsertable({
      if (seq != null) 'seq': seq,
      if (file != null) 'file': file,
    });
  }

  UploadsCompanion copyWith({Value<int>? seq, Value<Uint8List>? file}) {
    return UploadsCompanion(seq: seq ?? this.seq, file: file ?? this.file);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (file.present) {
      map['file'] = Variable<Uint8List>(file.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UploadsCompanion(')
          ..write('seq: $seq, ')
          ..write('file: $file')
          ..write(')'))
        .toString();
  }
}

class $MetaTable extends Meta with TableInfo<$MetaTable, MetaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MetaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<MetaRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  MetaRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MetaRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $MetaTable createAlias(String alias) {
    return $MetaTable(attachedDatabase, alias);
  }
}

class MetaRow extends DataClass implements Insertable<MetaRow> {
  final String key;
  final String value;
  const MetaRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  MetaCompanion toCompanion(bool nullToAbsent) {
    return MetaCompanion(key: Value(key), value: Value(value));
  }

  factory MetaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MetaRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  MetaRow copyWith({String? key, String? value}) =>
      MetaRow(key: key ?? this.key, value: value ?? this.value);
  MetaRow copyWithCompanion(MetaCompanion data) {
    return MetaRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MetaRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MetaRow && other.key == this.key && other.value == this.value);
}

class MetaCompanion extends UpdateCompanion<MetaRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const MetaCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MetaCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<MetaRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MetaCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return MetaCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MetaCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$JournalDatabase extends GeneratedDatabase {
  _$JournalDatabase(QueryExecutor e) : super(e);
  $JournalDatabaseManager get managers => $JournalDatabaseManager(this);
  late final Entries entries = Entries(this);
  late final Folders folders = Folders(this);
  late final Tags tags = Tags(this);
  late final Index tagsByName = Index(
    'tags_by_name',
    'CREATE UNIQUE INDEX tags_by_name ON tags (name_key) WHERE deleted_hlc IS NULL',
  );
  late final ReplacedNames replacedNames = ReplacedNames(this);
  late final EntryTags entryTags = EntryTags(this);
  late final Index entryTagsByTag = Index(
    'entry_tags_by_tag',
    'CREATE INDEX entry_tags_by_tag ON entry_tags (tag_id)',
  );
  late final Index entriesByFolder = Index(
    'entries_by_folder',
    'CREATE INDEX entries_by_folder ON entries (folder_id) WHERE deleted_hlc IS NULL',
  );
  late final Index entriesByDay = Index(
    'entries_by_day',
    'CREATE INDEX entries_by_day ON entries (entry_date, entry_time, created_at, id, kind, mood, folder_id) WHERE deleted_hlc IS NULL',
  );
  late final Trigger entryTagsInsert = Trigger(
    'CREATE TRIGGER entry_tags_insert AFTER INSERT ON entries BEGIN INSERT INTO entry_tags (entry_id, tag_id) SELECT DISTINCT new.id, value FROM json_each(new.tag_ids) WHERE new.deleted_hlc IS NULL; END',
    'entry_tags_insert',
  );
  late final Trigger entryTagsUpdate = Trigger(
    'CREATE TRIGGER entry_tags_update AFTER UPDATE OF tag_ids, deleted_hlc ON entries BEGIN DELETE FROM entry_tags WHERE entry_id = old.id; INSERT INTO entry_tags (entry_id, tag_id) SELECT DISTINCT new.id, value FROM json_each(new.tag_ids) WHERE new.deleted_hlc IS NULL; END',
    'entry_tags_update',
  );
  late final Trigger entryTagsDelete = Trigger(
    'CREATE TRIGGER entry_tags_delete AFTER DELETE ON entries BEGIN DELETE FROM entry_tags WHERE entry_id = old.id; END',
    'entry_tags_delete',
  );
  late final EntriesFts entriesFts = EntriesFts(this);
  late final Trigger entrySearchInsert = Trigger(
    'CREATE TRIGGER entry_search_insert AFTER INSERT ON entries BEGIN INSERT INTO entries_fts ("rowid", title, body_text) VALUES (new.local_id, new.title, new.body_text); END',
    'entry_search_insert',
  );
  late final Trigger entrySearchUpdate = Trigger(
    'CREATE TRIGGER entry_search_update AFTER UPDATE OF title, body_text ON entries BEGIN INSERT INTO entries_fts (entries_fts, "rowid", title, body_text) VALUES (\'delete\', old.local_id, old.title, old.body_text); INSERT INTO entries_fts ("rowid", title, body_text) VALUES (new.local_id, new.title, new.body_text); END',
    'entry_search_update',
  );
  late final Trigger entrySearchDelete = Trigger(
    'CREATE TRIGGER entry_search_delete AFTER DELETE ON entries BEGIN INSERT INTO entries_fts (entries_fts, "rowid", title, body_text) VALUES (\'delete\', old.local_id, old.title, old.body_text); END',
    'entry_search_delete',
  );
  late final SyncCursor syncCursor = SyncCursor(this);
  late final Outbox outbox = Outbox(this);
  late final Index outboxByRecord = Index(
    'outbox_by_record',
    'CREATE INDEX outbox_by_record ON outbox (record_type, record_id)',
  );
  late final Uploads uploads = Uploads(this);
  late final $MetaTable meta = $MetaTable(this);
  Selectable<EntryListItem> entryList(
    String? kind,
    String? folderId,
    String? firstDay,
    String? lastDay,
    int moodCount,
    List<Mood?> moods,
    int tagCount,
    List<String> tagIds,
    String? words,
    int limit,
  ) {
    var $arrayStartIndex = 9;
    final expandedmoods = $expandVar($arrayStartIndex, moods.length);
    $arrayStartIndex += moods.length;
    final expandedtagIds = $expandVar($arrayStartIndex, tagIds.length);
    $arrayStartIndex += tagIds.length;
    return customSelect(
      'WITH matching AS MATERIALIZED (SELECT entry.local_id, entry.entry_date, entry.entry_time, entry.created_at, entry.id FROM entries AS entry WHERE entry.deleted_hlc IS NULL AND (?1 IS NULL OR entry.kind = ?1) AND (?2 IS NULL OR entry.folder_id = ?2 OR entry.folder_id IN (SELECT id FROM replaced_names WHERE target = ?2)) AND (?3 IS NULL OR entry.entry_date >= ?3) AND (?4 IS NULL OR entry.entry_date <= ?4) AND (?5 = 0 OR entry.mood IN ($expandedmoods)) AND (?6 = 0 OR entry.id IN (SELECT link.entry_id FROM entry_tags AS link LEFT JOIN replaced_names AS replaced ON replaced.id = link.tag_id WHERE coalesce(replaced.target, link.tag_id) IN ($expandedtagIds) GROUP BY link.entry_id HAVING count(DISTINCT coalesce(replaced.target, link.tag_id)) = ?6)) AND (?7 IS NULL OR entry.local_id IN (SELECT "rowid" FROM entries_fts WHERE entries_fts MATCH ?7))), months AS MATERIALIZED (SELECT substr(entry_date, 1, 7) AS month, count(*) AS size FROM matching GROUP BY month), shown AS MATERIALIZED (SELECT local_id FROM matching ORDER BY entry_date DESC, entry_time DESC, created_at DESC, id DESC LIMIT ?8), marks AS MATERIALIZED (SELECT "rowid" AS local_id, snippet(entries_fts, 0, char(2), char(3), \'…\', 24) AS title, substr(snippet(entries_fts, 1, char(2), char(3), \'…\', 24), 1, 300) AS excerpt FROM entries_fts WHERE entries_fts MATCH coalesce(?7, \'""\') AND +"rowid" IN (SELECT local_id FROM shown)), replaced AS MATERIALIZED (SELECT id, target FROM replaced_names) SELECT entry.id, entry.kind, entry.entry_date, entry.entry_time, coalesce(marks.title, entry.title) AS title, coalesce(marks.excerpt, substr(entry.body_text, 1, 200)) AS excerpt, entry.mood, folder.name AS folder_name, folder.color AS folder_color, (SELECT json_group_array(name) FROM (SELECT DISTINCT tag.name AS name FROM entry_tags AS link LEFT JOIN replaced ON replaced.id = link.tag_id JOIN tags AS tag ON tag.id = coalesce(replaced.target, link.tag_id) AND tag.deleted_hlc IS NULL WHERE link.entry_id = entry.id ORDER BY tag.name_key)) AS tag_names, entry.source, months.size AS month_size, (SELECT count(*) FROM matching) AS total FROM shown JOIN entries AS entry ON entry.local_id = shown.local_id JOIN months ON months.month = substr(entry.entry_date, 1, 7) LEFT JOIN marks ON marks.local_id = entry.local_id LEFT JOIN replaced ON replaced.id = entry.folder_id LEFT JOIN folders AS folder ON folder.id = coalesce(replaced.target, entry.folder_id) AND folder.deleted_hlc IS NULL ORDER BY entry.entry_date DESC, entry.entry_time DESC, entry.created_at DESC, entry.id DESC',
      variables: [
        Variable<String>(kind),
        Variable<String>(folderId),
        Variable<String>(firstDay),
        Variable<String>(lastDay),
        Variable<int>(moodCount),
        Variable<int>(tagCount),
        Variable<String>(words),
        Variable<int>(limit),
        for (var $ in moods) Variable<int>(Entries.$convertermoodn.toSql($)),
        for (var $ in tagIds) Variable<String>($),
      ],
      readsFrom: {
        this.entries,
        this.entryTags,
        this.entriesFts,
        this.folders,
        this.tags,
      },
    ).map(
      (QueryRow row) => EntryListItem(
        id: row.read<String>('id'),
        kind: Entries.$converterkind.fromSql(row.read<String>('kind')),
        entryDate: Entries.$converterentryDate.fromSql(
          row.read<String>('entry_date'),
        ),
        entryTime: NullAwareTypeConverter.wrapFromSql(
          Entries.$converterentryTime,
          row.readNullable<String>('entry_time'),
        ),
        title: row.read<String>('title'),
        excerpt: row.read<String>('excerpt'),
        mood: NullAwareTypeConverter.wrapFromSql(
          Entries.$convertermood,
          row.readNullable<int>('mood'),
        ),
        folderName: row.readNullable<String>('folder_name'),
        folderColor: NullAwareTypeConverter.wrapFromSql(
          Folders.$convertercolor,
          row.readNullable<String>('folder_color'),
        ),
        tagNames: const TextListColumn().fromSql(row.read<String>('tag_names')),
        source: Entries.$convertersource.fromSql(row.read<String>('source')),
        monthSize: row.read<int>('month_size'),
        total: row.read<int>('total'),
      ),
    );
  }

  Selectable<DayWithCount> matchingDays(
    Day from,
    Day until,
    String? kind,
    String? folderId,
    String? firstDay,
    String? lastDay,
    int moodCount,
    List<Mood?> moods,
    int tagCount,
    List<String> tagIds,
    String? words,
  ) {
    var $arrayStartIndex = 10;
    final expandedmoods = $expandVar($arrayStartIndex, moods.length);
    $arrayStartIndex += moods.length;
    final expandedtagIds = $expandVar($arrayStartIndex, tagIds.length);
    $arrayStartIndex += tagIds.length;
    return customSelect(
      'SELECT entry.entry_date, count(*) AS entry_count FROM entries AS entry WHERE entry.entry_date BETWEEN ?1 AND ?2 AND entry.deleted_hlc IS NULL AND (?3 IS NULL OR entry.kind = ?3) AND (?4 IS NULL OR entry.folder_id = ?4 OR entry.folder_id IN (SELECT id FROM replaced_names WHERE target = ?4)) AND (?5 IS NULL OR entry.entry_date >= ?5) AND (?6 IS NULL OR entry.entry_date <= ?6) AND (?7 = 0 OR entry.mood IN ($expandedmoods)) AND (?8 = 0 OR entry.id IN (SELECT link.entry_id FROM entry_tags AS link LEFT JOIN replaced_names AS replaced ON replaced.id = link.tag_id WHERE coalesce(replaced.target, link.tag_id) IN ($expandedtagIds) GROUP BY link.entry_id HAVING count(DISTINCT coalesce(replaced.target, link.tag_id)) = ?8)) AND (?9 IS NULL OR entry.local_id IN (SELECT "rowid" FROM entries_fts WHERE entries_fts MATCH ?9)) GROUP BY entry.entry_date',
      variables: [
        Variable<String>(Entries.$converterentryDate.toSql(from)),
        Variable<String>(Entries.$converterentryDate.toSql(until)),
        Variable<String>(kind),
        Variable<String>(folderId),
        Variable<String>(firstDay),
        Variable<String>(lastDay),
        Variable<int>(moodCount),
        Variable<int>(tagCount),
        Variable<String>(words),
        for (var $ in moods) Variable<int>(Entries.$convertermoodn.toSql($)),
        for (var $ in tagIds) Variable<String>($),
      ],
      readsFrom: {
        this.entries,
        this.entryTags,
        this.entriesFts,
        this.folders,
        this.tags,
      },
    ).map(
      (QueryRow row) => DayWithCount(
        entryDate: Entries.$converterentryDate.fromSql(
          row.read<String>('entry_date'),
        ),
        entryCount: row.read<int>('entry_count'),
      ),
    );
  }

  Selectable<FolderWithCount> folderList() {
    return customSelect(
      'SELECT"folder"."id" AS "nested_0.id", "folder"."name" AS "nested_0.name", "folder"."color" AS "nested_0.color", "folder"."sort_order" AS "nested_0.sort_order", "folder"."created_at" AS "nested_0.created_at", "folder"."updated_hlc" AS "nested_0.updated_hlc", "folder"."deleted_hlc" AS "nested_0.deleted_hlc", "folder"."merged_into" AS "nested_0.merged_into", (SELECT count(*) FROM entries AS entry WHERE entry.deleted_hlc IS NULL AND entry.folder_id IN (SELECT folder.id UNION ALL SELECT id FROM replaced_names WHERE target = folder.id)) AS entry_count FROM folders AS folder WHERE folder.deleted_hlc IS NULL ORDER BY folder.sort_order, folder.name, folder.id',
      variables: [],
      readsFrom: {this.entries, this.folders, this.tags},
    ).asyncMap(
      (QueryRow row) async => FolderWithCount(
        folder: await this.folders.mapFromRow(row, tablePrefix: 'nested_0'),
        entryCount: row.read<int>('entry_count'),
      ),
    );
  }

  Selectable<TagWithCount> tagList() {
    return customSelect(
      'SELECT"tag"."id" AS "nested_0.id", "tag"."name" AS "nested_0.name", "tag"."name_key" AS "nested_0.name_key", "tag"."created_at" AS "nested_0.created_at", "tag"."updated_hlc" AS "nested_0.updated_hlc", "tag"."deleted_hlc" AS "nested_0.deleted_hlc", "tag"."merged_into" AS "nested_0.merged_into", (SELECT count(DISTINCT link.entry_id) FROM entry_tags AS link WHERE link.tag_id IN (SELECT tag.id UNION ALL SELECT id FROM replaced_names WHERE target = tag.id)) AS entry_count FROM tags AS tag WHERE tag.deleted_hlc IS NULL ORDER BY tag.name_key',
      variables: [],
      readsFrom: {this.entryTags, this.tags, this.folders},
    ).asyncMap(
      (QueryRow row) async => TagWithCount(
        tag: await this.tags.mapFromRow(row, tablePrefix: 'nested_0'),
        entryCount: row.read<int>('entry_count'),
      ),
    );
  }

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    entries,
    folders,
    tags,
    tagsByName,
    replacedNames,
    entryTags,
    entryTagsByTag,
    entriesByFolder,
    entriesByDay,
    entryTagsInsert,
    entryTagsUpdate,
    entryTagsDelete,
    entriesFts,
    entrySearchInsert,
    entrySearchUpdate,
    entrySearchDelete,
    syncCursor,
    outbox,
    outboxByRecord,
    uploads,
    meta,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [TableUpdate('entry_tags', kind: UpdateKind.insert)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [
        TableUpdate('entry_tags', kind: UpdateKind.delete),
        TableUpdate('entry_tags', kind: UpdateKind.insert),
      ],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('entry_tags', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.insert,
      ),
      result: [TableUpdate('entries_fts', kind: UpdateKind.insert)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.update,
      ),
      result: [TableUpdate('entries_fts', kind: UpdateKind.insert)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('entries_fts', kind: UpdateKind.insert)],
    ),
  ]);
}

typedef $EntriesCreateCompanionBuilder = EntriesCompanion Function({
  Value<int> localId,
  required String id,
  required EntryKind kind,
  required Day entryDate,
  Value<ClockTime?> entryTime,
  required String title,
  required String bodyDelta,
  required String bodyText,
  Value<Mood?> mood,
  Value<String?> folderId,
  required List<String> tagIds,
  required DateTime createdAt,
  required String updatedHlc,
  Value<String?> deletedHlc,
  required EntrySource source,
  Value<String?> sourceRef,
  required String extras,
  Value<List<String>> madeFrom,
});
typedef $EntriesUpdateCompanionBuilder = EntriesCompanion Function({
  Value<int> localId,
  Value<String> id,
  Value<EntryKind> kind,
  Value<Day> entryDate,
  Value<ClockTime?> entryTime,
  Value<String> title,
  Value<String> bodyDelta,
  Value<String> bodyText,
  Value<Mood?> mood,
  Value<String?> folderId,
  Value<List<String>> tagIds,
  Value<DateTime> createdAt,
  Value<String> updatedHlc,
  Value<String?> deletedHlc,
  Value<EntrySource> source,
  Value<String?> sourceRef,
  Value<String> extras,
  Value<List<String>> madeFrom,
});

class $EntriesFilterComposer extends Composer<_$JournalDatabase, Entries> {
  $EntriesFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<EntryKind, EntryKind, String> get kind =>
      $composableBuilder(
        column: $table.kind,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<Day, Day, String> get entryDate =>
      $composableBuilder(
        column: $table.entryDate,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<ClockTime?, ClockTime, String> get entryTime =>
      $composableBuilder(
        column: $table.entryTime,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bodyDelta => $composableBuilder(
    column: $table.bodyDelta,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bodyText => $composableBuilder(
    column: $table.bodyText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<Mood?, Mood, int> get mood =>
      $composableBuilder(
        column: $table.mood,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get folderId => $composableBuilder(
    column: $table.folderId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<List<String>, List<String>, String>
  get tagIds => $composableBuilder(
    column: $table.tagIds,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get updatedHlc => $composableBuilder(
    column: $table.updatedHlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedHlc => $composableBuilder(
    column: $table.deletedHlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<EntrySource, EntrySource, String> get source =>
      $composableBuilder(
        column: $table.source,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get sourceRef => $composableBuilder(
    column: $table.sourceRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get extras => $composableBuilder(
    column: $table.extras,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<List<String>, List<String>, String>
  get madeFrom => $composableBuilder(
    column: $table.madeFrom,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );
}

class $EntriesOrderingComposer extends Composer<_$JournalDatabase, Entries> {
  $EntriesOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entryDate => $composableBuilder(
    column: $table.entryDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entryTime => $composableBuilder(
    column: $table.entryTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bodyDelta => $composableBuilder(
    column: $table.bodyDelta,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bodyText => $composableBuilder(
    column: $table.bodyText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get mood => $composableBuilder(
    column: $table.mood,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get folderId => $composableBuilder(
    column: $table.folderId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagIds => $composableBuilder(
    column: $table.tagIds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedHlc => $composableBuilder(
    column: $table.updatedHlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedHlc => $composableBuilder(
    column: $table.deletedHlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceRef => $composableBuilder(
    column: $table.sourceRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extras => $composableBuilder(
    column: $table.extras,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get madeFrom => $composableBuilder(
    column: $table.madeFrom,
    builder: (column) => ColumnOrderings(column),
  );
}

class $EntriesAnnotationComposer extends Composer<_$JournalDatabase, Entries> {
  $EntriesAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get localId =>
      $composableBuilder(column: $table.localId, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumnWithTypeConverter<EntryKind, String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Day, String> get entryDate =>
      $composableBuilder(column: $table.entryDate, builder: (column) => column);

  GeneratedColumnWithTypeConverter<ClockTime?, String> get entryTime =>
      $composableBuilder(column: $table.entryTime, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get bodyDelta =>
      $composableBuilder(column: $table.bodyDelta, builder: (column) => column);

  GeneratedColumn<String> get bodyText =>
      $composableBuilder(column: $table.bodyText, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Mood?, int> get mood =>
      $composableBuilder(column: $table.mood, builder: (column) => column);

  GeneratedColumn<String> get folderId =>
      $composableBuilder(column: $table.folderId, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get tagIds =>
      $composableBuilder(column: $table.tagIds, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedHlc => $composableBuilder(
    column: $table.updatedHlc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get deletedHlc => $composableBuilder(
    column: $table.deletedHlc,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<EntrySource, String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get sourceRef =>
      $composableBuilder(column: $table.sourceRef, builder: (column) => column);

  GeneratedColumn<String> get extras =>
      $composableBuilder(column: $table.extras, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get madeFrom =>
      $composableBuilder(column: $table.madeFrom, builder: (column) => column);
}

class $EntriesTableManager
    extends
        RootTableManager<
          _$JournalDatabase,
          Entries,
          EntryRow,
          $EntriesFilterComposer,
          $EntriesOrderingComposer,
          $EntriesAnnotationComposer,
          $EntriesCreateCompanionBuilder,
          $EntriesUpdateCompanionBuilder,
          (EntryRow, BaseReferences<_$JournalDatabase, Entries, EntryRow>),
          EntryRow,
          PrefetchHooks Function()
        > {
  $EntriesTableManager(_$JournalDatabase db, Entries table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $EntriesFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $EntriesOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $EntriesAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> localId = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<EntryKind> kind = const Value.absent(),
                Value<Day> entryDate = const Value.absent(),
                Value<ClockTime?> entryTime = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> bodyDelta = const Value.absent(),
                Value<String> bodyText = const Value.absent(),
                Value<Mood?> mood = const Value.absent(),
                Value<String?> folderId = const Value.absent(),
                Value<List<String>> tagIds = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> updatedHlc = const Value.absent(),
                Value<String?> deletedHlc = const Value.absent(),
                Value<EntrySource> source = const Value.absent(),
                Value<String?> sourceRef = const Value.absent(),
                Value<String> extras = const Value.absent(),
                Value<List<String>> madeFrom = const Value.absent(),
              }) => EntriesCompanion(
                localId: localId,
                id: id,
                kind: kind,
                entryDate: entryDate,
                entryTime: entryTime,
                title: title,
                bodyDelta: bodyDelta,
                bodyText: bodyText,
                mood: mood,
                folderId: folderId,
                tagIds: tagIds,
                createdAt: createdAt,
                updatedHlc: updatedHlc,
                deletedHlc: deletedHlc,
                source: source,
                sourceRef: sourceRef,
                extras: extras,
                madeFrom: madeFrom,
              ),
          createCompanionCallback:
              ({
                Value<int> localId = const Value.absent(),
                required String id,
                required EntryKind kind,
                required Day entryDate,
                Value<ClockTime?> entryTime = const Value.absent(),
                required String title,
                required String bodyDelta,
                required String bodyText,
                Value<Mood?> mood = const Value.absent(),
                Value<String?> folderId = const Value.absent(),
                required List<String> tagIds,
                required DateTime createdAt,
                required String updatedHlc,
                Value<String?> deletedHlc = const Value.absent(),
                required EntrySource source,
                Value<String?> sourceRef = const Value.absent(),
                required String extras,
                Value<List<String>> madeFrom = const Value.absent(),
              }) => EntriesCompanion.insert(
                localId: localId,
                id: id,
                kind: kind,
                entryDate: entryDate,
                entryTime: entryTime,
                title: title,
                bodyDelta: bodyDelta,
                bodyText: bodyText,
                mood: mood,
                folderId: folderId,
                tagIds: tagIds,
                createdAt: createdAt,
                updatedHlc: updatedHlc,
                deletedHlc: deletedHlc,
                source: source,
                sourceRef: sourceRef,
                extras: extras,
                madeFrom: madeFrom,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Entries, EntryRow>(table),
                  BaseReferences<_$JournalDatabase, Entries, EntryRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $EntriesProcessedTableManager =
    ProcessedTableManager<
      _$JournalDatabase,
      Entries,
      EntryRow,
      $EntriesFilterComposer,
      $EntriesOrderingComposer,
      $EntriesAnnotationComposer,
      $EntriesCreateCompanionBuilder,
      $EntriesUpdateCompanionBuilder,
      (EntryRow, BaseReferences<_$JournalDatabase, Entries, EntryRow>),
      EntryRow,
      PrefetchHooks Function()
    >;
typedef $FoldersCreateCompanionBuilder = FoldersCompanion Function({
  required String id,
  required String name,
  required int color,
  required int sortOrder,
  required DateTime createdAt,
  required String updatedHlc,
  Value<String?> deletedHlc,
  Value<String?> mergedInto,
  Value<int> rowid,
});
typedef $FoldersUpdateCompanionBuilder = FoldersCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<int> color,
  Value<int> sortOrder,
  Value<DateTime> createdAt,
  Value<String> updatedHlc,
  Value<String?> deletedHlc,
  Value<String?> mergedInto,
  Value<int> rowid,
});

class $FoldersFilterComposer extends Composer<_$JournalDatabase, Folders> {
  $FoldersFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<int, int, String> get color =>
      $composableBuilder(
        column: $table.color,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get updatedHlc => $composableBuilder(
    column: $table.updatedHlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedHlc => $composableBuilder(
    column: $table.deletedHlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mergedInto => $composableBuilder(
    column: $table.mergedInto,
    builder: (column) => ColumnFilters(column),
  );
}

class $FoldersOrderingComposer extends Composer<_$JournalDatabase, Folders> {
  $FoldersOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedHlc => $composableBuilder(
    column: $table.updatedHlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedHlc => $composableBuilder(
    column: $table.deletedHlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mergedInto => $composableBuilder(
    column: $table.mergedInto,
    builder: (column) => ColumnOrderings(column),
  );
}

class $FoldersAnnotationComposer extends Composer<_$JournalDatabase, Folders> {
  $FoldersAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumnWithTypeConverter<int, String> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedHlc => $composableBuilder(
    column: $table.updatedHlc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get deletedHlc => $composableBuilder(
    column: $table.deletedHlc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mergedInto => $composableBuilder(
    column: $table.mergedInto,
    builder: (column) => column,
  );
}

class $FoldersTableManager
    extends
        RootTableManager<
          _$JournalDatabase,
          Folders,
          FolderRow,
          $FoldersFilterComposer,
          $FoldersOrderingComposer,
          $FoldersAnnotationComposer,
          $FoldersCreateCompanionBuilder,
          $FoldersUpdateCompanionBuilder,
          (FolderRow, BaseReferences<_$JournalDatabase, Folders, FolderRow>),
          FolderRow,
          PrefetchHooks Function()
        > {
  $FoldersTableManager(_$JournalDatabase db, Folders table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $FoldersFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $FoldersOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $FoldersAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> color = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> updatedHlc = const Value.absent(),
                Value<String?> deletedHlc = const Value.absent(),
                Value<String?> mergedInto = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FoldersCompanion(
                id: id,
                name: name,
                color: color,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedHlc: updatedHlc,
                deletedHlc: deletedHlc,
                mergedInto: mergedInto,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required int color,
                required int sortOrder,
                required DateTime createdAt,
                required String updatedHlc,
                Value<String?> deletedHlc = const Value.absent(),
                Value<String?> mergedInto = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FoldersCompanion.insert(
                id: id,
                name: name,
                color: color,
                sortOrder: sortOrder,
                createdAt: createdAt,
                updatedHlc: updatedHlc,
                deletedHlc: deletedHlc,
                mergedInto: mergedInto,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Folders, FolderRow>(table),
                  BaseReferences<_$JournalDatabase, Folders, FolderRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $FoldersProcessedTableManager =
    ProcessedTableManager<
      _$JournalDatabase,
      Folders,
      FolderRow,
      $FoldersFilterComposer,
      $FoldersOrderingComposer,
      $FoldersAnnotationComposer,
      $FoldersCreateCompanionBuilder,
      $FoldersUpdateCompanionBuilder,
      (FolderRow, BaseReferences<_$JournalDatabase, Folders, FolderRow>),
      FolderRow,
      PrefetchHooks Function()
    >;
typedef $TagsCreateCompanionBuilder = TagsCompanion Function({
  required String id,
  required String name,
  required String nameKey,
  required DateTime createdAt,
  required String updatedHlc,
  Value<String?> deletedHlc,
  Value<String?> mergedInto,
  Value<int> rowid,
});
typedef $TagsUpdateCompanionBuilder = TagsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> nameKey,
  Value<DateTime> createdAt,
  Value<String> updatedHlc,
  Value<String?> deletedHlc,
  Value<String?> mergedInto,
  Value<int> rowid,
});

class $TagsFilterComposer extends Composer<_$JournalDatabase, Tags> {
  $TagsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get createdAt =>
      $composableBuilder(
        column: $table.createdAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get updatedHlc => $composableBuilder(
    column: $table.updatedHlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedHlc => $composableBuilder(
    column: $table.deletedHlc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mergedInto => $composableBuilder(
    column: $table.mergedInto,
    builder: (column) => ColumnFilters(column),
  );
}

class $TagsOrderingComposer extends Composer<_$JournalDatabase, Tags> {
  $TagsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedHlc => $composableBuilder(
    column: $table.updatedHlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedHlc => $composableBuilder(
    column: $table.deletedHlc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mergedInto => $composableBuilder(
    column: $table.mergedInto,
    builder: (column) => ColumnOrderings(column),
  );
}

class $TagsAnnotationComposer extends Composer<_$JournalDatabase, Tags> {
  $TagsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameKey =>
      $composableBuilder(column: $table.nameKey, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedHlc => $composableBuilder(
    column: $table.updatedHlc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get deletedHlc => $composableBuilder(
    column: $table.deletedHlc,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mergedInto => $composableBuilder(
    column: $table.mergedInto,
    builder: (column) => column,
  );
}

class $TagsTableManager
    extends
        RootTableManager<
          _$JournalDatabase,
          Tags,
          TagRow,
          $TagsFilterComposer,
          $TagsOrderingComposer,
          $TagsAnnotationComposer,
          $TagsCreateCompanionBuilder,
          $TagsUpdateCompanionBuilder,
          (TagRow, BaseReferences<_$JournalDatabase, Tags, TagRow>),
          TagRow,
          PrefetchHooks Function()
        > {
  $TagsTableManager(_$JournalDatabase db, Tags table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TagsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TagsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TagsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nameKey = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> updatedHlc = const Value.absent(),
                Value<String?> deletedHlc = const Value.absent(),
                Value<String?> mergedInto = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TagsCompanion(
                id: id,
                name: name,
                nameKey: nameKey,
                createdAt: createdAt,
                updatedHlc: updatedHlc,
                deletedHlc: deletedHlc,
                mergedInto: mergedInto,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String nameKey,
                required DateTime createdAt,
                required String updatedHlc,
                Value<String?> deletedHlc = const Value.absent(),
                Value<String?> mergedInto = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TagsCompanion.insert(
                id: id,
                name: name,
                nameKey: nameKey,
                createdAt: createdAt,
                updatedHlc: updatedHlc,
                deletedHlc: deletedHlc,
                mergedInto: mergedInto,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Tags, TagRow>(table),
                  BaseReferences<_$JournalDatabase, Tags, TagRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $TagsProcessedTableManager =
    ProcessedTableManager<
      _$JournalDatabase,
      Tags,
      TagRow,
      $TagsFilterComposer,
      $TagsOrderingComposer,
      $TagsAnnotationComposer,
      $TagsCreateCompanionBuilder,
      $TagsUpdateCompanionBuilder,
      (TagRow, BaseReferences<_$JournalDatabase, Tags, TagRow>),
      TagRow,
      PrefetchHooks Function()
    >;
typedef $EntryTagsCreateCompanionBuilder = EntryTagsCompanion Function({
  required String entryId,
  required String tagId,
});
typedef $EntryTagsUpdateCompanionBuilder = EntryTagsCompanion Function({
  Value<String> entryId,
  Value<String> tagId,
});

class $EntryTagsFilterComposer extends Composer<_$JournalDatabase, EntryTags> {
  $EntryTagsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get entryId => $composableBuilder(
    column: $table.entryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tagId => $composableBuilder(
    column: $table.tagId,
    builder: (column) => ColumnFilters(column),
  );
}

class $EntryTagsOrderingComposer
    extends Composer<_$JournalDatabase, EntryTags> {
  $EntryTagsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get entryId => $composableBuilder(
    column: $table.entryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagId => $composableBuilder(
    column: $table.tagId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $EntryTagsAnnotationComposer
    extends Composer<_$JournalDatabase, EntryTags> {
  $EntryTagsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get entryId =>
      $composableBuilder(column: $table.entryId, builder: (column) => column);

  GeneratedColumn<String> get tagId =>
      $composableBuilder(column: $table.tagId, builder: (column) => column);
}

class $EntryTagsTableManager
    extends
        RootTableManager<
          _$JournalDatabase,
          EntryTags,
          EntryTagRow,
          $EntryTagsFilterComposer,
          $EntryTagsOrderingComposer,
          $EntryTagsAnnotationComposer,
          $EntryTagsCreateCompanionBuilder,
          $EntryTagsUpdateCompanionBuilder,
          (
            EntryTagRow,
            BaseReferences<_$JournalDatabase, EntryTags, EntryTagRow>,
          ),
          EntryTagRow,
          PrefetchHooks Function()
        > {
  $EntryTagsTableManager(_$JournalDatabase db, EntryTags table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $EntryTagsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $EntryTagsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $EntryTagsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> entryId = const Value.absent(),
            Value<String> tagId = const Value.absent(),
          }) => EntryTagsCompanion(entryId: entryId, tagId: tagId),
          createCompanionCallback: ({
            required String entryId,
            required String tagId,
          }) => EntryTagsCompanion.insert(entryId: entryId, tagId: tagId),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<EntryTags, EntryTagRow>(table),
                  BaseReferences<_$JournalDatabase, EntryTags, EntryTagRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $EntryTagsProcessedTableManager =
    ProcessedTableManager<
      _$JournalDatabase,
      EntryTags,
      EntryTagRow,
      $EntryTagsFilterComposer,
      $EntryTagsOrderingComposer,
      $EntryTagsAnnotationComposer,
      $EntryTagsCreateCompanionBuilder,
      $EntryTagsUpdateCompanionBuilder,
      (EntryTagRow, BaseReferences<_$JournalDatabase, EntryTags, EntryTagRow>),
      EntryTagRow,
      PrefetchHooks Function()
    >;
typedef $EntriesFtsCreateCompanionBuilder = EntriesFtsCompanion Function({
  required String title,
  required String bodyText,
  Value<int> rowid,
});
typedef $EntriesFtsUpdateCompanionBuilder = EntriesFtsCompanion Function({
  Value<String> title,
  Value<String> bodyText,
  Value<int> rowid,
});

class $EntriesFtsFilterComposer
    extends Composer<_$JournalDatabase, EntriesFts> {
  $EntriesFtsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bodyText => $composableBuilder(
    column: $table.bodyText,
    builder: (column) => ColumnFilters(column),
  );
}

class $EntriesFtsOrderingComposer
    extends Composer<_$JournalDatabase, EntriesFts> {
  $EntriesFtsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bodyText => $composableBuilder(
    column: $table.bodyText,
    builder: (column) => ColumnOrderings(column),
  );
}

class $EntriesFtsAnnotationComposer
    extends Composer<_$JournalDatabase, EntriesFts> {
  $EntriesFtsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get bodyText =>
      $composableBuilder(column: $table.bodyText, builder: (column) => column);
}

class $EntriesFtsTableManager
    extends
        RootTableManager<
          _$JournalDatabase,
          EntriesFts,
          EntriesFt,
          $EntriesFtsFilterComposer,
          $EntriesFtsOrderingComposer,
          $EntriesFtsAnnotationComposer,
          $EntriesFtsCreateCompanionBuilder,
          $EntriesFtsUpdateCompanionBuilder,
          (EntriesFt, BaseReferences<_$JournalDatabase, EntriesFts, EntriesFt>),
          EntriesFt,
          PrefetchHooks Function()
        > {
  $EntriesFtsTableManager(_$JournalDatabase db, EntriesFts table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $EntriesFtsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $EntriesFtsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $EntriesFtsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> title = const Value.absent(),
                Value<String> bodyText = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EntriesFtsCompanion(
                title: title,
                bodyText: bodyText,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String title,
                required String bodyText,
                Value<int> rowid = const Value.absent(),
              }) => EntriesFtsCompanion.insert(
                title: title,
                bodyText: bodyText,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<EntriesFts, EntriesFt>(table),
                  BaseReferences<_$JournalDatabase, EntriesFts, EntriesFt>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $EntriesFtsProcessedTableManager =
    ProcessedTableManager<
      _$JournalDatabase,
      EntriesFts,
      EntriesFt,
      $EntriesFtsFilterComposer,
      $EntriesFtsOrderingComposer,
      $EntriesFtsAnnotationComposer,
      $EntriesFtsCreateCompanionBuilder,
      $EntriesFtsUpdateCompanionBuilder,
      (EntriesFt, BaseReferences<_$JournalDatabase, EntriesFts, EntriesFt>),
      EntriesFt,
      PrefetchHooks Function()
    >;
typedef $SyncCursorCreateCompanionBuilder = SyncCursorCompanion Function({
  required String deviceId,
  required int lastSeqApplied,
  Value<int> rowid,
});
typedef $SyncCursorUpdateCompanionBuilder = SyncCursorCompanion Function({
  Value<String> deviceId,
  Value<int> lastSeqApplied,
  Value<int> rowid,
});

class $SyncCursorFilterComposer
    extends Composer<_$JournalDatabase, SyncCursor> {
  $SyncCursorFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSeqApplied => $composableBuilder(
    column: $table.lastSeqApplied,
    builder: (column) => ColumnFilters(column),
  );
}

class $SyncCursorOrderingComposer
    extends Composer<_$JournalDatabase, SyncCursor> {
  $SyncCursorOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSeqApplied => $composableBuilder(
    column: $table.lastSeqApplied,
    builder: (column) => ColumnOrderings(column),
  );
}

class $SyncCursorAnnotationComposer
    extends Composer<_$JournalDatabase, SyncCursor> {
  $SyncCursorAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => column);

  GeneratedColumn<int> get lastSeqApplied => $composableBuilder(
    column: $table.lastSeqApplied,
    builder: (column) => column,
  );
}

class $SyncCursorTableManager
    extends
        RootTableManager<
          _$JournalDatabase,
          SyncCursor,
          SyncCursorRow,
          $SyncCursorFilterComposer,
          $SyncCursorOrderingComposer,
          $SyncCursorAnnotationComposer,
          $SyncCursorCreateCompanionBuilder,
          $SyncCursorUpdateCompanionBuilder,
          (
            SyncCursorRow,
            BaseReferences<_$JournalDatabase, SyncCursor, SyncCursorRow>,
          ),
          SyncCursorRow,
          PrefetchHooks Function()
        > {
  $SyncCursorTableManager(_$JournalDatabase db, SyncCursor table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $SyncCursorFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $SyncCursorOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $SyncCursorAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> deviceId = const Value.absent(),
                Value<int> lastSeqApplied = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncCursorCompanion(
                deviceId: deviceId,
                lastSeqApplied: lastSeqApplied,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String deviceId,
                required int lastSeqApplied,
                Value<int> rowid = const Value.absent(),
              }) => SyncCursorCompanion.insert(
                deviceId: deviceId,
                lastSeqApplied: lastSeqApplied,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<SyncCursor, SyncCursorRow>(table),
                  BaseReferences<_$JournalDatabase, SyncCursor, SyncCursorRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $SyncCursorProcessedTableManager =
    ProcessedTableManager<
      _$JournalDatabase,
      SyncCursor,
      SyncCursorRow,
      $SyncCursorFilterComposer,
      $SyncCursorOrderingComposer,
      $SyncCursorAnnotationComposer,
      $SyncCursorCreateCompanionBuilder,
      $SyncCursorUpdateCompanionBuilder,
      (
        SyncCursorRow,
        BaseReferences<_$JournalDatabase, SyncCursor, SyncCursorRow>,
      ),
      SyncCursorRow,
      PrefetchHooks Function()
    >;
typedef $OutboxCreateCompanionBuilder = OutboxCompanion Function({
  Value<int> seq,
  required String recordType,
  required String recordId,
  required String payload,
  required DateTime writtenAt,
});
typedef $OutboxUpdateCompanionBuilder = OutboxCompanion Function({
  Value<int> seq,
  Value<String> recordType,
  Value<String> recordId,
  Value<String> payload,
  Value<DateTime> writtenAt,
});

class $OutboxFilterComposer extends Composer<_$JournalDatabase, Outbox> {
  $OutboxFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordType => $composableBuilder(
    column: $table.recordType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordId => $composableBuilder(
    column: $table.recordId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get writtenAt =>
      $composableBuilder(
        column: $table.writtenAt,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $OutboxOrderingComposer extends Composer<_$JournalDatabase, Outbox> {
  $OutboxOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordType => $composableBuilder(
    column: $table.recordType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordId => $composableBuilder(
    column: $table.recordId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get writtenAt => $composableBuilder(
    column: $table.writtenAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $OutboxAnnotationComposer extends Composer<_$JournalDatabase, Outbox> {
  $OutboxAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<String> get recordType => $composableBuilder(
    column: $table.recordType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recordId =>
      $composableBuilder(column: $table.recordId, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get writtenAt =>
      $composableBuilder(column: $table.writtenAt, builder: (column) => column);
}

class $OutboxTableManager
    extends
        RootTableManager<
          _$JournalDatabase,
          Outbox,
          OutboxRow,
          $OutboxFilterComposer,
          $OutboxOrderingComposer,
          $OutboxAnnotationComposer,
          $OutboxCreateCompanionBuilder,
          $OutboxUpdateCompanionBuilder,
          (OutboxRow, BaseReferences<_$JournalDatabase, Outbox, OutboxRow>),
          OutboxRow,
          PrefetchHooks Function()
        > {
  $OutboxTableManager(_$JournalDatabase db, Outbox table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $OutboxFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $OutboxOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $OutboxAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> seq = const Value.absent(),
                Value<String> recordType = const Value.absent(),
                Value<String> recordId = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> writtenAt = const Value.absent(),
              }) => OutboxCompanion(
                seq: seq,
                recordType: recordType,
                recordId: recordId,
                payload: payload,
                writtenAt: writtenAt,
              ),
          createCompanionCallback:
              ({
                Value<int> seq = const Value.absent(),
                required String recordType,
                required String recordId,
                required String payload,
                required DateTime writtenAt,
              }) => OutboxCompanion.insert(
                seq: seq,
                recordType: recordType,
                recordId: recordId,
                payload: payload,
                writtenAt: writtenAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Outbox, OutboxRow>(table),
                  BaseReferences<_$JournalDatabase, Outbox, OutboxRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $OutboxProcessedTableManager =
    ProcessedTableManager<
      _$JournalDatabase,
      Outbox,
      OutboxRow,
      $OutboxFilterComposer,
      $OutboxOrderingComposer,
      $OutboxAnnotationComposer,
      $OutboxCreateCompanionBuilder,
      $OutboxUpdateCompanionBuilder,
      (OutboxRow, BaseReferences<_$JournalDatabase, Outbox, OutboxRow>),
      OutboxRow,
      PrefetchHooks Function()
    >;
typedef $UploadsCreateCompanionBuilder = UploadsCompanion Function({
  Value<int> seq,
  required Uint8List file,
});
typedef $UploadsUpdateCompanionBuilder = UploadsCompanion Function({
  Value<int> seq,
  Value<Uint8List> file,
});

class $UploadsFilterComposer extends Composer<_$JournalDatabase, Uploads> {
  $UploadsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get file => $composableBuilder(
    column: $table.file,
    builder: (column) => ColumnFilters(column),
  );
}

class $UploadsOrderingComposer extends Composer<_$JournalDatabase, Uploads> {
  $UploadsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get file => $composableBuilder(
    column: $table.file,
    builder: (column) => ColumnOrderings(column),
  );
}

class $UploadsAnnotationComposer extends Composer<_$JournalDatabase, Uploads> {
  $UploadsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<Uint8List> get file =>
      $composableBuilder(column: $table.file, builder: (column) => column);
}

class $UploadsTableManager
    extends
        RootTableManager<
          _$JournalDatabase,
          Uploads,
          UploadRow,
          $UploadsFilterComposer,
          $UploadsOrderingComposer,
          $UploadsAnnotationComposer,
          $UploadsCreateCompanionBuilder,
          $UploadsUpdateCompanionBuilder,
          (UploadRow, BaseReferences<_$JournalDatabase, Uploads, UploadRow>),
          UploadRow,
          PrefetchHooks Function()
        > {
  $UploadsTableManager(_$JournalDatabase db, Uploads table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $UploadsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $UploadsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $UploadsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> seq = const Value.absent(),
            Value<Uint8List> file = const Value.absent(),
          }) => UploadsCompanion(seq: seq, file: file),
          createCompanionCallback: ({
            Value<int> seq = const Value.absent(),
            required Uint8List file,
          }) => UploadsCompanion.insert(seq: seq, file: file),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Uploads, UploadRow>(table),
                  BaseReferences<_$JournalDatabase, Uploads, UploadRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $UploadsProcessedTableManager =
    ProcessedTableManager<
      _$JournalDatabase,
      Uploads,
      UploadRow,
      $UploadsFilterComposer,
      $UploadsOrderingComposer,
      $UploadsAnnotationComposer,
      $UploadsCreateCompanionBuilder,
      $UploadsUpdateCompanionBuilder,
      (UploadRow, BaseReferences<_$JournalDatabase, Uploads, UploadRow>),
      UploadRow,
      PrefetchHooks Function()
    >;
typedef $$MetaTableCreateCompanionBuilder = MetaCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$MetaTableUpdateCompanionBuilder = MetaCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$MetaTableFilterComposer
    extends Composer<_$JournalDatabase, $MetaTable> {
  $$MetaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MetaTableOrderingComposer
    extends Composer<_$JournalDatabase, $MetaTable> {
  $$MetaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MetaTableAnnotationComposer
    extends Composer<_$JournalDatabase, $MetaTable> {
  $$MetaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$MetaTableTableManager
    extends
        RootTableManager<
          _$JournalDatabase,
          $MetaTable,
          MetaRow,
          $$MetaTableFilterComposer,
          $$MetaTableOrderingComposer,
          $$MetaTableAnnotationComposer,
          $$MetaTableCreateCompanionBuilder,
          $$MetaTableUpdateCompanionBuilder,
          (MetaRow, BaseReferences<_$JournalDatabase, $MetaTable, MetaRow>),
          MetaRow,
          PrefetchHooks Function()
        > {
  $$MetaTableTableManager(_$JournalDatabase db, $MetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => MetaCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => MetaCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MetaTable, MetaRow>(table),
                  BaseReferences<_$JournalDatabase, $MetaTable, MetaRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MetaTableProcessedTableManager =
    ProcessedTableManager<
      _$JournalDatabase,
      $MetaTable,
      MetaRow,
      $$MetaTableFilterComposer,
      $$MetaTableOrderingComposer,
      $$MetaTableAnnotationComposer,
      $$MetaTableCreateCompanionBuilder,
      $$MetaTableUpdateCompanionBuilder,
      (MetaRow, BaseReferences<_$JournalDatabase, $MetaTable, MetaRow>),
      MetaRow,
      PrefetchHooks Function()
    >;

class $JournalDatabaseManager {
  final _$JournalDatabase _db;
  $JournalDatabaseManager(this._db);
  $EntriesTableManager get entries => $EntriesTableManager(_db, _db.entries);
  $FoldersTableManager get folders => $FoldersTableManager(_db, _db.folders);
  $TagsTableManager get tags => $TagsTableManager(_db, _db.tags);
  $EntryTagsTableManager get entryTags =>
      $EntryTagsTableManager(_db, _db.entryTags);
  $EntriesFtsTableManager get entriesFts =>
      $EntriesFtsTableManager(_db, _db.entriesFts);
  $SyncCursorTableManager get syncCursor =>
      $SyncCursorTableManager(_db, _db.syncCursor);
  $OutboxTableManager get outbox => $OutboxTableManager(_db, _db.outbox);
  $UploadsTableManager get uploads => $UploadsTableManager(_db, _db.uploads);
  $$MetaTableTableManager get meta => $$MetaTableTableManager(_db, _db.meta);
}

class EntryListItem {
  final String id;
  final EntryKind kind;
  final Day entryDate;
  final ClockTime? entryTime;
  final String title;
  final String excerpt;
  final Mood? mood;
  final String? folderName;
  final int? folderColor;
  final List<String> tagNames;
  final EntrySource source;
  final int monthSize;
  final int total;
  EntryListItem({
    required this.id,
    required this.kind,
    required this.entryDate,
    this.entryTime,
    required this.title,
    required this.excerpt,
    this.mood,
    this.folderName,
    this.folderColor,
    required this.tagNames,
    required this.source,
    required this.monthSize,
    required this.total,
  });
}

class DayWithCount {
  final Day entryDate;
  final int entryCount;
  DayWithCount({required this.entryDate, required this.entryCount});
}

class FolderWithCount {
  final FolderRow folder;
  final int entryCount;
  FolderWithCount({required this.folder, required this.entryCount});
}

class TagWithCount {
  final TagRow tag;
  final int entryCount;
  TagWithCount({required this.tag, required this.entryCount});
}
