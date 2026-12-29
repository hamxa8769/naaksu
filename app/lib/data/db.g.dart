// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'db.dart';

// ignore_for_file: type=lint
class $ContactsTable extends Contacts with TableInfo<$ContactsTable, Contact> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ContactsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _phoneMeta = const VerificationMeta('phone');
  @override
  late final GeneratedColumn<String> phone = GeneratedColumn<String>(
    'phone',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _lastSeenMeta = const VerificationMeta(
    'lastSeen',
  );
  @override
  late final GeneratedColumn<int> lastSeen = GeneratedColumn<int>(
    'last_seen',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _aboutMeta = const VerificationMeta('about');
  @override
  late final GeneratedColumn<String> about = GeneratedColumn<String>(
    'about',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _photoMeta = const VerificationMeta('photo');
  @override
  late final GeneratedColumn<String> photo = GeneratedColumn<String>(
    'photo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    phone,
    name,
    lastSeen,
    about,
    photo,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'contacts';
  @override
  VerificationContext validateIntegrity(
    Insertable<Contact> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('phone')) {
      context.handle(
        _phoneMeta,
        phone.isAcceptableOrUnknown(data['phone']!, _phoneMeta),
      );
    } else if (isInserting) {
      context.missing(_phoneMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    }
    if (data.containsKey('last_seen')) {
      context.handle(
        _lastSeenMeta,
        lastSeen.isAcceptableOrUnknown(data['last_seen']!, _lastSeenMeta),
      );
    }
    if (data.containsKey('about')) {
      context.handle(
        _aboutMeta,
        about.isAcceptableOrUnknown(data['about']!, _aboutMeta),
      );
    }
    if (data.containsKey('photo')) {
      context.handle(
        _photoMeta,
        photo.isAcceptableOrUnknown(data['photo']!, _photoMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Contact map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Contact(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      phone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}phone'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      lastSeen: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_seen'],
      )!,
      about: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}about'],
      )!,
      photo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo'],
      )!,
    );
  }

  @override
  $ContactsTable createAlias(String alias) {
    return $ContactsTable(attachedDatabase, alias);
  }
}

class Contact extends DataClass implements Insertable<Contact> {
  final String id;
  final String phone;
  final String name;
  final int lastSeen;
  final String about;
  final String photo;
  const Contact({
    required this.id,
    required this.phone,
    required this.name,
    required this.lastSeen,
    required this.about,
    required this.photo,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['phone'] = Variable<String>(phone);
    map['name'] = Variable<String>(name);
    map['last_seen'] = Variable<int>(lastSeen);
    map['about'] = Variable<String>(about);
    map['photo'] = Variable<String>(photo);
    return map;
  }

  ContactsCompanion toCompanion(bool nullToAbsent) {
    return ContactsCompanion(
      id: Value(id),
      phone: Value(phone),
      name: Value(name),
      lastSeen: Value(lastSeen),
      about: Value(about),
      photo: Value(photo),
    );
  }

  factory Contact.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Contact(
      id: serializer.fromJson<String>(json['id']),
      phone: serializer.fromJson<String>(json['phone']),
      name: serializer.fromJson<String>(json['name']),
      lastSeen: serializer.fromJson<int>(json['lastSeen']),
      about: serializer.fromJson<String>(json['about']),
      photo: serializer.fromJson<String>(json['photo']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'phone': serializer.toJson<String>(phone),
      'name': serializer.toJson<String>(name),
      'lastSeen': serializer.toJson<int>(lastSeen),
      'about': serializer.toJson<String>(about),
      'photo': serializer.toJson<String>(photo),
    };
  }

  Contact copyWith({
    String? id,
    String? phone,
    String? name,
    int? lastSeen,
    String? about,
    String? photo,
  }) => Contact(
    id: id ?? this.id,
    phone: phone ?? this.phone,
    name: name ?? this.name,
    lastSeen: lastSeen ?? this.lastSeen,
    about: about ?? this.about,
    photo: photo ?? this.photo,
  );
  Contact copyWithCompanion(ContactsCompanion data) {
    return Contact(
      id: data.id.present ? data.id.value : this.id,
      phone: data.phone.present ? data.phone.value : this.phone,
      name: data.name.present ? data.name.value : this.name,
      lastSeen: data.lastSeen.present ? data.lastSeen.value : this.lastSeen,
      about: data.about.present ? data.about.value : this.about,
      photo: data.photo.present ? data.photo.value : this.photo,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Contact(')
          ..write('id: $id, ')
          ..write('phone: $phone, ')
          ..write('name: $name, ')
          ..write('lastSeen: $lastSeen, ')
          ..write('about: $about, ')
          ..write('photo: $photo')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, phone, name, lastSeen, about, photo);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Contact &&
          other.id == this.id &&
          other.phone == this.phone &&
          other.name == this.name &&
          other.lastSeen == this.lastSeen &&
          other.about == this.about &&
          other.photo == this.photo);
}

class ContactsCompanion extends UpdateCompanion<Contact> {
  final Value<String> id;
  final Value<String> phone;
  final Value<String> name;
  final Value<int> lastSeen;
  final Value<String> about;
  final Value<String> photo;
  final Value<int> rowid;
  const ContactsCompanion({
    this.id = const Value.absent(),
    this.phone = const Value.absent(),
    this.name = const Value.absent(),
    this.lastSeen = const Value.absent(),
    this.about = const Value.absent(),
    this.photo = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ContactsCompanion.insert({
    required String id,
    required String phone,
    this.name = const Value.absent(),
    this.lastSeen = const Value.absent(),
    this.about = const Value.absent(),
    this.photo = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       phone = Value(phone);
  static Insertable<Contact> custom({
    Expression<String>? id,
    Expression<String>? phone,
    Expression<String>? name,
    Expression<int>? lastSeen,
    Expression<String>? about,
    Expression<String>? photo,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (phone != null) 'phone': phone,
      if (name != null) 'name': name,
      if (lastSeen != null) 'last_seen': lastSeen,
      if (about != null) 'about': about,
      if (photo != null) 'photo': photo,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ContactsCompanion copyWith({
    Value<String>? id,
    Value<String>? phone,
    Value<String>? name,
    Value<int>? lastSeen,
    Value<String>? about,
    Value<String>? photo,
    Value<int>? rowid,
  }) {
    return ContactsCompanion(
      id: id ?? this.id,
      phone: phone ?? this.phone,
      name: name ?? this.name,
      lastSeen: lastSeen ?? this.lastSeen,
      about: about ?? this.about,
      photo: photo ?? this.photo,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (phone.present) {
      map['phone'] = Variable<String>(phone.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (lastSeen.present) {
      map['last_seen'] = Variable<int>(lastSeen.value);
    }
    if (about.present) {
      map['about'] = Variable<String>(about.value);
    }
    if (photo.present) {
      map['photo'] = Variable<String>(photo.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ContactsCompanion(')
          ..write('id: $id, ')
          ..write('phone: $phone, ')
          ..write('name: $name, ')
          ..write('lastSeen: $lastSeen, ')
          ..write('about: $about, ')
          ..write('photo: $photo, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChatsTable extends Chats with TableInfo<$ChatsTable, Chat> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChatsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _peerIdMeta = const VerificationMeta('peerId');
  @override
  late final GeneratedColumn<String> peerId = GeneratedColumn<String>(
    'peer_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastTextMeta = const VerificationMeta(
    'lastText',
  );
  @override
  late final GeneratedColumn<String> lastText = GeneratedColumn<String>(
    'last_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _lastFromMeMeta = const VerificationMeta(
    'lastFromMe',
  );
  @override
  late final GeneratedColumn<bool> lastFromMe = GeneratedColumn<bool>(
    'last_from_me',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("last_from_me" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _lastMessageIdMeta = const VerificationMeta(
    'lastMessageId',
  );
  @override
  late final GeneratedColumn<String> lastMessageId = GeneratedColumn<String>(
    'last_message_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastTsMeta = const VerificationMeta('lastTs');
  @override
  late final GeneratedColumn<int> lastTs = GeneratedColumn<int>(
    'last_ts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _unreadMeta = const VerificationMeta('unread');
  @override
  late final GeneratedColumn<int> unread = GeneratedColumn<int>(
    'unread',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _pinnedMeta = const VerificationMeta('pinned');
  @override
  late final GeneratedColumn<bool> pinned = GeneratedColumn<bool>(
    'pinned',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("pinned" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _isGroupMeta = const VerificationMeta(
    'isGroup',
  );
  @override
  late final GeneratedColumn<bool> isGroup = GeneratedColumn<bool>(
    'is_group',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_group" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _pinnedMessageMeta = const VerificationMeta(
    'pinnedMessage',
  );
  @override
  late final GeneratedColumn<String> pinnedMessage = GeneratedColumn<String>(
    'pinned_message',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pinnedUntilMeta = const VerificationMeta(
    'pinnedUntil',
  );
  @override
  late final GeneratedColumn<int> pinnedUntil = GeneratedColumn<int>(
    'pinned_until',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _archivedMeta = const VerificationMeta(
    'archived',
  );
  @override
  late final GeneratedColumn<bool> archived = GeneratedColumn<bool>(
    'archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _mutedUntilMeta = const VerificationMeta(
    'mutedUntil',
  );
  @override
  late final GeneratedColumn<int> mutedUntil = GeneratedColumn<int>(
    'muted_until',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _favoriteMeta = const VerificationMeta(
    'favorite',
  );
  @override
  late final GeneratedColumn<bool> favorite = GeneratedColumn<bool>(
    'favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("favorite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _markedUnreadMeta = const VerificationMeta(
    'markedUnread',
  );
  @override
  late final GeneratedColumn<bool> markedUnread = GeneratedColumn<bool>(
    'marked_unread',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("marked_unread" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _timerMeta = const VerificationMeta('timer');
  @override
  late final GeneratedColumn<int> timer = GeneratedColumn<int>(
    'timer',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _wallpaperMeta = const VerificationMeta(
    'wallpaper',
  );
  @override
  late final GeneratedColumn<String> wallpaper = GeneratedColumn<String>(
    'wallpaper',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _lockedMeta = const VerificationMeta('locked');
  @override
  late final GeneratedColumn<bool> locked = GeneratedColumn<bool>(
    'locked',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("locked" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _liveKeyMeta = const VerificationMeta(
    'liveKey',
  );
  @override
  late final GeneratedColumn<String> liveKey = GeneratedColumn<String>(
    'live_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _peerLiveKeyMeta = const VerificationMeta(
    'peerLiveKey',
  );
  @override
  late final GeneratedColumn<String> peerLiveKey = GeneratedColumn<String>(
    'peer_live_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _readReceiptsMeta = const VerificationMeta(
    'readReceipts',
  );
  @override
  late final GeneratedColumn<int> readReceipts = GeneratedColumn<int>(
    'read_receipts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _deliveryReceiptsMeta = const VerificationMeta(
    'deliveryReceipts',
  );
  @override
  late final GeneratedColumn<int> deliveryReceipts = GeneratedColumn<int>(
    'delivery_receipts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastSeenRuleMeta = const VerificationMeta(
    'lastSeenRule',
  );
  @override
  late final GeneratedColumn<int> lastSeenRule = GeneratedColumn<int>(
    'last_seen_rule',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _keepMineMeta = const VerificationMeta(
    'keepMine',
  );
  @override
  late final GeneratedColumn<bool> keepMine = GeneratedColumn<bool>(
    'keep_mine',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("keep_mine" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _keepTheirsMeta = const VerificationMeta(
    'keepTheirs',
  );
  @override
  late final GeneratedColumn<bool> keepTheirs = GeneratedColumn<bool>(
    'keep_theirs',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("keep_theirs" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _guardedMeta = const VerificationMeta(
    'guarded',
  );
  @override
  late final GeneratedColumn<bool> guarded = GeneratedColumn<bool>(
    'guarded',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("guarded" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    peerId,
    lastText,
    lastFromMe,
    lastMessageId,
    lastTs,
    unread,
    pinned,
    isGroup,
    pinnedMessage,
    pinnedUntil,
    archived,
    mutedUntil,
    favorite,
    markedUnread,
    timer,
    wallpaper,
    locked,
    liveKey,
    peerLiveKey,
    readReceipts,
    deliveryReceipts,
    lastSeenRule,
    keepMine,
    keepTheirs,
    guarded,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chats';
  @override
  VerificationContext validateIntegrity(
    Insertable<Chat> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('peer_id')) {
      context.handle(
        _peerIdMeta,
        peerId.isAcceptableOrUnknown(data['peer_id']!, _peerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_peerIdMeta);
    }
    if (data.containsKey('last_text')) {
      context.handle(
        _lastTextMeta,
        lastText.isAcceptableOrUnknown(data['last_text']!, _lastTextMeta),
      );
    }
    if (data.containsKey('last_from_me')) {
      context.handle(
        _lastFromMeMeta,
        lastFromMe.isAcceptableOrUnknown(
          data['last_from_me']!,
          _lastFromMeMeta,
        ),
      );
    }
    if (data.containsKey('last_message_id')) {
      context.handle(
        _lastMessageIdMeta,
        lastMessageId.isAcceptableOrUnknown(
          data['last_message_id']!,
          _lastMessageIdMeta,
        ),
      );
    }
    if (data.containsKey('last_ts')) {
      context.handle(
        _lastTsMeta,
        lastTs.isAcceptableOrUnknown(data['last_ts']!, _lastTsMeta),
      );
    }
    if (data.containsKey('unread')) {
      context.handle(
        _unreadMeta,
        unread.isAcceptableOrUnknown(data['unread']!, _unreadMeta),
      );
    }
    if (data.containsKey('pinned')) {
      context.handle(
        _pinnedMeta,
        pinned.isAcceptableOrUnknown(data['pinned']!, _pinnedMeta),
      );
    }
    if (data.containsKey('is_group')) {
      context.handle(
        _isGroupMeta,
        isGroup.isAcceptableOrUnknown(data['is_group']!, _isGroupMeta),
      );
    }
    if (data.containsKey('pinned_message')) {
      context.handle(
        _pinnedMessageMeta,
        pinnedMessage.isAcceptableOrUnknown(
          data['pinned_message']!,
          _pinnedMessageMeta,
        ),
      );
    }
    if (data.containsKey('pinned_until')) {
      context.handle(
        _pinnedUntilMeta,
        pinnedUntil.isAcceptableOrUnknown(
          data['pinned_until']!,
          _pinnedUntilMeta,
        ),
      );
    }
    if (data.containsKey('archived')) {
      context.handle(
        _archivedMeta,
        archived.isAcceptableOrUnknown(data['archived']!, _archivedMeta),
      );
    }
    if (data.containsKey('muted_until')) {
      context.handle(
        _mutedUntilMeta,
        mutedUntil.isAcceptableOrUnknown(data['muted_until']!, _mutedUntilMeta),
      );
    }
    if (data.containsKey('favorite')) {
      context.handle(
        _favoriteMeta,
        favorite.isAcceptableOrUnknown(data['favorite']!, _favoriteMeta),
      );
    }
    if (data.containsKey('marked_unread')) {
      context.handle(
        _markedUnreadMeta,
        markedUnread.isAcceptableOrUnknown(
          data['marked_unread']!,
          _markedUnreadMeta,
        ),
      );
    }
    if (data.containsKey('timer')) {
      context.handle(
        _timerMeta,
        timer.isAcceptableOrUnknown(data['timer']!, _timerMeta),
      );
    }
    if (data.containsKey('wallpaper')) {
      context.handle(
        _wallpaperMeta,
        wallpaper.isAcceptableOrUnknown(data['wallpaper']!, _wallpaperMeta),
      );
    }
    if (data.containsKey('locked')) {
      context.handle(
        _lockedMeta,
        locked.isAcceptableOrUnknown(data['locked']!, _lockedMeta),
      );
    }
    if (data.containsKey('live_key')) {
      context.handle(
        _liveKeyMeta,
        liveKey.isAcceptableOrUnknown(data['live_key']!, _liveKeyMeta),
      );
    }
    if (data.containsKey('peer_live_key')) {
      context.handle(
        _peerLiveKeyMeta,
        peerLiveKey.isAcceptableOrUnknown(
          data['peer_live_key']!,
          _peerLiveKeyMeta,
        ),
      );
    }
    if (data.containsKey('read_receipts')) {
      context.handle(
        _readReceiptsMeta,
        readReceipts.isAcceptableOrUnknown(
          data['read_receipts']!,
          _readReceiptsMeta,
        ),
      );
    }
    if (data.containsKey('delivery_receipts')) {
      context.handle(
        _deliveryReceiptsMeta,
        deliveryReceipts.isAcceptableOrUnknown(
          data['delivery_receipts']!,
          _deliveryReceiptsMeta,
        ),
      );
    }
    if (data.containsKey('last_seen_rule')) {
      context.handle(
        _lastSeenRuleMeta,
        lastSeenRule.isAcceptableOrUnknown(
          data['last_seen_rule']!,
          _lastSeenRuleMeta,
        ),
      );
    }
    if (data.containsKey('keep_mine')) {
      context.handle(
        _keepMineMeta,
        keepMine.isAcceptableOrUnknown(data['keep_mine']!, _keepMineMeta),
      );
    }
    if (data.containsKey('keep_theirs')) {
      context.handle(
        _keepTheirsMeta,
        keepTheirs.isAcceptableOrUnknown(data['keep_theirs']!, _keepTheirsMeta),
      );
    }
    if (data.containsKey('guarded')) {
      context.handle(
        _guardedMeta,
        guarded.isAcceptableOrUnknown(data['guarded']!, _guardedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {peerId};
  @override
  Chat map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Chat(
      peerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}peer_id'],
      )!,
      lastText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_text'],
      )!,
      lastFromMe: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}last_from_me'],
      )!,
      lastMessageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_message_id'],
      ),
      lastTs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_ts'],
      )!,
      unread: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unread'],
      )!,
      pinned: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}pinned'],
      )!,
      isGroup: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_group'],
      )!,
      pinnedMessage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pinned_message'],
      ),
      pinnedUntil: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}pinned_until'],
      )!,
      archived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}archived'],
      )!,
      mutedUntil: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}muted_until'],
      )!,
      favorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}favorite'],
      )!,
      markedUnread: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}marked_unread'],
      )!,
      timer: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}timer'],
      )!,
      wallpaper: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wallpaper'],
      )!,
      locked: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}locked'],
      )!,
      liveKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}live_key'],
      )!,
      peerLiveKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}peer_live_key'],
      )!,
      readReceipts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}read_receipts'],
      )!,
      deliveryReceipts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delivery_receipts'],
      )!,
      lastSeenRule: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_seen_rule'],
      )!,
      keepMine: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}keep_mine'],
      )!,
      keepTheirs: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}keep_theirs'],
      )!,
      guarded: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}guarded'],
      )!,
    );
  }

  @override
  $ChatsTable createAlias(String alias) {
    return $ChatsTable(attachedDatabase, alias);
  }
}

class Chat extends DataClass implements Insertable<Chat> {
  final String peerId;
  final String lastText;
  final bool lastFromMe;
  final String? lastMessageId;
  final int lastTs;
  final int unread;
  final bool pinned;
  final bool isGroup;
  final String? pinnedMessage;
  final int pinnedUntil;
  final bool archived;
  final int mutedUntil;
  final bool favorite;
  final bool markedUnread;
  final int timer;
  final String wallpaper;
  final bool locked;
  final String liveKey;
  final String peerLiveKey;
  final int readReceipts;
  final int deliveryReceipts;
  final int lastSeenRule;
  final bool keepMine;
  final bool keepTheirs;
  final bool guarded;
  const Chat({
    required this.peerId,
    required this.lastText,
    required this.lastFromMe,
    this.lastMessageId,
    required this.lastTs,
    required this.unread,
    required this.pinned,
    required this.isGroup,
    this.pinnedMessage,
    required this.pinnedUntil,
    required this.archived,
    required this.mutedUntil,
    required this.favorite,
    required this.markedUnread,
    required this.timer,
    required this.wallpaper,
    required this.locked,
    required this.liveKey,
    required this.peerLiveKey,
    required this.readReceipts,
    required this.deliveryReceipts,
    required this.lastSeenRule,
    required this.keepMine,
    required this.keepTheirs,
    required this.guarded,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['peer_id'] = Variable<String>(peerId);
    map['last_text'] = Variable<String>(lastText);
    map['last_from_me'] = Variable<bool>(lastFromMe);
    if (!nullToAbsent || lastMessageId != null) {
      map['last_message_id'] = Variable<String>(lastMessageId);
    }
    map['last_ts'] = Variable<int>(lastTs);
    map['unread'] = Variable<int>(unread);
    map['pinned'] = Variable<bool>(pinned);
    map['is_group'] = Variable<bool>(isGroup);
    if (!nullToAbsent || pinnedMessage != null) {
      map['pinned_message'] = Variable<String>(pinnedMessage);
    }
    map['pinned_until'] = Variable<int>(pinnedUntil);
    map['archived'] = Variable<bool>(archived);
    map['muted_until'] = Variable<int>(mutedUntil);
    map['favorite'] = Variable<bool>(favorite);
    map['marked_unread'] = Variable<bool>(markedUnread);
    map['timer'] = Variable<int>(timer);
    map['wallpaper'] = Variable<String>(wallpaper);
    map['locked'] = Variable<bool>(locked);
    map['live_key'] = Variable<String>(liveKey);
    map['peer_live_key'] = Variable<String>(peerLiveKey);
    map['read_receipts'] = Variable<int>(readReceipts);
    map['delivery_receipts'] = Variable<int>(deliveryReceipts);
    map['last_seen_rule'] = Variable<int>(lastSeenRule);
    map['keep_mine'] = Variable<bool>(keepMine);
    map['keep_theirs'] = Variable<bool>(keepTheirs);
    map['guarded'] = Variable<bool>(guarded);
    return map;
  }

  ChatsCompanion toCompanion(bool nullToAbsent) {
    return ChatsCompanion(
      peerId: Value(peerId),
      lastText: Value(lastText),
      lastFromMe: Value(lastFromMe),
      lastMessageId: lastMessageId == null && nullToAbsent
          ? const Value.absent()
          : Value(lastMessageId),
      lastTs: Value(lastTs),
      unread: Value(unread),
      pinned: Value(pinned),
      isGroup: Value(isGroup),
      pinnedMessage: pinnedMessage == null && nullToAbsent
          ? const Value.absent()
          : Value(pinnedMessage),
      pinnedUntil: Value(pinnedUntil),
      archived: Value(archived),
      mutedUntil: Value(mutedUntil),
      favorite: Value(favorite),
      markedUnread: Value(markedUnread),
      timer: Value(timer),
      wallpaper: Value(wallpaper),
      locked: Value(locked),
      liveKey: Value(liveKey),
      peerLiveKey: Value(peerLiveKey),
      readReceipts: Value(readReceipts),
      deliveryReceipts: Value(deliveryReceipts),
      lastSeenRule: Value(lastSeenRule),
      keepMine: Value(keepMine),
      keepTheirs: Value(keepTheirs),
      guarded: Value(guarded),
    );
  }

  factory Chat.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Chat(
      peerId: serializer.fromJson<String>(json['peerId']),
      lastText: serializer.fromJson<String>(json['lastText']),
      lastFromMe: serializer.fromJson<bool>(json['lastFromMe']),
      lastMessageId: serializer.fromJson<String?>(json['lastMessageId']),
      lastTs: serializer.fromJson<int>(json['lastTs']),
      unread: serializer.fromJson<int>(json['unread']),
      pinned: serializer.fromJson<bool>(json['pinned']),
      isGroup: serializer.fromJson<bool>(json['isGroup']),
      pinnedMessage: serializer.fromJson<String?>(json['pinnedMessage']),
      pinnedUntil: serializer.fromJson<int>(json['pinnedUntil']),
      archived: serializer.fromJson<bool>(json['archived']),
      mutedUntil: serializer.fromJson<int>(json['mutedUntil']),
      favorite: serializer.fromJson<bool>(json['favorite']),
      markedUnread: serializer.fromJson<bool>(json['markedUnread']),
      timer: serializer.fromJson<int>(json['timer']),
      wallpaper: serializer.fromJson<String>(json['wallpaper']),
      locked: serializer.fromJson<bool>(json['locked']),
      liveKey: serializer.fromJson<String>(json['liveKey']),
      peerLiveKey: serializer.fromJson<String>(json['peerLiveKey']),
      readReceipts: serializer.fromJson<int>(json['readReceipts']),
      deliveryReceipts: serializer.fromJson<int>(json['deliveryReceipts']),
      lastSeenRule: serializer.fromJson<int>(json['lastSeenRule']),
      keepMine: serializer.fromJson<bool>(json['keepMine']),
      keepTheirs: serializer.fromJson<bool>(json['keepTheirs']),
      guarded: serializer.fromJson<bool>(json['guarded']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'peerId': serializer.toJson<String>(peerId),
      'lastText': serializer.toJson<String>(lastText),
      'lastFromMe': serializer.toJson<bool>(lastFromMe),
      'lastMessageId': serializer.toJson<String?>(lastMessageId),
      'lastTs': serializer.toJson<int>(lastTs),
      'unread': serializer.toJson<int>(unread),
      'pinned': serializer.toJson<bool>(pinned),
      'isGroup': serializer.toJson<bool>(isGroup),
      'pinnedMessage': serializer.toJson<String?>(pinnedMessage),
      'pinnedUntil': serializer.toJson<int>(pinnedUntil),
      'archived': serializer.toJson<bool>(archived),
      'mutedUntil': serializer.toJson<int>(mutedUntil),
      'favorite': serializer.toJson<bool>(favorite),
      'markedUnread': serializer.toJson<bool>(markedUnread),
      'timer': serializer.toJson<int>(timer),
      'wallpaper': serializer.toJson<String>(wallpaper),
      'locked': serializer.toJson<bool>(locked),
      'liveKey': serializer.toJson<String>(liveKey),
      'peerLiveKey': serializer.toJson<String>(peerLiveKey),
      'readReceipts': serializer.toJson<int>(readReceipts),
      'deliveryReceipts': serializer.toJson<int>(deliveryReceipts),
      'lastSeenRule': serializer.toJson<int>(lastSeenRule),
      'keepMine': serializer.toJson<bool>(keepMine),
      'keepTheirs': serializer.toJson<bool>(keepTheirs),
      'guarded': serializer.toJson<bool>(guarded),
    };
  }

  Chat copyWith({
    String? peerId,
    String? lastText,
    bool? lastFromMe,
    Value<String?> lastMessageId = const Value.absent(),
    int? lastTs,
    int? unread,
    bool? pinned,
    bool? isGroup,
    Value<String?> pinnedMessage = const Value.absent(),
    int? pinnedUntil,
    bool? archived,
    int? mutedUntil,
    bool? favorite,
    bool? markedUnread,
    int? timer,
    String? wallpaper,
    bool? locked,
    String? liveKey,
    String? peerLiveKey,
    int? readReceipts,
    int? deliveryReceipts,
    int? lastSeenRule,
    bool? keepMine,
    bool? keepTheirs,
    bool? guarded,
  }) => Chat(
    peerId: peerId ?? this.peerId,
    lastText: lastText ?? this.lastText,
    lastFromMe: lastFromMe ?? this.lastFromMe,
    lastMessageId: lastMessageId.present
        ? lastMessageId.value
        : this.lastMessageId,
    lastTs: lastTs ?? this.lastTs,
    unread: unread ?? this.unread,
    pinned: pinned ?? this.pinned,
    isGroup: isGroup ?? this.isGroup,
    pinnedMessage: pinnedMessage.present
        ? pinnedMessage.value
        : this.pinnedMessage,
    pinnedUntil: pinnedUntil ?? this.pinnedUntil,
    archived: archived ?? this.archived,
    mutedUntil: mutedUntil ?? this.mutedUntil,
    favorite: favorite ?? this.favorite,
    markedUnread: markedUnread ?? this.markedUnread,
    timer: timer ?? this.timer,
    wallpaper: wallpaper ?? this.wallpaper,
    locked: locked ?? this.locked,
    liveKey: liveKey ?? this.liveKey,
    peerLiveKey: peerLiveKey ?? this.peerLiveKey,
    readReceipts: readReceipts ?? this.readReceipts,
    deliveryReceipts: deliveryReceipts ?? this.deliveryReceipts,
    lastSeenRule: lastSeenRule ?? this.lastSeenRule,
    keepMine: keepMine ?? this.keepMine,
    keepTheirs: keepTheirs ?? this.keepTheirs,
    guarded: guarded ?? this.guarded,
  );
  Chat copyWithCompanion(ChatsCompanion data) {
    return Chat(
      peerId: data.peerId.present ? data.peerId.value : this.peerId,
      lastText: data.lastText.present ? data.lastText.value : this.lastText,
      lastFromMe: data.lastFromMe.present
          ? data.lastFromMe.value
          : this.lastFromMe,
      lastMessageId: data.lastMessageId.present
          ? data.lastMessageId.value
          : this.lastMessageId,
      lastTs: data.lastTs.present ? data.lastTs.value : this.lastTs,
      unread: data.unread.present ? data.unread.value : this.unread,
      pinned: data.pinned.present ? data.pinned.value : this.pinned,
      isGroup: data.isGroup.present ? data.isGroup.value : this.isGroup,
      pinnedMessage: data.pinnedMessage.present
          ? data.pinnedMessage.value
          : this.pinnedMessage,
      pinnedUntil: data.pinnedUntil.present
          ? data.pinnedUntil.value
          : this.pinnedUntil,
      archived: data.archived.present ? data.archived.value : this.archived,
      mutedUntil: data.mutedUntil.present
          ? data.mutedUntil.value
          : this.mutedUntil,
      favorite: data.favorite.present ? data.favorite.value : this.favorite,
      markedUnread: data.markedUnread.present
          ? data.markedUnread.value
          : this.markedUnread,
      timer: data.timer.present ? data.timer.value : this.timer,
      wallpaper: data.wallpaper.present ? data.wallpaper.value : this.wallpaper,
      locked: data.locked.present ? data.locked.value : this.locked,
      liveKey: data.liveKey.present ? data.liveKey.value : this.liveKey,
      peerLiveKey: data.peerLiveKey.present
          ? data.peerLiveKey.value
          : this.peerLiveKey,
      readReceipts: data.readReceipts.present
          ? data.readReceipts.value
          : this.readReceipts,
      deliveryReceipts: data.deliveryReceipts.present
          ? data.deliveryReceipts.value
          : this.deliveryReceipts,
      lastSeenRule: data.lastSeenRule.present
          ? data.lastSeenRule.value
          : this.lastSeenRule,
      keepMine: data.keepMine.present ? data.keepMine.value : this.keepMine,
      keepTheirs: data.keepTheirs.present
          ? data.keepTheirs.value
          : this.keepTheirs,
      guarded: data.guarded.present ? data.guarded.value : this.guarded,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Chat(')
          ..write('peerId: $peerId, ')
          ..write('lastText: $lastText, ')
          ..write('lastFromMe: $lastFromMe, ')
          ..write('lastMessageId: $lastMessageId, ')
          ..write('lastTs: $lastTs, ')
          ..write('unread: $unread, ')
          ..write('pinned: $pinned, ')
          ..write('isGroup: $isGroup, ')
          ..write('pinnedMessage: $pinnedMessage, ')
          ..write('pinnedUntil: $pinnedUntil, ')
          ..write('archived: $archived, ')
          ..write('mutedUntil: $mutedUntil, ')
          ..write('favorite: $favorite, ')
          ..write('markedUnread: $markedUnread, ')
          ..write('timer: $timer, ')
          ..write('wallpaper: $wallpaper, ')
          ..write('locked: $locked, ')
          ..write('liveKey: $liveKey, ')
          ..write('peerLiveKey: $peerLiveKey, ')
          ..write('readReceipts: $readReceipts, ')
          ..write('deliveryReceipts: $deliveryReceipts, ')
          ..write('lastSeenRule: $lastSeenRule, ')
          ..write('keepMine: $keepMine, ')
          ..write('keepTheirs: $keepTheirs, ')
          ..write('guarded: $guarded')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    peerId,
    lastText,
    lastFromMe,
    lastMessageId,
    lastTs,
    unread,
    pinned,
    isGroup,
    pinnedMessage,
    pinnedUntil,
    archived,
    mutedUntil,
    favorite,
    markedUnread,
    timer,
    wallpaper,
    locked,
    liveKey,
    peerLiveKey,
    readReceipts,
    deliveryReceipts,
    lastSeenRule,
    keepMine,
    keepTheirs,
    guarded,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Chat &&
          other.peerId == this.peerId &&
          other.lastText == this.lastText &&
          other.lastFromMe == this.lastFromMe &&
          other.lastMessageId == this.lastMessageId &&
          other.lastTs == this.lastTs &&
          other.unread == this.unread &&
          other.pinned == this.pinned &&
          other.isGroup == this.isGroup &&
          other.pinnedMessage == this.pinnedMessage &&
          other.pinnedUntil == this.pinnedUntil &&
          other.archived == this.archived &&
          other.mutedUntil == this.mutedUntil &&
          other.favorite == this.favorite &&
          other.markedUnread == this.markedUnread &&
          other.timer == this.timer &&
          other.wallpaper == this.wallpaper &&
          other.locked == this.locked &&
          other.liveKey == this.liveKey &&
          other.peerLiveKey == this.peerLiveKey &&
          other.readReceipts == this.readReceipts &&
          other.deliveryReceipts == this.deliveryReceipts &&
          other.lastSeenRule == this.lastSeenRule &&
          other.keepMine == this.keepMine &&
          other.keepTheirs == this.keepTheirs &&
          other.guarded == this.guarded);
}

class ChatsCompanion extends UpdateCompanion<Chat> {
  final Value<String> peerId;
  final Value<String> lastText;
  final Value<bool> lastFromMe;
  final Value<String?> lastMessageId;
  final Value<int> lastTs;
  final Value<int> unread;
  final Value<bool> pinned;
  final Value<bool> isGroup;
  final Value<String?> pinnedMessage;
  final Value<int> pinnedUntil;
  final Value<bool> archived;
  final Value<int> mutedUntil;
  final Value<bool> favorite;
  final Value<bool> markedUnread;
  final Value<int> timer;
  final Value<String> wallpaper;
  final Value<bool> locked;
  final Value<String> liveKey;
  final Value<String> peerLiveKey;
  final Value<int> readReceipts;
  final Value<int> deliveryReceipts;
  final Value<int> lastSeenRule;
  final Value<bool> keepMine;
  final Value<bool> keepTheirs;
  final Value<bool> guarded;
  final Value<int> rowid;
  const ChatsCompanion({
    this.peerId = const Value.absent(),
    this.lastText = const Value.absent(),
    this.lastFromMe = const Value.absent(),
    this.lastMessageId = const Value.absent(),
    this.lastTs = const Value.absent(),
    this.unread = const Value.absent(),
    this.pinned = const Value.absent(),
    this.isGroup = const Value.absent(),
    this.pinnedMessage = const Value.absent(),
    this.pinnedUntil = const Value.absent(),
    this.archived = const Value.absent(),
    this.mutedUntil = const Value.absent(),
    this.favorite = const Value.absent(),
    this.markedUnread = const Value.absent(),
    this.timer = const Value.absent(),
    this.wallpaper = const Value.absent(),
    this.locked = const Value.absent(),
    this.liveKey = const Value.absent(),
    this.peerLiveKey = const Value.absent(),
    this.readReceipts = const Value.absent(),
    this.deliveryReceipts = const Value.absent(),
    this.lastSeenRule = const Value.absent(),
    this.keepMine = const Value.absent(),
    this.keepTheirs = const Value.absent(),
    this.guarded = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChatsCompanion.insert({
    required String peerId,
    this.lastText = const Value.absent(),
    this.lastFromMe = const Value.absent(),
    this.lastMessageId = const Value.absent(),
    this.lastTs = const Value.absent(),
    this.unread = const Value.absent(),
    this.pinned = const Value.absent(),
    this.isGroup = const Value.absent(),
    this.pinnedMessage = const Value.absent(),
    this.pinnedUntil = const Value.absent(),
    this.archived = const Value.absent(),
    this.mutedUntil = const Value.absent(),
    this.favorite = const Value.absent(),
    this.markedUnread = const Value.absent(),
    this.timer = const Value.absent(),
    this.wallpaper = const Value.absent(),
    this.locked = const Value.absent(),
    this.liveKey = const Value.absent(),
    this.peerLiveKey = const Value.absent(),
    this.readReceipts = const Value.absent(),
    this.deliveryReceipts = const Value.absent(),
    this.lastSeenRule = const Value.absent(),
    this.keepMine = const Value.absent(),
    this.keepTheirs = const Value.absent(),
    this.guarded = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : peerId = Value(peerId);
  static Insertable<Chat> custom({
    Expression<String>? peerId,
    Expression<String>? lastText,
    Expression<bool>? lastFromMe,
    Expression<String>? lastMessageId,
    Expression<int>? lastTs,
    Expression<int>? unread,
    Expression<bool>? pinned,
    Expression<bool>? isGroup,
    Expression<String>? pinnedMessage,
    Expression<int>? pinnedUntil,
    Expression<bool>? archived,
    Expression<int>? mutedUntil,
    Expression<bool>? favorite,
    Expression<bool>? markedUnread,
    Expression<int>? timer,
    Expression<String>? wallpaper,
    Expression<bool>? locked,
    Expression<String>? liveKey,
    Expression<String>? peerLiveKey,
    Expression<int>? readReceipts,
    Expression<int>? deliveryReceipts,
    Expression<int>? lastSeenRule,
    Expression<bool>? keepMine,
    Expression<bool>? keepTheirs,
    Expression<bool>? guarded,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (peerId != null) 'peer_id': peerId,
      if (lastText != null) 'last_text': lastText,
      if (lastFromMe != null) 'last_from_me': lastFromMe,
      if (lastMessageId != null) 'last_message_id': lastMessageId,
      if (lastTs != null) 'last_ts': lastTs,
      if (unread != null) 'unread': unread,
      if (pinned != null) 'pinned': pinned,
      if (isGroup != null) 'is_group': isGroup,
      if (pinnedMessage != null) 'pinned_message': pinnedMessage,
      if (pinnedUntil != null) 'pinned_until': pinnedUntil,
      if (archived != null) 'archived': archived,
      if (mutedUntil != null) 'muted_until': mutedUntil,
      if (favorite != null) 'favorite': favorite,
      if (markedUnread != null) 'marked_unread': markedUnread,
      if (timer != null) 'timer': timer,
      if (wallpaper != null) 'wallpaper': wallpaper,
      if (locked != null) 'locked': locked,
      if (liveKey != null) 'live_key': liveKey,
      if (peerLiveKey != null) 'peer_live_key': peerLiveKey,
      if (readReceipts != null) 'read_receipts': readReceipts,
      if (deliveryReceipts != null) 'delivery_receipts': deliveryReceipts,
      if (lastSeenRule != null) 'last_seen_rule': lastSeenRule,
      if (keepMine != null) 'keep_mine': keepMine,
      if (keepTheirs != null) 'keep_theirs': keepTheirs,
      if (guarded != null) 'guarded': guarded,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChatsCompanion copyWith({
    Value<String>? peerId,
    Value<String>? lastText,
    Value<bool>? lastFromMe,
    Value<String?>? lastMessageId,
    Value<int>? lastTs,
    Value<int>? unread,
    Value<bool>? pinned,
    Value<bool>? isGroup,
    Value<String?>? pinnedMessage,
    Value<int>? pinnedUntil,
    Value<bool>? archived,
    Value<int>? mutedUntil,
    Value<bool>? favorite,
    Value<bool>? markedUnread,
    Value<int>? timer,
    Value<String>? wallpaper,
    Value<bool>? locked,
    Value<String>? liveKey,
    Value<String>? peerLiveKey,
    Value<int>? readReceipts,
    Value<int>? deliveryReceipts,
    Value<int>? lastSeenRule,
    Value<bool>? keepMine,
    Value<bool>? keepTheirs,
    Value<bool>? guarded,
    Value<int>? rowid,
  }) {
    return ChatsCompanion(
      peerId: peerId ?? this.peerId,
      lastText: lastText ?? this.lastText,
      lastFromMe: lastFromMe ?? this.lastFromMe,
      lastMessageId: lastMessageId ?? this.lastMessageId,
      lastTs: lastTs ?? this.lastTs,
      unread: unread ?? this.unread,
      pinned: pinned ?? this.pinned,
      isGroup: isGroup ?? this.isGroup,
      pinnedMessage: pinnedMessage ?? this.pinnedMessage,
      pinnedUntil: pinnedUntil ?? this.pinnedUntil,
      archived: archived ?? this.archived,
      mutedUntil: mutedUntil ?? this.mutedUntil,
      favorite: favorite ?? this.favorite,
      markedUnread: markedUnread ?? this.markedUnread,
      timer: timer ?? this.timer,
      wallpaper: wallpaper ?? this.wallpaper,
      locked: locked ?? this.locked,
      liveKey: liveKey ?? this.liveKey,
      peerLiveKey: peerLiveKey ?? this.peerLiveKey,
      readReceipts: readReceipts ?? this.readReceipts,
      deliveryReceipts: deliveryReceipts ?? this.deliveryReceipts,
      lastSeenRule: lastSeenRule ?? this.lastSeenRule,
      keepMine: keepMine ?? this.keepMine,
      keepTheirs: keepTheirs ?? this.keepTheirs,
      guarded: guarded ?? this.guarded,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (peerId.present) {
      map['peer_id'] = Variable<String>(peerId.value);
    }
    if (lastText.present) {
      map['last_text'] = Variable<String>(lastText.value);
    }
    if (lastFromMe.present) {
      map['last_from_me'] = Variable<bool>(lastFromMe.value);
    }
    if (lastMessageId.present) {
      map['last_message_id'] = Variable<String>(lastMessageId.value);
    }
    if (lastTs.present) {
      map['last_ts'] = Variable<int>(lastTs.value);
    }
    if (unread.present) {
      map['unread'] = Variable<int>(unread.value);
    }
    if (pinned.present) {
      map['pinned'] = Variable<bool>(pinned.value);
    }
    if (isGroup.present) {
      map['is_group'] = Variable<bool>(isGroup.value);
    }
    if (pinnedMessage.present) {
      map['pinned_message'] = Variable<String>(pinnedMessage.value);
    }
    if (pinnedUntil.present) {
      map['pinned_until'] = Variable<int>(pinnedUntil.value);
    }
    if (archived.present) {
      map['archived'] = Variable<bool>(archived.value);
    }
    if (mutedUntil.present) {
      map['muted_until'] = Variable<int>(mutedUntil.value);
    }
    if (favorite.present) {
      map['favorite'] = Variable<bool>(favorite.value);
    }
    if (markedUnread.present) {
      map['marked_unread'] = Variable<bool>(markedUnread.value);
    }
    if (timer.present) {
      map['timer'] = Variable<int>(timer.value);
    }
    if (wallpaper.present) {
      map['wallpaper'] = Variable<String>(wallpaper.value);
    }
    if (locked.present) {
      map['locked'] = Variable<bool>(locked.value);
    }
    if (liveKey.present) {
      map['live_key'] = Variable<String>(liveKey.value);
    }
    if (peerLiveKey.present) {
      map['peer_live_key'] = Variable<String>(peerLiveKey.value);
    }
    if (readReceipts.present) {
      map['read_receipts'] = Variable<int>(readReceipts.value);
    }
    if (deliveryReceipts.present) {
      map['delivery_receipts'] = Variable<int>(deliveryReceipts.value);
    }
    if (lastSeenRule.present) {
      map['last_seen_rule'] = Variable<int>(lastSeenRule.value);
    }
    if (keepMine.present) {
      map['keep_mine'] = Variable<bool>(keepMine.value);
    }
    if (keepTheirs.present) {
      map['keep_theirs'] = Variable<bool>(keepTheirs.value);
    }
    if (guarded.present) {
      map['guarded'] = Variable<bool>(guarded.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChatsCompanion(')
          ..write('peerId: $peerId, ')
          ..write('lastText: $lastText, ')
          ..write('lastFromMe: $lastFromMe, ')
          ..write('lastMessageId: $lastMessageId, ')
          ..write('lastTs: $lastTs, ')
          ..write('unread: $unread, ')
          ..write('pinned: $pinned, ')
          ..write('isGroup: $isGroup, ')
          ..write('pinnedMessage: $pinnedMessage, ')
          ..write('pinnedUntil: $pinnedUntil, ')
          ..write('archived: $archived, ')
          ..write('mutedUntil: $mutedUntil, ')
          ..write('favorite: $favorite, ')
          ..write('markedUnread: $markedUnread, ')
          ..write('timer: $timer, ')
          ..write('wallpaper: $wallpaper, ')
          ..write('locked: $locked, ')
          ..write('liveKey: $liveKey, ')
          ..write('peerLiveKey: $peerLiveKey, ')
          ..write('readReceipts: $readReceipts, ')
          ..write('deliveryReceipts: $deliveryReceipts, ')
          ..write('lastSeenRule: $lastSeenRule, ')
          ..write('keepMine: $keepMine, ')
          ..write('keepTheirs: $keepTheirs, ')
          ..write('guarded: $guarded, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MessagesTable extends Messages with TableInfo<$MessagesTable, Message> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chatIdMeta = const VerificationMeta('chatId');
  @override
  late final GeneratedColumn<String> chatId = GeneratedColumn<String>(
    'chat_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fromMeMeta = const VerificationMeta('fromMe');
  @override
  late final GeneratedColumn<bool> fromMe = GeneratedColumn<bool>(
    'from_me',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("from_me" IN (0, 1))',
    ),
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('text'),
  );
  static const VerificationMeta _tsMeta = const VerificationMeta('ts');
  @override
  late final GeneratedColumn<int> ts = GeneratedColumn<int>(
    'ts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _serverTsMeta = const VerificationMeta(
    'serverTs',
  );
  @override
  late final GeneratedColumn<int> serverTs = GeneratedColumn<int>(
    'server_ts',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<int> status = GeneratedColumn<int>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _readByMeMeta = const VerificationMeta(
    'readByMe',
  );
  @override
  late final GeneratedColumn<bool> readByMe = GeneratedColumn<bool>(
    'read_by_me',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("read_by_me" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _readReceiptSentMeta = const VerificationMeta(
    'readReceiptSent',
  );
  @override
  late final GeneratedColumn<bool> readReceiptSent = GeneratedColumn<bool>(
    'read_receipt_sent',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("read_receipt_sent" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _wireMeta = const VerificationMeta('wire');
  @override
  late final GeneratedColumn<String> wire = GeneratedColumn<String>(
    'wire',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wireKindMeta = const VerificationMeta(
    'wireKind',
  );
  @override
  late final GeneratedColumn<String> wireKind = GeneratedColumn<String>(
    'wire_kind',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _senderIdMeta = const VerificationMeta(
    'senderId',
  );
  @override
  late final GeneratedColumn<String> senderId = GeneratedColumn<String>(
    'sender_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _replyToMeta = const VerificationMeta(
    'replyTo',
  );
  @override
  late final GeneratedColumn<String> replyTo = GeneratedColumn<String>(
    'reply_to',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _editedAtMeta = const VerificationMeta(
    'editedAt',
  );
  @override
  late final GeneratedColumn<int> editedAt = GeneratedColumn<int>(
    'edited_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _starredMeta = const VerificationMeta(
    'starred',
  );
  @override
  late final GeneratedColumn<bool> starred = GeneratedColumn<bool>(
    'starred',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("starred" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _forwardedMeta = const VerificationMeta(
    'forwarded',
  );
  @override
  late final GeneratedColumn<bool> forwarded = GeneratedColumn<bool>(
    'forwarded',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("forwarded" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _expiresAtMeta = const VerificationMeta(
    'expiresAt',
  );
  @override
  late final GeneratedColumn<int> expiresAt = GeneratedColumn<int>(
    'expires_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _previewMeta = const VerificationMeta(
    'preview',
  );
  @override
  late final GeneratedColumn<String> preview = GeneratedColumn<String>(
    'preview',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deliveredAtMeta = const VerificationMeta(
    'deliveredAt',
  );
  @override
  late final GeneratedColumn<int> deliveredAt = GeneratedColumn<int>(
    'delivered_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _readAtMeta = const VerificationMeta('readAt');
  @override
  late final GeneratedColumn<int> readAt = GeneratedColumn<int>(
    'read_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    chatId,
    fromMe,
    body,
    kind,
    ts,
    serverTs,
    status,
    readByMe,
    readReceiptSent,
    wire,
    wireKind,
    senderId,
    replyTo,
    editedAt,
    starred,
    forwarded,
    expiresAt,
    preview,
    deliveredAt,
    readAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<Message> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('chat_id')) {
      context.handle(
        _chatIdMeta,
        chatId.isAcceptableOrUnknown(data['chat_id']!, _chatIdMeta),
      );
    } else if (isInserting) {
      context.missing(_chatIdMeta);
    }
    if (data.containsKey('from_me')) {
      context.handle(
        _fromMeMeta,
        fromMe.isAcceptableOrUnknown(data['from_me']!, _fromMeMeta),
      );
    } else if (isInserting) {
      context.missing(_fromMeMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    }
    if (data.containsKey('ts')) {
      context.handle(_tsMeta, ts.isAcceptableOrUnknown(data['ts']!, _tsMeta));
    } else if (isInserting) {
      context.missing(_tsMeta);
    }
    if (data.containsKey('server_ts')) {
      context.handle(
        _serverTsMeta,
        serverTs.isAcceptableOrUnknown(data['server_ts']!, _serverTsMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('read_by_me')) {
      context.handle(
        _readByMeMeta,
        readByMe.isAcceptableOrUnknown(data['read_by_me']!, _readByMeMeta),
      );
    }
    if (data.containsKey('read_receipt_sent')) {
      context.handle(
        _readReceiptSentMeta,
        readReceiptSent.isAcceptableOrUnknown(
          data['read_receipt_sent']!,
          _readReceiptSentMeta,
        ),
      );
    }
    if (data.containsKey('wire')) {
      context.handle(
        _wireMeta,
        wire.isAcceptableOrUnknown(data['wire']!, _wireMeta),
      );
    }
    if (data.containsKey('wire_kind')) {
      context.handle(
        _wireKindMeta,
        wireKind.isAcceptableOrUnknown(data['wire_kind']!, _wireKindMeta),
      );
    }
    if (data.containsKey('sender_id')) {
      context.handle(
        _senderIdMeta,
        senderId.isAcceptableOrUnknown(data['sender_id']!, _senderIdMeta),
      );
    }
    if (data.containsKey('reply_to')) {
      context.handle(
        _replyToMeta,
        replyTo.isAcceptableOrUnknown(data['reply_to']!, _replyToMeta),
      );
    }
    if (data.containsKey('edited_at')) {
      context.handle(
        _editedAtMeta,
        editedAt.isAcceptableOrUnknown(data['edited_at']!, _editedAtMeta),
      );
    }
    if (data.containsKey('starred')) {
      context.handle(
        _starredMeta,
        starred.isAcceptableOrUnknown(data['starred']!, _starredMeta),
      );
    }
    if (data.containsKey('forwarded')) {
      context.handle(
        _forwardedMeta,
        forwarded.isAcceptableOrUnknown(data['forwarded']!, _forwardedMeta),
      );
    }
    if (data.containsKey('expires_at')) {
      context.handle(
        _expiresAtMeta,
        expiresAt.isAcceptableOrUnknown(data['expires_at']!, _expiresAtMeta),
      );
    }
    if (data.containsKey('preview')) {
      context.handle(
        _previewMeta,
        preview.isAcceptableOrUnknown(data['preview']!, _previewMeta),
      );
    }
    if (data.containsKey('delivered_at')) {
      context.handle(
        _deliveredAtMeta,
        deliveredAt.isAcceptableOrUnknown(
          data['delivered_at']!,
          _deliveredAtMeta,
        ),
      );
    }
    if (data.containsKey('read_at')) {
      context.handle(
        _readAtMeta,
        readAt.isAcceptableOrUnknown(data['read_at']!, _readAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Message map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Message(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      chatId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chat_id'],
      )!,
      fromMe: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}from_me'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      ts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ts'],
      )!,
      serverTs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_ts'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}status'],
      )!,
      readByMe: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}read_by_me'],
      )!,
      readReceiptSent: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}read_receipt_sent'],
      )!,
      wire: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wire'],
      ),
      wireKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wire_kind'],
      ),
      senderId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sender_id'],
      ),
      replyTo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reply_to'],
      ),
      editedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}edited_at'],
      )!,
      starred: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}starred'],
      )!,
      forwarded: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}forwarded'],
      )!,
      expiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}expires_at'],
      )!,
      preview: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}preview'],
      )!,
      deliveredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delivered_at'],
      ),
      readAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}read_at'],
      ),
    );
  }

  @override
  $MessagesTable createAlias(String alias) {
    return $MessagesTable(attachedDatabase, alias);
  }
}

class Message extends DataClass implements Insertable<Message> {
  final String id;
  final String chatId;
  final bool fromMe;
  final String body;
  final String kind;
  final int ts;
  final int? serverTs;
  final int status;
  final bool readByMe;
  final bool readReceiptSent;
  final String? wire;
  final String? wireKind;
  final String? senderId;
  final String? replyTo;
  final int editedAt;
  final bool starred;
  final bool forwarded;
  final int expiresAt;
  final String preview;
  final int? deliveredAt;
  final int? readAt;
  const Message({
    required this.id,
    required this.chatId,
    required this.fromMe,
    required this.body,
    required this.kind,
    required this.ts,
    this.serverTs,
    required this.status,
    required this.readByMe,
    required this.readReceiptSent,
    this.wire,
    this.wireKind,
    this.senderId,
    this.replyTo,
    required this.editedAt,
    required this.starred,
    required this.forwarded,
    required this.expiresAt,
    required this.preview,
    this.deliveredAt,
    this.readAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['chat_id'] = Variable<String>(chatId);
    map['from_me'] = Variable<bool>(fromMe);
    map['body'] = Variable<String>(body);
    map['kind'] = Variable<String>(kind);
    map['ts'] = Variable<int>(ts);
    if (!nullToAbsent || serverTs != null) {
      map['server_ts'] = Variable<int>(serverTs);
    }
    map['status'] = Variable<int>(status);
    map['read_by_me'] = Variable<bool>(readByMe);
    map['read_receipt_sent'] = Variable<bool>(readReceiptSent);
    if (!nullToAbsent || wire != null) {
      map['wire'] = Variable<String>(wire);
    }
    if (!nullToAbsent || wireKind != null) {
      map['wire_kind'] = Variable<String>(wireKind);
    }
    if (!nullToAbsent || senderId != null) {
      map['sender_id'] = Variable<String>(senderId);
    }
    if (!nullToAbsent || replyTo != null) {
      map['reply_to'] = Variable<String>(replyTo);
    }
    map['edited_at'] = Variable<int>(editedAt);
    map['starred'] = Variable<bool>(starred);
    map['forwarded'] = Variable<bool>(forwarded);
    map['expires_at'] = Variable<int>(expiresAt);
    map['preview'] = Variable<String>(preview);
    if (!nullToAbsent || deliveredAt != null) {
      map['delivered_at'] = Variable<int>(deliveredAt);
    }
    if (!nullToAbsent || readAt != null) {
      map['read_at'] = Variable<int>(readAt);
    }
    return map;
  }

  MessagesCompanion toCompanion(bool nullToAbsent) {
    return MessagesCompanion(
      id: Value(id),
      chatId: Value(chatId),
      fromMe: Value(fromMe),
      body: Value(body),
      kind: Value(kind),
      ts: Value(ts),
      serverTs: serverTs == null && nullToAbsent
          ? const Value.absent()
          : Value(serverTs),
      status: Value(status),
      readByMe: Value(readByMe),
      readReceiptSent: Value(readReceiptSent),
      wire: wire == null && nullToAbsent ? const Value.absent() : Value(wire),
      wireKind: wireKind == null && nullToAbsent
          ? const Value.absent()
          : Value(wireKind),
      senderId: senderId == null && nullToAbsent
          ? const Value.absent()
          : Value(senderId),
      replyTo: replyTo == null && nullToAbsent
          ? const Value.absent()
          : Value(replyTo),
      editedAt: Value(editedAt),
      starred: Value(starred),
      forwarded: Value(forwarded),
      expiresAt: Value(expiresAt),
      preview: Value(preview),
      deliveredAt: deliveredAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deliveredAt),
      readAt: readAt == null && nullToAbsent
          ? const Value.absent()
          : Value(readAt),
    );
  }

  factory Message.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Message(
      id: serializer.fromJson<String>(json['id']),
      chatId: serializer.fromJson<String>(json['chatId']),
      fromMe: serializer.fromJson<bool>(json['fromMe']),
      body: serializer.fromJson<String>(json['body']),
      kind: serializer.fromJson<String>(json['kind']),
      ts: serializer.fromJson<int>(json['ts']),
      serverTs: serializer.fromJson<int?>(json['serverTs']),
      status: serializer.fromJson<int>(json['status']),
      readByMe: serializer.fromJson<bool>(json['readByMe']),
      readReceiptSent: serializer.fromJson<bool>(json['readReceiptSent']),
      wire: serializer.fromJson<String?>(json['wire']),
      wireKind: serializer.fromJson<String?>(json['wireKind']),
      senderId: serializer.fromJson<String?>(json['senderId']),
      replyTo: serializer.fromJson<String?>(json['replyTo']),
      editedAt: serializer.fromJson<int>(json['editedAt']),
      starred: serializer.fromJson<bool>(json['starred']),
      forwarded: serializer.fromJson<bool>(json['forwarded']),
      expiresAt: serializer.fromJson<int>(json['expiresAt']),
      preview: serializer.fromJson<String>(json['preview']),
      deliveredAt: serializer.fromJson<int?>(json['deliveredAt']),
      readAt: serializer.fromJson<int?>(json['readAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'chatId': serializer.toJson<String>(chatId),
      'fromMe': serializer.toJson<bool>(fromMe),
      'body': serializer.toJson<String>(body),
      'kind': serializer.toJson<String>(kind),
      'ts': serializer.toJson<int>(ts),
      'serverTs': serializer.toJson<int?>(serverTs),
      'status': serializer.toJson<int>(status),
      'readByMe': serializer.toJson<bool>(readByMe),
      'readReceiptSent': serializer.toJson<bool>(readReceiptSent),
      'wire': serializer.toJson<String?>(wire),
      'wireKind': serializer.toJson<String?>(wireKind),
      'senderId': serializer.toJson<String?>(senderId),
      'replyTo': serializer.toJson<String?>(replyTo),
      'editedAt': serializer.toJson<int>(editedAt),
      'starred': serializer.toJson<bool>(starred),
      'forwarded': serializer.toJson<bool>(forwarded),
      'expiresAt': serializer.toJson<int>(expiresAt),
      'preview': serializer.toJson<String>(preview),
      'deliveredAt': serializer.toJson<int?>(deliveredAt),
      'readAt': serializer.toJson<int?>(readAt),
    };
  }

  Message copyWith({
    String? id,
    String? chatId,
    bool? fromMe,
    String? body,
    String? kind,
    int? ts,
    Value<int?> serverTs = const Value.absent(),
    int? status,
    bool? readByMe,
    bool? readReceiptSent,
    Value<String?> wire = const Value.absent(),
    Value<String?> wireKind = const Value.absent(),
    Value<String?> senderId = const Value.absent(),
    Value<String?> replyTo = const Value.absent(),
    int? editedAt,
    bool? starred,
    bool? forwarded,
    int? expiresAt,
    String? preview,
    Value<int?> deliveredAt = const Value.absent(),
    Value<int?> readAt = const Value.absent(),
  }) => Message(
    id: id ?? this.id,
    chatId: chatId ?? this.chatId,
    fromMe: fromMe ?? this.fromMe,
    body: body ?? this.body,
    kind: kind ?? this.kind,
    ts: ts ?? this.ts,
    serverTs: serverTs.present ? serverTs.value : this.serverTs,
    status: status ?? this.status,
    readByMe: readByMe ?? this.readByMe,
    readReceiptSent: readReceiptSent ?? this.readReceiptSent,
    wire: wire.present ? wire.value : this.wire,
    wireKind: wireKind.present ? wireKind.value : this.wireKind,
    senderId: senderId.present ? senderId.value : this.senderId,
    replyTo: replyTo.present ? replyTo.value : this.replyTo,
    editedAt: editedAt ?? this.editedAt,
    starred: starred ?? this.starred,
    forwarded: forwarded ?? this.forwarded,
    expiresAt: expiresAt ?? this.expiresAt,
    preview: preview ?? this.preview,
    deliveredAt: deliveredAt.present ? deliveredAt.value : this.deliveredAt,
    readAt: readAt.present ? readAt.value : this.readAt,
  );
  Message copyWithCompanion(MessagesCompanion data) {
    return Message(
      id: data.id.present ? data.id.value : this.id,
      chatId: data.chatId.present ? data.chatId.value : this.chatId,
      fromMe: data.fromMe.present ? data.fromMe.value : this.fromMe,
      body: data.body.present ? data.body.value : this.body,
      kind: data.kind.present ? data.kind.value : this.kind,
      ts: data.ts.present ? data.ts.value : this.ts,
      serverTs: data.serverTs.present ? data.serverTs.value : this.serverTs,
      status: data.status.present ? data.status.value : this.status,
      readByMe: data.readByMe.present ? data.readByMe.value : this.readByMe,
      readReceiptSent: data.readReceiptSent.present
          ? data.readReceiptSent.value
          : this.readReceiptSent,
      wire: data.wire.present ? data.wire.value : this.wire,
      wireKind: data.wireKind.present ? data.wireKind.value : this.wireKind,
      senderId: data.senderId.present ? data.senderId.value : this.senderId,
      replyTo: data.replyTo.present ? data.replyTo.value : this.replyTo,
      editedAt: data.editedAt.present ? data.editedAt.value : this.editedAt,
      starred: data.starred.present ? data.starred.value : this.starred,
      forwarded: data.forwarded.present ? data.forwarded.value : this.forwarded,
      expiresAt: data.expiresAt.present ? data.expiresAt.value : this.expiresAt,
      preview: data.preview.present ? data.preview.value : this.preview,
      deliveredAt: data.deliveredAt.present
          ? data.deliveredAt.value
          : this.deliveredAt,
      readAt: data.readAt.present ? data.readAt.value : this.readAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Message(')
          ..write('id: $id, ')
          ..write('chatId: $chatId, ')
          ..write('fromMe: $fromMe, ')
          ..write('body: $body, ')
          ..write('kind: $kind, ')
          ..write('ts: $ts, ')
          ..write('serverTs: $serverTs, ')
          ..write('status: $status, ')
          ..write('readByMe: $readByMe, ')
          ..write('readReceiptSent: $readReceiptSent, ')
          ..write('wire: $wire, ')
          ..write('wireKind: $wireKind, ')
          ..write('senderId: $senderId, ')
          ..write('replyTo: $replyTo, ')
          ..write('editedAt: $editedAt, ')
          ..write('starred: $starred, ')
          ..write('forwarded: $forwarded, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('preview: $preview, ')
          ..write('deliveredAt: $deliveredAt, ')
          ..write('readAt: $readAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    chatId,
    fromMe,
    body,
    kind,
    ts,
    serverTs,
    status,
    readByMe,
    readReceiptSent,
    wire,
    wireKind,
    senderId,
    replyTo,
    editedAt,
    starred,
    forwarded,
    expiresAt,
    preview,
    deliveredAt,
    readAt,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Message &&
          other.id == this.id &&
          other.chatId == this.chatId &&
          other.fromMe == this.fromMe &&
          other.body == this.body &&
          other.kind == this.kind &&
          other.ts == this.ts &&
          other.serverTs == this.serverTs &&
          other.status == this.status &&
          other.readByMe == this.readByMe &&
          other.readReceiptSent == this.readReceiptSent &&
          other.wire == this.wire &&
          other.wireKind == this.wireKind &&
          other.senderId == this.senderId &&
          other.replyTo == this.replyTo &&
          other.editedAt == this.editedAt &&
          other.starred == this.starred &&
          other.forwarded == this.forwarded &&
          other.expiresAt == this.expiresAt &&
          other.preview == this.preview &&
          other.deliveredAt == this.deliveredAt &&
          other.readAt == this.readAt);
}

class MessagesCompanion extends UpdateCompanion<Message> {
  final Value<String> id;
  final Value<String> chatId;
  final Value<bool> fromMe;
  final Value<String> body;
  final Value<String> kind;
  final Value<int> ts;
  final Value<int?> serverTs;
  final Value<int> status;
  final Value<bool> readByMe;
  final Value<bool> readReceiptSent;
  final Value<String?> wire;
  final Value<String?> wireKind;
  final Value<String?> senderId;
  final Value<String?> replyTo;
  final Value<int> editedAt;
  final Value<bool> starred;
  final Value<bool> forwarded;
  final Value<int> expiresAt;
  final Value<String> preview;
  final Value<int?> deliveredAt;
  final Value<int?> readAt;
  final Value<int> rowid;
  const MessagesCompanion({
    this.id = const Value.absent(),
    this.chatId = const Value.absent(),
    this.fromMe = const Value.absent(),
    this.body = const Value.absent(),
    this.kind = const Value.absent(),
    this.ts = const Value.absent(),
    this.serverTs = const Value.absent(),
    this.status = const Value.absent(),
    this.readByMe = const Value.absent(),
    this.readReceiptSent = const Value.absent(),
    this.wire = const Value.absent(),
    this.wireKind = const Value.absent(),
    this.senderId = const Value.absent(),
    this.replyTo = const Value.absent(),
    this.editedAt = const Value.absent(),
    this.starred = const Value.absent(),
    this.forwarded = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.preview = const Value.absent(),
    this.deliveredAt = const Value.absent(),
    this.readAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MessagesCompanion.insert({
    required String id,
    required String chatId,
    required bool fromMe,
    required String body,
    this.kind = const Value.absent(),
    required int ts,
    this.serverTs = const Value.absent(),
    this.status = const Value.absent(),
    this.readByMe = const Value.absent(),
    this.readReceiptSent = const Value.absent(),
    this.wire = const Value.absent(),
    this.wireKind = const Value.absent(),
    this.senderId = const Value.absent(),
    this.replyTo = const Value.absent(),
    this.editedAt = const Value.absent(),
    this.starred = const Value.absent(),
    this.forwarded = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.preview = const Value.absent(),
    this.deliveredAt = const Value.absent(),
    this.readAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       chatId = Value(chatId),
       fromMe = Value(fromMe),
       body = Value(body),
       ts = Value(ts);
  static Insertable<Message> custom({
    Expression<String>? id,
    Expression<String>? chatId,
    Expression<bool>? fromMe,
    Expression<String>? body,
    Expression<String>? kind,
    Expression<int>? ts,
    Expression<int>? serverTs,
    Expression<int>? status,
    Expression<bool>? readByMe,
    Expression<bool>? readReceiptSent,
    Expression<String>? wire,
    Expression<String>? wireKind,
    Expression<String>? senderId,
    Expression<String>? replyTo,
    Expression<int>? editedAt,
    Expression<bool>? starred,
    Expression<bool>? forwarded,
    Expression<int>? expiresAt,
    Expression<String>? preview,
    Expression<int>? deliveredAt,
    Expression<int>? readAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (chatId != null) 'chat_id': chatId,
      if (fromMe != null) 'from_me': fromMe,
      if (body != null) 'body': body,
      if (kind != null) 'kind': kind,
      if (ts != null) 'ts': ts,
      if (serverTs != null) 'server_ts': serverTs,
      if (status != null) 'status': status,
      if (readByMe != null) 'read_by_me': readByMe,
      if (readReceiptSent != null) 'read_receipt_sent': readReceiptSent,
      if (wire != null) 'wire': wire,
      if (wireKind != null) 'wire_kind': wireKind,
      if (senderId != null) 'sender_id': senderId,
      if (replyTo != null) 'reply_to': replyTo,
      if (editedAt != null) 'edited_at': editedAt,
      if (starred != null) 'starred': starred,
      if (forwarded != null) 'forwarded': forwarded,
      if (expiresAt != null) 'expires_at': expiresAt,
      if (preview != null) 'preview': preview,
      if (deliveredAt != null) 'delivered_at': deliveredAt,
      if (readAt != null) 'read_at': readAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MessagesCompanion copyWith({
    Value<String>? id,
    Value<String>? chatId,
    Value<bool>? fromMe,
    Value<String>? body,
    Value<String>? kind,
    Value<int>? ts,
    Value<int?>? serverTs,
    Value<int>? status,
    Value<bool>? readByMe,
    Value<bool>? readReceiptSent,
    Value<String?>? wire,
    Value<String?>? wireKind,
    Value<String?>? senderId,
    Value<String?>? replyTo,
    Value<int>? editedAt,
    Value<bool>? starred,
    Value<bool>? forwarded,
    Value<int>? expiresAt,
    Value<String>? preview,
    Value<int?>? deliveredAt,
    Value<int?>? readAt,
    Value<int>? rowid,
  }) {
    return MessagesCompanion(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      fromMe: fromMe ?? this.fromMe,
      body: body ?? this.body,
      kind: kind ?? this.kind,
      ts: ts ?? this.ts,
      serverTs: serverTs ?? this.serverTs,
      status: status ?? this.status,
      readByMe: readByMe ?? this.readByMe,
      readReceiptSent: readReceiptSent ?? this.readReceiptSent,
      wire: wire ?? this.wire,
      wireKind: wireKind ?? this.wireKind,
      senderId: senderId ?? this.senderId,
      replyTo: replyTo ?? this.replyTo,
      editedAt: editedAt ?? this.editedAt,
      starred: starred ?? this.starred,
      forwarded: forwarded ?? this.forwarded,
      expiresAt: expiresAt ?? this.expiresAt,
      preview: preview ?? this.preview,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      readAt: readAt ?? this.readAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (chatId.present) {
      map['chat_id'] = Variable<String>(chatId.value);
    }
    if (fromMe.present) {
      map['from_me'] = Variable<bool>(fromMe.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (ts.present) {
      map['ts'] = Variable<int>(ts.value);
    }
    if (serverTs.present) {
      map['server_ts'] = Variable<int>(serverTs.value);
    }
    if (status.present) {
      map['status'] = Variable<int>(status.value);
    }
    if (readByMe.present) {
      map['read_by_me'] = Variable<bool>(readByMe.value);
    }
    if (readReceiptSent.present) {
      map['read_receipt_sent'] = Variable<bool>(readReceiptSent.value);
    }
    if (wire.present) {
      map['wire'] = Variable<String>(wire.value);
    }
    if (wireKind.present) {
      map['wire_kind'] = Variable<String>(wireKind.value);
    }
    if (senderId.present) {
      map['sender_id'] = Variable<String>(senderId.value);
    }
    if (replyTo.present) {
      map['reply_to'] = Variable<String>(replyTo.value);
    }
    if (editedAt.present) {
      map['edited_at'] = Variable<int>(editedAt.value);
    }
    if (starred.present) {
      map['starred'] = Variable<bool>(starred.value);
    }
    if (forwarded.present) {
      map['forwarded'] = Variable<bool>(forwarded.value);
    }
    if (expiresAt.present) {
      map['expires_at'] = Variable<int>(expiresAt.value);
    }
    if (preview.present) {
      map['preview'] = Variable<String>(preview.value);
    }
    if (deliveredAt.present) {
      map['delivered_at'] = Variable<int>(deliveredAt.value);
    }
    if (readAt.present) {
      map['read_at'] = Variable<int>(readAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessagesCompanion(')
          ..write('id: $id, ')
          ..write('chatId: $chatId, ')
          ..write('fromMe: $fromMe, ')
          ..write('body: $body, ')
          ..write('kind: $kind, ')
          ..write('ts: $ts, ')
          ..write('serverTs: $serverTs, ')
          ..write('status: $status, ')
          ..write('readByMe: $readByMe, ')
          ..write('readReceiptSent: $readReceiptSent, ')
          ..write('wire: $wire, ')
          ..write('wireKind: $wireKind, ')
          ..write('senderId: $senderId, ')
          ..write('replyTo: $replyTo, ')
          ..write('editedAt: $editedAt, ')
          ..write('starred: $starred, ')
          ..write('forwarded: $forwarded, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('preview: $preview, ')
          ..write('deliveredAt: $deliveredAt, ')
          ..write('readAt: $readAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SignalKvTable extends SignalKv
    with TableInfo<$SignalKvTable, SignalKvData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SignalKvTable(this.attachedDatabase, [this._alias]);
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
  late final GeneratedColumn<Uint8List> value = GeneratedColumn<Uint8List>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'signal_kv';
  @override
  VerificationContext validateIntegrity(
    Insertable<SignalKvData> instance, {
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
  SignalKvData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SignalKvData(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SignalKvTable createAlias(String alias) {
    return $SignalKvTable(attachedDatabase, alias);
  }
}

class SignalKvData extends DataClass implements Insertable<SignalKvData> {
  final String key;
  final Uint8List value;
  const SignalKvData({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<Uint8List>(value);
    return map;
  }

  SignalKvCompanion toCompanion(bool nullToAbsent) {
    return SignalKvCompanion(key: Value(key), value: Value(value));
  }

  factory SignalKvData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SignalKvData(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<Uint8List>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<Uint8List>(value),
    };
  }

  SignalKvData copyWith({String? key, Uint8List? value}) =>
      SignalKvData(key: key ?? this.key, value: value ?? this.value);
  SignalKvData copyWithCompanion(SignalKvCompanion data) {
    return SignalKvData(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SignalKvData(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, $driftBlobEquality.hash(value));
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SignalKvData &&
          other.key == this.key &&
          $driftBlobEquality.equals(other.value, this.value));
}

class SignalKvCompanion extends UpdateCompanion<SignalKvData> {
  final Value<String> key;
  final Value<Uint8List> value;
  final Value<int> rowid;
  const SignalKvCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SignalKvCompanion.insert({
    required String key,
    required Uint8List value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SignalKvData> custom({
    Expression<String>? key,
    Expression<Uint8List>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SignalKvCompanion copyWith({
    Value<String>? key,
    Value<Uint8List>? value,
    Value<int>? rowid,
  }) {
    return SignalKvCompanion(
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
      map['value'] = Variable<Uint8List>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SignalKvCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SignalPreKeysTable extends SignalPreKeys
    with TableInfo<$SignalPreKeysTable, SignalPreKey> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SignalPreKeysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recordMeta = const VerificationMeta('record');
  @override
  late final GeneratedColumn<Uint8List> record = GeneratedColumn<Uint8List>(
    'record',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, record];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'signal_pre_keys';
  @override
  VerificationContext validateIntegrity(
    Insertable<SignalPreKey> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('record')) {
      context.handle(
        _recordMeta,
        record.isAcceptableOrUnknown(data['record']!, _recordMeta),
      );
    } else if (isInserting) {
      context.missing(_recordMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SignalPreKey map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SignalPreKey(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      record: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}record'],
      )!,
    );
  }

  @override
  $SignalPreKeysTable createAlias(String alias) {
    return $SignalPreKeysTable(attachedDatabase, alias);
  }
}

class SignalPreKey extends DataClass implements Insertable<SignalPreKey> {
  final int id;
  final Uint8List record;
  const SignalPreKey({required this.id, required this.record});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['record'] = Variable<Uint8List>(record);
    return map;
  }

  SignalPreKeysCompanion toCompanion(bool nullToAbsent) {
    return SignalPreKeysCompanion(id: Value(id), record: Value(record));
  }

  factory SignalPreKey.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SignalPreKey(
      id: serializer.fromJson<int>(json['id']),
      record: serializer.fromJson<Uint8List>(json['record']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'record': serializer.toJson<Uint8List>(record),
    };
  }

  SignalPreKey copyWith({int? id, Uint8List? record}) =>
      SignalPreKey(id: id ?? this.id, record: record ?? this.record);
  SignalPreKey copyWithCompanion(SignalPreKeysCompanion data) {
    return SignalPreKey(
      id: data.id.present ? data.id.value : this.id,
      record: data.record.present ? data.record.value : this.record,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SignalPreKey(')
          ..write('id: $id, ')
          ..write('record: $record')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, $driftBlobEquality.hash(record));
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SignalPreKey &&
          other.id == this.id &&
          $driftBlobEquality.equals(other.record, this.record));
}

class SignalPreKeysCompanion extends UpdateCompanion<SignalPreKey> {
  final Value<int> id;
  final Value<Uint8List> record;
  const SignalPreKeysCompanion({
    this.id = const Value.absent(),
    this.record = const Value.absent(),
  });
  SignalPreKeysCompanion.insert({
    this.id = const Value.absent(),
    required Uint8List record,
  }) : record = Value(record);
  static Insertable<SignalPreKey> custom({
    Expression<int>? id,
    Expression<Uint8List>? record,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (record != null) 'record': record,
    });
  }

  SignalPreKeysCompanion copyWith({Value<int>? id, Value<Uint8List>? record}) {
    return SignalPreKeysCompanion(
      id: id ?? this.id,
      record: record ?? this.record,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (record.present) {
      map['record'] = Variable<Uint8List>(record.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SignalPreKeysCompanion(')
          ..write('id: $id, ')
          ..write('record: $record')
          ..write(')'))
        .toString();
  }
}

class $SignalSignedPreKeysTable extends SignalSignedPreKeys
    with TableInfo<$SignalSignedPreKeysTable, SignalSignedPreKey> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SignalSignedPreKeysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recordMeta = const VerificationMeta('record');
  @override
  late final GeneratedColumn<Uint8List> record = GeneratedColumn<Uint8List>(
    'record',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, record];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'signal_signed_pre_keys';
  @override
  VerificationContext validateIntegrity(
    Insertable<SignalSignedPreKey> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('record')) {
      context.handle(
        _recordMeta,
        record.isAcceptableOrUnknown(data['record']!, _recordMeta),
      );
    } else if (isInserting) {
      context.missing(_recordMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SignalSignedPreKey map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SignalSignedPreKey(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      record: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}record'],
      )!,
    );
  }

  @override
  $SignalSignedPreKeysTable createAlias(String alias) {
    return $SignalSignedPreKeysTable(attachedDatabase, alias);
  }
}

class SignalSignedPreKey extends DataClass
    implements Insertable<SignalSignedPreKey> {
  final int id;
  final Uint8List record;
  const SignalSignedPreKey({required this.id, required this.record});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['record'] = Variable<Uint8List>(record);
    return map;
  }

  SignalSignedPreKeysCompanion toCompanion(bool nullToAbsent) {
    return SignalSignedPreKeysCompanion(id: Value(id), record: Value(record));
  }

  factory SignalSignedPreKey.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SignalSignedPreKey(
      id: serializer.fromJson<int>(json['id']),
      record: serializer.fromJson<Uint8List>(json['record']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'record': serializer.toJson<Uint8List>(record),
    };
  }

  SignalSignedPreKey copyWith({int? id, Uint8List? record}) =>
      SignalSignedPreKey(id: id ?? this.id, record: record ?? this.record);
  SignalSignedPreKey copyWithCompanion(SignalSignedPreKeysCompanion data) {
    return SignalSignedPreKey(
      id: data.id.present ? data.id.value : this.id,
      record: data.record.present ? data.record.value : this.record,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SignalSignedPreKey(')
          ..write('id: $id, ')
          ..write('record: $record')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, $driftBlobEquality.hash(record));
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SignalSignedPreKey &&
          other.id == this.id &&
          $driftBlobEquality.equals(other.record, this.record));
}

class SignalSignedPreKeysCompanion extends UpdateCompanion<SignalSignedPreKey> {
  final Value<int> id;
  final Value<Uint8List> record;
  const SignalSignedPreKeysCompanion({
    this.id = const Value.absent(),
    this.record = const Value.absent(),
  });
  SignalSignedPreKeysCompanion.insert({
    this.id = const Value.absent(),
    required Uint8List record,
  }) : record = Value(record);
  static Insertable<SignalSignedPreKey> custom({
    Expression<int>? id,
    Expression<Uint8List>? record,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (record != null) 'record': record,
    });
  }

  SignalSignedPreKeysCompanion copyWith({
    Value<int>? id,
    Value<Uint8List>? record,
  }) {
    return SignalSignedPreKeysCompanion(
      id: id ?? this.id,
      record: record ?? this.record,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (record.present) {
      map['record'] = Variable<Uint8List>(record.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SignalSignedPreKeysCompanion(')
          ..write('id: $id, ')
          ..write('record: $record')
          ..write(')'))
        .toString();
  }
}

class $SignalSessionsTable extends SignalSessions
    with TableInfo<$SignalSessionsTable, SignalSession> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SignalSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _addressMeta = const VerificationMeta(
    'address',
  );
  @override
  late final GeneratedColumn<String> address = GeneratedColumn<String>(
    'address',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _recordMeta = const VerificationMeta('record');
  @override
  late final GeneratedColumn<Uint8List> record = GeneratedColumn<Uint8List>(
    'record',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [address, record];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'signal_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<SignalSession> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('address')) {
      context.handle(
        _addressMeta,
        address.isAcceptableOrUnknown(data['address']!, _addressMeta),
      );
    } else if (isInserting) {
      context.missing(_addressMeta);
    }
    if (data.containsKey('record')) {
      context.handle(
        _recordMeta,
        record.isAcceptableOrUnknown(data['record']!, _recordMeta),
      );
    } else if (isInserting) {
      context.missing(_recordMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {address};
  @override
  SignalSession map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SignalSession(
      address: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}address'],
      )!,
      record: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}record'],
      )!,
    );
  }

  @override
  $SignalSessionsTable createAlias(String alias) {
    return $SignalSessionsTable(attachedDatabase, alias);
  }
}

class SignalSession extends DataClass implements Insertable<SignalSession> {
  final String address;
  final Uint8List record;
  const SignalSession({required this.address, required this.record});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['address'] = Variable<String>(address);
    map['record'] = Variable<Uint8List>(record);
    return map;
  }

  SignalSessionsCompanion toCompanion(bool nullToAbsent) {
    return SignalSessionsCompanion(
      address: Value(address),
      record: Value(record),
    );
  }

  factory SignalSession.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SignalSession(
      address: serializer.fromJson<String>(json['address']),
      record: serializer.fromJson<Uint8List>(json['record']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'address': serializer.toJson<String>(address),
      'record': serializer.toJson<Uint8List>(record),
    };
  }

  SignalSession copyWith({String? address, Uint8List? record}) => SignalSession(
    address: address ?? this.address,
    record: record ?? this.record,
  );
  SignalSession copyWithCompanion(SignalSessionsCompanion data) {
    return SignalSession(
      address: data.address.present ? data.address.value : this.address,
      record: data.record.present ? data.record.value : this.record,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SignalSession(')
          ..write('address: $address, ')
          ..write('record: $record')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(address, $driftBlobEquality.hash(record));
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SignalSession &&
          other.address == this.address &&
          $driftBlobEquality.equals(other.record, this.record));
}

class SignalSessionsCompanion extends UpdateCompanion<SignalSession> {
  final Value<String> address;
  final Value<Uint8List> record;
  final Value<int> rowid;
  const SignalSessionsCompanion({
    this.address = const Value.absent(),
    this.record = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SignalSessionsCompanion.insert({
    required String address,
    required Uint8List record,
    this.rowid = const Value.absent(),
  }) : address = Value(address),
       record = Value(record);
  static Insertable<SignalSession> custom({
    Expression<String>? address,
    Expression<Uint8List>? record,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (address != null) 'address': address,
      if (record != null) 'record': record,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SignalSessionsCompanion copyWith({
    Value<String>? address,
    Value<Uint8List>? record,
    Value<int>? rowid,
  }) {
    return SignalSessionsCompanion(
      address: address ?? this.address,
      record: record ?? this.record,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (address.present) {
      map['address'] = Variable<String>(address.value);
    }
    if (record.present) {
      map['record'] = Variable<Uint8List>(record.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SignalSessionsCompanion(')
          ..write('address: $address, ')
          ..write('record: $record, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SignalIdentitiesTable extends SignalIdentities
    with TableInfo<$SignalIdentitiesTable, SignalIdentity> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SignalIdentitiesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _addressMeta = const VerificationMeta(
    'address',
  );
  @override
  late final GeneratedColumn<String> address = GeneratedColumn<String>(
    'address',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _identityKeyMeta = const VerificationMeta(
    'identityKey',
  );
  @override
  late final GeneratedColumn<Uint8List> identityKey =
      GeneratedColumn<Uint8List>(
        'identity_key',
        aliasedName,
        false,
        type: DriftSqlType.blob,
        requiredDuringInsert: true,
      );
  @override
  List<GeneratedColumn> get $columns => [address, identityKey];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'signal_identities';
  @override
  VerificationContext validateIntegrity(
    Insertable<SignalIdentity> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('address')) {
      context.handle(
        _addressMeta,
        address.isAcceptableOrUnknown(data['address']!, _addressMeta),
      );
    } else if (isInserting) {
      context.missing(_addressMeta);
    }
    if (data.containsKey('identity_key')) {
      context.handle(
        _identityKeyMeta,
        identityKey.isAcceptableOrUnknown(
          data['identity_key']!,
          _identityKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_identityKeyMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {address};
  @override
  SignalIdentity map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SignalIdentity(
      address: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}address'],
      )!,
      identityKey: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}identity_key'],
      )!,
    );
  }

  @override
  $SignalIdentitiesTable createAlias(String alias) {
    return $SignalIdentitiesTable(attachedDatabase, alias);
  }
}

class SignalIdentity extends DataClass implements Insertable<SignalIdentity> {
  final String address;
  final Uint8List identityKey;
  const SignalIdentity({required this.address, required this.identityKey});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['address'] = Variable<String>(address);
    map['identity_key'] = Variable<Uint8List>(identityKey);
    return map;
  }

  SignalIdentitiesCompanion toCompanion(bool nullToAbsent) {
    return SignalIdentitiesCompanion(
      address: Value(address),
      identityKey: Value(identityKey),
    );
  }

  factory SignalIdentity.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SignalIdentity(
      address: serializer.fromJson<String>(json['address']),
      identityKey: serializer.fromJson<Uint8List>(json['identityKey']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'address': serializer.toJson<String>(address),
      'identityKey': serializer.toJson<Uint8List>(identityKey),
    };
  }

  SignalIdentity copyWith({String? address, Uint8List? identityKey}) =>
      SignalIdentity(
        address: address ?? this.address,
        identityKey: identityKey ?? this.identityKey,
      );
  SignalIdentity copyWithCompanion(SignalIdentitiesCompanion data) {
    return SignalIdentity(
      address: data.address.present ? data.address.value : this.address,
      identityKey: data.identityKey.present
          ? data.identityKey.value
          : this.identityKey,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SignalIdentity(')
          ..write('address: $address, ')
          ..write('identityKey: $identityKey')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(address, $driftBlobEquality.hash(identityKey));
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SignalIdentity &&
          other.address == this.address &&
          $driftBlobEquality.equals(other.identityKey, this.identityKey));
}

class SignalIdentitiesCompanion extends UpdateCompanion<SignalIdentity> {
  final Value<String> address;
  final Value<Uint8List> identityKey;
  final Value<int> rowid;
  const SignalIdentitiesCompanion({
    this.address = const Value.absent(),
    this.identityKey = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SignalIdentitiesCompanion.insert({
    required String address,
    required Uint8List identityKey,
    this.rowid = const Value.absent(),
  }) : address = Value(address),
       identityKey = Value(identityKey);
  static Insertable<SignalIdentity> custom({
    Expression<String>? address,
    Expression<Uint8List>? identityKey,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (address != null) 'address': address,
      if (identityKey != null) 'identity_key': identityKey,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SignalIdentitiesCompanion copyWith({
    Value<String>? address,
    Value<Uint8List>? identityKey,
    Value<int>? rowid,
  }) {
    return SignalIdentitiesCompanion(
      address: address ?? this.address,
      identityKey: identityKey ?? this.identityKey,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (address.present) {
      map['address'] = Variable<String>(address.value);
    }
    if (identityKey.present) {
      map['identity_key'] = Variable<Uint8List>(identityKey.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SignalIdentitiesCompanion(')
          ..write('address: $address, ')
          ..write('identityKey: $identityKey, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MediaCacheTable extends MediaCache
    with TableInfo<$MediaCacheTable, MediaCacheData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MediaCacheTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mimeMeta = const VerificationMeta('mime');
  @override
  late final GeneratedColumn<String> mime = GeneratedColumn<String>(
    'mime',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bytesMeta = const VerificationMeta('bytes');
  @override
  late final GeneratedColumn<Uint8List> bytes = GeneratedColumn<Uint8List>(
    'bytes',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, mime, bytes];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'media_cache';
  @override
  VerificationContext validateIntegrity(
    Insertable<MediaCacheData> instance, {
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
    if (data.containsKey('mime')) {
      context.handle(
        _mimeMeta,
        mime.isAcceptableOrUnknown(data['mime']!, _mimeMeta),
      );
    } else if (isInserting) {
      context.missing(_mimeMeta);
    }
    if (data.containsKey('bytes')) {
      context.handle(
        _bytesMeta,
        bytes.isAcceptableOrUnknown(data['bytes']!, _bytesMeta),
      );
    } else if (isInserting) {
      context.missing(_bytesMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  MediaCacheData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MediaCacheData(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      mime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime'],
      )!,
      bytes: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}bytes'],
      )!,
    );
  }

  @override
  $MediaCacheTable createAlias(String alias) {
    return $MediaCacheTable(attachedDatabase, alias);
  }
}

class MediaCacheData extends DataClass implements Insertable<MediaCacheData> {
  final String key;
  final String mime;
  final Uint8List bytes;
  const MediaCacheData({
    required this.key,
    required this.mime,
    required this.bytes,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['mime'] = Variable<String>(mime);
    map['bytes'] = Variable<Uint8List>(bytes);
    return map;
  }

  MediaCacheCompanion toCompanion(bool nullToAbsent) {
    return MediaCacheCompanion(
      key: Value(key),
      mime: Value(mime),
      bytes: Value(bytes),
    );
  }

  factory MediaCacheData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MediaCacheData(
      key: serializer.fromJson<String>(json['key']),
      mime: serializer.fromJson<String>(json['mime']),
      bytes: serializer.fromJson<Uint8List>(json['bytes']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'mime': serializer.toJson<String>(mime),
      'bytes': serializer.toJson<Uint8List>(bytes),
    };
  }

  MediaCacheData copyWith({String? key, String? mime, Uint8List? bytes}) =>
      MediaCacheData(
        key: key ?? this.key,
        mime: mime ?? this.mime,
        bytes: bytes ?? this.bytes,
      );
  MediaCacheData copyWithCompanion(MediaCacheCompanion data) {
    return MediaCacheData(
      key: data.key.present ? data.key.value : this.key,
      mime: data.mime.present ? data.mime.value : this.mime,
      bytes: data.bytes.present ? data.bytes.value : this.bytes,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MediaCacheData(')
          ..write('key: $key, ')
          ..write('mime: $mime, ')
          ..write('bytes: $bytes')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, mime, $driftBlobEquality.hash(bytes));
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MediaCacheData &&
          other.key == this.key &&
          other.mime == this.mime &&
          $driftBlobEquality.equals(other.bytes, this.bytes));
}

class MediaCacheCompanion extends UpdateCompanion<MediaCacheData> {
  final Value<String> key;
  final Value<String> mime;
  final Value<Uint8List> bytes;
  final Value<int> rowid;
  const MediaCacheCompanion({
    this.key = const Value.absent(),
    this.mime = const Value.absent(),
    this.bytes = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MediaCacheCompanion.insert({
    required String key,
    required String mime,
    required Uint8List bytes,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       mime = Value(mime),
       bytes = Value(bytes);
  static Insertable<MediaCacheData> custom({
    Expression<String>? key,
    Expression<String>? mime,
    Expression<Uint8List>? bytes,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (mime != null) 'mime': mime,
      if (bytes != null) 'bytes': bytes,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MediaCacheCompanion copyWith({
    Value<String>? key,
    Value<String>? mime,
    Value<Uint8List>? bytes,
    Value<int>? rowid,
  }) {
    return MediaCacheCompanion(
      key: key ?? this.key,
      mime: mime ?? this.mime,
      bytes: bytes ?? this.bytes,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (mime.present) {
      map['mime'] = Variable<String>(mime.value);
    }
    if (bytes.present) {
      map['bytes'] = Variable<Uint8List>(bytes.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MediaCacheCompanion(')
          ..write('key: $key, ')
          ..write('mime: $mime, ')
          ..write('bytes: $bytes, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GroupsTable extends Groups with TableInfo<$GroupsTable, Group> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GroupsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _adminsMeta = const VerificationMeta('admins');
  @override
  late final GeneratedColumn<String> admins = GeneratedColumn<String>(
    'admins',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _photoMeta = const VerificationMeta('photo');
  @override
  late final GeneratedColumn<String> photo = GeneratedColumn<String>(
    'photo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _permsMeta = const VerificationMeta('perms');
  @override
  late final GeneratedColumn<String> perms = GeneratedColumn<String>(
    'perms',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _inviteMeta = const VerificationMeta('invite');
  @override
  late final GeneratedColumn<String> invite = GeneratedColumn<String>(
    'invite',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    createdBy,
    createdAt,
    admins,
    description,
    photo,
    perms,
    invite,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'groups';
  @override
  VerificationContext validateIntegrity(
    Insertable<Group> instance, {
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
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('admins')) {
      context.handle(
        _adminsMeta,
        admins.isAcceptableOrUnknown(data['admins']!, _adminsMeta),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('photo')) {
      context.handle(
        _photoMeta,
        photo.isAcceptableOrUnknown(data['photo']!, _photoMeta),
      );
    }
    if (data.containsKey('perms')) {
      context.handle(
        _permsMeta,
        perms.isAcceptableOrUnknown(data['perms']!, _permsMeta),
      );
    }
    if (data.containsKey('invite')) {
      context.handle(
        _inviteMeta,
        invite.isAcceptableOrUnknown(data['invite']!, _inviteMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Group map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Group(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      admins: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}admins'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      photo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo'],
      )!,
      perms: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}perms'],
      )!,
      invite: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}invite'],
      )!,
    );
  }

  @override
  $GroupsTable createAlias(String alias) {
    return $GroupsTable(attachedDatabase, alias);
  }
}

class Group extends DataClass implements Insertable<Group> {
  final String id;
  final String name;
  final String createdBy;
  final int createdAt;
  final String admins;
  final String description;
  final String photo;
  final String perms;
  final String invite;
  const Group({
    required this.id,
    required this.name,
    required this.createdBy,
    required this.createdAt,
    required this.admins,
    required this.description,
    required this.photo,
    required this.perms,
    required this.invite,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['created_by'] = Variable<String>(createdBy);
    map['created_at'] = Variable<int>(createdAt);
    map['admins'] = Variable<String>(admins);
    map['description'] = Variable<String>(description);
    map['photo'] = Variable<String>(photo);
    map['perms'] = Variable<String>(perms);
    map['invite'] = Variable<String>(invite);
    return map;
  }

  GroupsCompanion toCompanion(bool nullToAbsent) {
    return GroupsCompanion(
      id: Value(id),
      name: Value(name),
      createdBy: Value(createdBy),
      createdAt: Value(createdAt),
      admins: Value(admins),
      description: Value(description),
      photo: Value(photo),
      perms: Value(perms),
      invite: Value(invite),
    );
  }

  factory Group.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Group(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      admins: serializer.fromJson<String>(json['admins']),
      description: serializer.fromJson<String>(json['description']),
      photo: serializer.fromJson<String>(json['photo']),
      perms: serializer.fromJson<String>(json['perms']),
      invite: serializer.fromJson<String>(json['invite']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'createdBy': serializer.toJson<String>(createdBy),
      'createdAt': serializer.toJson<int>(createdAt),
      'admins': serializer.toJson<String>(admins),
      'description': serializer.toJson<String>(description),
      'photo': serializer.toJson<String>(photo),
      'perms': serializer.toJson<String>(perms),
      'invite': serializer.toJson<String>(invite),
    };
  }

  Group copyWith({
    String? id,
    String? name,
    String? createdBy,
    int? createdAt,
    String? admins,
    String? description,
    String? photo,
    String? perms,
    String? invite,
  }) => Group(
    id: id ?? this.id,
    name: name ?? this.name,
    createdBy: createdBy ?? this.createdBy,
    createdAt: createdAt ?? this.createdAt,
    admins: admins ?? this.admins,
    description: description ?? this.description,
    photo: photo ?? this.photo,
    perms: perms ?? this.perms,
    invite: invite ?? this.invite,
  );
  Group copyWithCompanion(GroupsCompanion data) {
    return Group(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      admins: data.admins.present ? data.admins.value : this.admins,
      description: data.description.present
          ? data.description.value
          : this.description,
      photo: data.photo.present ? data.photo.value : this.photo,
      perms: data.perms.present ? data.perms.value : this.perms,
      invite: data.invite.present ? data.invite.value : this.invite,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Group(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('createdBy: $createdBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('admins: $admins, ')
          ..write('description: $description, ')
          ..write('photo: $photo, ')
          ..write('perms: $perms, ')
          ..write('invite: $invite')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    createdBy,
    createdAt,
    admins,
    description,
    photo,
    perms,
    invite,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Group &&
          other.id == this.id &&
          other.name == this.name &&
          other.createdBy == this.createdBy &&
          other.createdAt == this.createdAt &&
          other.admins == this.admins &&
          other.description == this.description &&
          other.photo == this.photo &&
          other.perms == this.perms &&
          other.invite == this.invite);
}

class GroupsCompanion extends UpdateCompanion<Group> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> createdBy;
  final Value<int> createdAt;
  final Value<String> admins;
  final Value<String> description;
  final Value<String> photo;
  final Value<String> perms;
  final Value<String> invite;
  final Value<int> rowid;
  const GroupsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.admins = const Value.absent(),
    this.description = const Value.absent(),
    this.photo = const Value.absent(),
    this.perms = const Value.absent(),
    this.invite = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GroupsCompanion.insert({
    required String id,
    required String name,
    required String createdBy,
    required int createdAt,
    this.admins = const Value.absent(),
    this.description = const Value.absent(),
    this.photo = const Value.absent(),
    this.perms = const Value.absent(),
    this.invite = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdBy = Value(createdBy),
       createdAt = Value(createdAt);
  static Insertable<Group> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? createdBy,
    Expression<int>? createdAt,
    Expression<String>? admins,
    Expression<String>? description,
    Expression<String>? photo,
    Expression<String>? perms,
    Expression<String>? invite,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (createdBy != null) 'created_by': createdBy,
      if (createdAt != null) 'created_at': createdAt,
      if (admins != null) 'admins': admins,
      if (description != null) 'description': description,
      if (photo != null) 'photo': photo,
      if (perms != null) 'perms': perms,
      if (invite != null) 'invite': invite,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GroupsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? createdBy,
    Value<int>? createdAt,
    Value<String>? admins,
    Value<String>? description,
    Value<String>? photo,
    Value<String>? perms,
    Value<String>? invite,
    Value<int>? rowid,
  }) {
    return GroupsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      admins: admins ?? this.admins,
      description: description ?? this.description,
      photo: photo ?? this.photo,
      perms: perms ?? this.perms,
      invite: invite ?? this.invite,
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
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (admins.present) {
      map['admins'] = Variable<String>(admins.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (photo.present) {
      map['photo'] = Variable<String>(photo.value);
    }
    if (perms.present) {
      map['perms'] = Variable<String>(perms.value);
    }
    if (invite.present) {
      map['invite'] = Variable<String>(invite.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GroupsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('createdBy: $createdBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('admins: $admins, ')
          ..write('description: $description, ')
          ..write('photo: $photo, ')
          ..write('perms: $perms, ')
          ..write('invite: $invite, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GroupMembersTable extends GroupMembers
    with TableInfo<$GroupMembersTable, GroupMember> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GroupMembersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [groupId, userId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'group_members';
  @override
  VerificationContext validateIntegrity(
    Insertable<GroupMember> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    } else if (isInserting) {
      context.missing(_groupIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {groupId, userId};
  @override
  GroupMember map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GroupMember(
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
    );
  }

  @override
  $GroupMembersTable createAlias(String alias) {
    return $GroupMembersTable(attachedDatabase, alias);
  }
}

class GroupMember extends DataClass implements Insertable<GroupMember> {
  final String groupId;
  final String userId;
  const GroupMember({required this.groupId, required this.userId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['group_id'] = Variable<String>(groupId);
    map['user_id'] = Variable<String>(userId);
    return map;
  }

  GroupMembersCompanion toCompanion(bool nullToAbsent) {
    return GroupMembersCompanion(
      groupId: Value(groupId),
      userId: Value(userId),
    );
  }

  factory GroupMember.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GroupMember(
      groupId: serializer.fromJson<String>(json['groupId']),
      userId: serializer.fromJson<String>(json['userId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'groupId': serializer.toJson<String>(groupId),
      'userId': serializer.toJson<String>(userId),
    };
  }

  GroupMember copyWith({String? groupId, String? userId}) => GroupMember(
    groupId: groupId ?? this.groupId,
    userId: userId ?? this.userId,
  );
  GroupMember copyWithCompanion(GroupMembersCompanion data) {
    return GroupMember(
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      userId: data.userId.present ? data.userId.value : this.userId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GroupMember(')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(groupId, userId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GroupMember &&
          other.groupId == this.groupId &&
          other.userId == this.userId);
}

class GroupMembersCompanion extends UpdateCompanion<GroupMember> {
  final Value<String> groupId;
  final Value<String> userId;
  final Value<int> rowid;
  const GroupMembersCompanion({
    this.groupId = const Value.absent(),
    this.userId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GroupMembersCompanion.insert({
    required String groupId,
    required String userId,
    this.rowid = const Value.absent(),
  }) : groupId = Value(groupId),
       userId = Value(userId);
  static Insertable<GroupMember> custom({
    Expression<String>? groupId,
    Expression<String>? userId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (groupId != null) 'group_id': groupId,
      if (userId != null) 'user_id': userId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GroupMembersCompanion copyWith({
    Value<String>? groupId,
    Value<String>? userId,
    Value<int>? rowid,
  }) {
    return GroupMembersCompanion(
      groupId: groupId ?? this.groupId,
      userId: userId ?? this.userId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GroupMembersCompanion(')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GroupReceiptsTable extends GroupReceipts
    with TableInfo<$GroupReceiptsTable, GroupReceipt> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GroupReceiptsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<int> status = GeneratedColumn<int>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deliveredAtMeta = const VerificationMeta(
    'deliveredAt',
  );
  @override
  late final GeneratedColumn<int> deliveredAt = GeneratedColumn<int>(
    'delivered_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _readAtMeta = const VerificationMeta('readAt');
  @override
  late final GeneratedColumn<int> readAt = GeneratedColumn<int>(
    'read_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    messageId,
    userId,
    status,
    deliveredAt,
    readAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'group_receipts';
  @override
  VerificationContext validateIntegrity(
    Insertable<GroupReceipt> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_messageIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('delivered_at')) {
      context.handle(
        _deliveredAtMeta,
        deliveredAt.isAcceptableOrUnknown(
          data['delivered_at']!,
          _deliveredAtMeta,
        ),
      );
    }
    if (data.containsKey('read_at')) {
      context.handle(
        _readAtMeta,
        readAt.isAcceptableOrUnknown(data['read_at']!, _readAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {messageId, userId};
  @override
  GroupReceipt map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GroupReceipt(
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}status'],
      )!,
      deliveredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delivered_at'],
      ),
      readAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}read_at'],
      ),
    );
  }

  @override
  $GroupReceiptsTable createAlias(String alias) {
    return $GroupReceiptsTable(attachedDatabase, alias);
  }
}

class GroupReceipt extends DataClass implements Insertable<GroupReceipt> {
  final String messageId;
  final String userId;
  final int status;
  final int? deliveredAt;
  final int? readAt;
  const GroupReceipt({
    required this.messageId,
    required this.userId,
    required this.status,
    this.deliveredAt,
    this.readAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['message_id'] = Variable<String>(messageId);
    map['user_id'] = Variable<String>(userId);
    map['status'] = Variable<int>(status);
    if (!nullToAbsent || deliveredAt != null) {
      map['delivered_at'] = Variable<int>(deliveredAt);
    }
    if (!nullToAbsent || readAt != null) {
      map['read_at'] = Variable<int>(readAt);
    }
    return map;
  }

  GroupReceiptsCompanion toCompanion(bool nullToAbsent) {
    return GroupReceiptsCompanion(
      messageId: Value(messageId),
      userId: Value(userId),
      status: Value(status),
      deliveredAt: deliveredAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deliveredAt),
      readAt: readAt == null && nullToAbsent
          ? const Value.absent()
          : Value(readAt),
    );
  }

  factory GroupReceipt.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GroupReceipt(
      messageId: serializer.fromJson<String>(json['messageId']),
      userId: serializer.fromJson<String>(json['userId']),
      status: serializer.fromJson<int>(json['status']),
      deliveredAt: serializer.fromJson<int?>(json['deliveredAt']),
      readAt: serializer.fromJson<int?>(json['readAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'messageId': serializer.toJson<String>(messageId),
      'userId': serializer.toJson<String>(userId),
      'status': serializer.toJson<int>(status),
      'deliveredAt': serializer.toJson<int?>(deliveredAt),
      'readAt': serializer.toJson<int?>(readAt),
    };
  }

  GroupReceipt copyWith({
    String? messageId,
    String? userId,
    int? status,
    Value<int?> deliveredAt = const Value.absent(),
    Value<int?> readAt = const Value.absent(),
  }) => GroupReceipt(
    messageId: messageId ?? this.messageId,
    userId: userId ?? this.userId,
    status: status ?? this.status,
    deliveredAt: deliveredAt.present ? deliveredAt.value : this.deliveredAt,
    readAt: readAt.present ? readAt.value : this.readAt,
  );
  GroupReceipt copyWithCompanion(GroupReceiptsCompanion data) {
    return GroupReceipt(
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      userId: data.userId.present ? data.userId.value : this.userId,
      status: data.status.present ? data.status.value : this.status,
      deliveredAt: data.deliveredAt.present
          ? data.deliveredAt.value
          : this.deliveredAt,
      readAt: data.readAt.present ? data.readAt.value : this.readAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GroupReceipt(')
          ..write('messageId: $messageId, ')
          ..write('userId: $userId, ')
          ..write('status: $status, ')
          ..write('deliveredAt: $deliveredAt, ')
          ..write('readAt: $readAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(messageId, userId, status, deliveredAt, readAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GroupReceipt &&
          other.messageId == this.messageId &&
          other.userId == this.userId &&
          other.status == this.status &&
          other.deliveredAt == this.deliveredAt &&
          other.readAt == this.readAt);
}

class GroupReceiptsCompanion extends UpdateCompanion<GroupReceipt> {
  final Value<String> messageId;
  final Value<String> userId;
  final Value<int> status;
  final Value<int?> deliveredAt;
  final Value<int?> readAt;
  final Value<int> rowid;
  const GroupReceiptsCompanion({
    this.messageId = const Value.absent(),
    this.userId = const Value.absent(),
    this.status = const Value.absent(),
    this.deliveredAt = const Value.absent(),
    this.readAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GroupReceiptsCompanion.insert({
    required String messageId,
    required String userId,
    required int status,
    this.deliveredAt = const Value.absent(),
    this.readAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : messageId = Value(messageId),
       userId = Value(userId),
       status = Value(status);
  static Insertable<GroupReceipt> custom({
    Expression<String>? messageId,
    Expression<String>? userId,
    Expression<int>? status,
    Expression<int>? deliveredAt,
    Expression<int>? readAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (messageId != null) 'message_id': messageId,
      if (userId != null) 'user_id': userId,
      if (status != null) 'status': status,
      if (deliveredAt != null) 'delivered_at': deliveredAt,
      if (readAt != null) 'read_at': readAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GroupReceiptsCompanion copyWith({
    Value<String>? messageId,
    Value<String>? userId,
    Value<int>? status,
    Value<int?>? deliveredAt,
    Value<int?>? readAt,
    Value<int>? rowid,
  }) {
    return GroupReceiptsCompanion(
      messageId: messageId ?? this.messageId,
      userId: userId ?? this.userId,
      status: status ?? this.status,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      readAt: readAt ?? this.readAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (status.present) {
      map['status'] = Variable<int>(status.value);
    }
    if (deliveredAt.present) {
      map['delivered_at'] = Variable<int>(deliveredAt.value);
    }
    if (readAt.present) {
      map['read_at'] = Variable<int>(readAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GroupReceiptsCompanion(')
          ..write('messageId: $messageId, ')
          ..write('userId: $userId, ')
          ..write('status: $status, ')
          ..write('deliveredAt: $deliveredAt, ')
          ..write('readAt: $readAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StatusesTable extends Statuses
    with TableInfo<$StatusesTable, StatusUpdate> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StatusesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<int> color = GeneratedColumn<int>(
    'color',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0xFFE63946),
  );
  static const VerificationMeta _tsMeta = const VerificationMeta('ts');
  @override
  late final GeneratedColumn<int> ts = GeneratedColumn<int>(
    'ts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _viewedMeta = const VerificationMeta('viewed');
  @override
  late final GeneratedColumn<bool> viewed = GeneratedColumn<bool>(
    'viewed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("viewed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    kind,
    body,
    color,
    ts,
    viewed,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'statuses';
  @override
  VerificationContext validateIntegrity(
    Insertable<StatusUpdate> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    }
    if (data.containsKey('ts')) {
      context.handle(_tsMeta, ts.isAcceptableOrUnknown(data['ts']!, _tsMeta));
    } else if (isInserting) {
      context.missing(_tsMeta);
    }
    if (data.containsKey('viewed')) {
      context.handle(
        _viewedMeta,
        viewed.isAcceptableOrUnknown(data['viewed']!, _viewedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StatusUpdate map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StatusUpdate(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color'],
      )!,
      ts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ts'],
      )!,
      viewed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}viewed'],
      )!,
    );
  }

  @override
  $StatusesTable createAlias(String alias) {
    return $StatusesTable(attachedDatabase, alias);
  }
}

class StatusUpdate extends DataClass implements Insertable<StatusUpdate> {
  final String id;
  final String userId;
  final String kind;
  final String body;
  final int color;
  final int ts;
  final bool viewed;
  const StatusUpdate({
    required this.id,
    required this.userId,
    required this.kind,
    required this.body,
    required this.color,
    required this.ts,
    required this.viewed,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['user_id'] = Variable<String>(userId);
    map['kind'] = Variable<String>(kind);
    map['body'] = Variable<String>(body);
    map['color'] = Variable<int>(color);
    map['ts'] = Variable<int>(ts);
    map['viewed'] = Variable<bool>(viewed);
    return map;
  }

  StatusesCompanion toCompanion(bool nullToAbsent) {
    return StatusesCompanion(
      id: Value(id),
      userId: Value(userId),
      kind: Value(kind),
      body: Value(body),
      color: Value(color),
      ts: Value(ts),
      viewed: Value(viewed),
    );
  }

  factory StatusUpdate.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StatusUpdate(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String>(json['userId']),
      kind: serializer.fromJson<String>(json['kind']),
      body: serializer.fromJson<String>(json['body']),
      color: serializer.fromJson<int>(json['color']),
      ts: serializer.fromJson<int>(json['ts']),
      viewed: serializer.fromJson<bool>(json['viewed']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'userId': serializer.toJson<String>(userId),
      'kind': serializer.toJson<String>(kind),
      'body': serializer.toJson<String>(body),
      'color': serializer.toJson<int>(color),
      'ts': serializer.toJson<int>(ts),
      'viewed': serializer.toJson<bool>(viewed),
    };
  }

  StatusUpdate copyWith({
    String? id,
    String? userId,
    String? kind,
    String? body,
    int? color,
    int? ts,
    bool? viewed,
  }) => StatusUpdate(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    kind: kind ?? this.kind,
    body: body ?? this.body,
    color: color ?? this.color,
    ts: ts ?? this.ts,
    viewed: viewed ?? this.viewed,
  );
  StatusUpdate copyWithCompanion(StatusesCompanion data) {
    return StatusUpdate(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      kind: data.kind.present ? data.kind.value : this.kind,
      body: data.body.present ? data.body.value : this.body,
      color: data.color.present ? data.color.value : this.color,
      ts: data.ts.present ? data.ts.value : this.ts,
      viewed: data.viewed.present ? data.viewed.value : this.viewed,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StatusUpdate(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('kind: $kind, ')
          ..write('body: $body, ')
          ..write('color: $color, ')
          ..write('ts: $ts, ')
          ..write('viewed: $viewed')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, userId, kind, body, color, ts, viewed);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StatusUpdate &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.kind == this.kind &&
          other.body == this.body &&
          other.color == this.color &&
          other.ts == this.ts &&
          other.viewed == this.viewed);
}

class StatusesCompanion extends UpdateCompanion<StatusUpdate> {
  final Value<String> id;
  final Value<String> userId;
  final Value<String> kind;
  final Value<String> body;
  final Value<int> color;
  final Value<int> ts;
  final Value<bool> viewed;
  final Value<int> rowid;
  const StatusesCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.kind = const Value.absent(),
    this.body = const Value.absent(),
    this.color = const Value.absent(),
    this.ts = const Value.absent(),
    this.viewed = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StatusesCompanion.insert({
    required String id,
    required String userId,
    required String kind,
    required String body,
    this.color = const Value.absent(),
    required int ts,
    this.viewed = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       userId = Value(userId),
       kind = Value(kind),
       body = Value(body),
       ts = Value(ts);
  static Insertable<StatusUpdate> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? kind,
    Expression<String>? body,
    Expression<int>? color,
    Expression<int>? ts,
    Expression<bool>? viewed,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (kind != null) 'kind': kind,
      if (body != null) 'body': body,
      if (color != null) 'color': color,
      if (ts != null) 'ts': ts,
      if (viewed != null) 'viewed': viewed,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StatusesCompanion copyWith({
    Value<String>? id,
    Value<String>? userId,
    Value<String>? kind,
    Value<String>? body,
    Value<int>? color,
    Value<int>? ts,
    Value<bool>? viewed,
    Value<int>? rowid,
  }) {
    return StatusesCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      kind: kind ?? this.kind,
      body: body ?? this.body,
      color: color ?? this.color,
      ts: ts ?? this.ts,
      viewed: viewed ?? this.viewed,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (color.present) {
      map['color'] = Variable<int>(color.value);
    }
    if (ts.present) {
      map['ts'] = Variable<int>(ts.value);
    }
    if (viewed.present) {
      map['viewed'] = Variable<bool>(viewed.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StatusesCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('kind: $kind, ')
          ..write('body: $body, ')
          ..write('color: $color, ')
          ..write('ts: $ts, ')
          ..write('viewed: $viewed, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CallLogTable extends CallLog with TableInfo<$CallLogTable, CallLogData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CallLogTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _peerIdMeta = const VerificationMeta('peerId');
  @override
  late final GeneratedColumn<String> peerId = GeneratedColumn<String>(
    'peer_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _videoMeta = const VerificationMeta('video');
  @override
  late final GeneratedColumn<bool> video = GeneratedColumn<bool>(
    'video',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("video" IN (0, 1))',
    ),
  );
  static const VerificationMeta _outgoingMeta = const VerificationMeta(
    'outgoing',
  );
  @override
  late final GeneratedColumn<bool> outgoing = GeneratedColumn<bool>(
    'outgoing',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("outgoing" IN (0, 1))',
    ),
  );
  static const VerificationMeta _tsMeta = const VerificationMeta('ts');
  @override
  late final GeneratedColumn<int> ts = GeneratedColumn<int>(
    'ts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _secondsMeta = const VerificationMeta(
    'seconds',
  );
  @override
  late final GeneratedColumn<int> seconds = GeneratedColumn<int>(
    'seconds',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _resultMeta = const VerificationMeta('result');
  @override
  late final GeneratedColumn<String> result = GeneratedColumn<String>(
    'result',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    peerId,
    video,
    outgoing,
    ts,
    seconds,
    result,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'call_log';
  @override
  VerificationContext validateIntegrity(
    Insertable<CallLogData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('peer_id')) {
      context.handle(
        _peerIdMeta,
        peerId.isAcceptableOrUnknown(data['peer_id']!, _peerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_peerIdMeta);
    }
    if (data.containsKey('video')) {
      context.handle(
        _videoMeta,
        video.isAcceptableOrUnknown(data['video']!, _videoMeta),
      );
    } else if (isInserting) {
      context.missing(_videoMeta);
    }
    if (data.containsKey('outgoing')) {
      context.handle(
        _outgoingMeta,
        outgoing.isAcceptableOrUnknown(data['outgoing']!, _outgoingMeta),
      );
    } else if (isInserting) {
      context.missing(_outgoingMeta);
    }
    if (data.containsKey('ts')) {
      context.handle(_tsMeta, ts.isAcceptableOrUnknown(data['ts']!, _tsMeta));
    } else if (isInserting) {
      context.missing(_tsMeta);
    }
    if (data.containsKey('seconds')) {
      context.handle(
        _secondsMeta,
        seconds.isAcceptableOrUnknown(data['seconds']!, _secondsMeta),
      );
    }
    if (data.containsKey('result')) {
      context.handle(
        _resultMeta,
        result.isAcceptableOrUnknown(data['result']!, _resultMeta),
      );
    } else if (isInserting) {
      context.missing(_resultMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CallLogData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CallLogData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      peerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}peer_id'],
      )!,
      video: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}video'],
      )!,
      outgoing: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}outgoing'],
      )!,
      ts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ts'],
      )!,
      seconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seconds'],
      )!,
      result: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}result'],
      )!,
    );
  }

  @override
  $CallLogTable createAlias(String alias) {
    return $CallLogTable(attachedDatabase, alias);
  }
}

class CallLogData extends DataClass implements Insertable<CallLogData> {
  final String id;
  final String peerId;
  final bool video;
  final bool outgoing;
  final int ts;
  final int seconds;
  final String result;
  const CallLogData({
    required this.id,
    required this.peerId,
    required this.video,
    required this.outgoing,
    required this.ts,
    required this.seconds,
    required this.result,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['peer_id'] = Variable<String>(peerId);
    map['video'] = Variable<bool>(video);
    map['outgoing'] = Variable<bool>(outgoing);
    map['ts'] = Variable<int>(ts);
    map['seconds'] = Variable<int>(seconds);
    map['result'] = Variable<String>(result);
    return map;
  }

  CallLogCompanion toCompanion(bool nullToAbsent) {
    return CallLogCompanion(
      id: Value(id),
      peerId: Value(peerId),
      video: Value(video),
      outgoing: Value(outgoing),
      ts: Value(ts),
      seconds: Value(seconds),
      result: Value(result),
    );
  }

  factory CallLogData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CallLogData(
      id: serializer.fromJson<String>(json['id']),
      peerId: serializer.fromJson<String>(json['peerId']),
      video: serializer.fromJson<bool>(json['video']),
      outgoing: serializer.fromJson<bool>(json['outgoing']),
      ts: serializer.fromJson<int>(json['ts']),
      seconds: serializer.fromJson<int>(json['seconds']),
      result: serializer.fromJson<String>(json['result']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'peerId': serializer.toJson<String>(peerId),
      'video': serializer.toJson<bool>(video),
      'outgoing': serializer.toJson<bool>(outgoing),
      'ts': serializer.toJson<int>(ts),
      'seconds': serializer.toJson<int>(seconds),
      'result': serializer.toJson<String>(result),
    };
  }

  CallLogData copyWith({
    String? id,
    String? peerId,
    bool? video,
    bool? outgoing,
    int? ts,
    int? seconds,
    String? result,
  }) => CallLogData(
    id: id ?? this.id,
    peerId: peerId ?? this.peerId,
    video: video ?? this.video,
    outgoing: outgoing ?? this.outgoing,
    ts: ts ?? this.ts,
    seconds: seconds ?? this.seconds,
    result: result ?? this.result,
  );
  CallLogData copyWithCompanion(CallLogCompanion data) {
    return CallLogData(
      id: data.id.present ? data.id.value : this.id,
      peerId: data.peerId.present ? data.peerId.value : this.peerId,
      video: data.video.present ? data.video.value : this.video,
      outgoing: data.outgoing.present ? data.outgoing.value : this.outgoing,
      ts: data.ts.present ? data.ts.value : this.ts,
      seconds: data.seconds.present ? data.seconds.value : this.seconds,
      result: data.result.present ? data.result.value : this.result,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CallLogData(')
          ..write('id: $id, ')
          ..write('peerId: $peerId, ')
          ..write('video: $video, ')
          ..write('outgoing: $outgoing, ')
          ..write('ts: $ts, ')
          ..write('seconds: $seconds, ')
          ..write('result: $result')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, peerId, video, outgoing, ts, seconds, result);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CallLogData &&
          other.id == this.id &&
          other.peerId == this.peerId &&
          other.video == this.video &&
          other.outgoing == this.outgoing &&
          other.ts == this.ts &&
          other.seconds == this.seconds &&
          other.result == this.result);
}

class CallLogCompanion extends UpdateCompanion<CallLogData> {
  final Value<String> id;
  final Value<String> peerId;
  final Value<bool> video;
  final Value<bool> outgoing;
  final Value<int> ts;
  final Value<int> seconds;
  final Value<String> result;
  final Value<int> rowid;
  const CallLogCompanion({
    this.id = const Value.absent(),
    this.peerId = const Value.absent(),
    this.video = const Value.absent(),
    this.outgoing = const Value.absent(),
    this.ts = const Value.absent(),
    this.seconds = const Value.absent(),
    this.result = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CallLogCompanion.insert({
    required String id,
    required String peerId,
    required bool video,
    required bool outgoing,
    required int ts,
    this.seconds = const Value.absent(),
    required String result,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       peerId = Value(peerId),
       video = Value(video),
       outgoing = Value(outgoing),
       ts = Value(ts),
       result = Value(result);
  static Insertable<CallLogData> custom({
    Expression<String>? id,
    Expression<String>? peerId,
    Expression<bool>? video,
    Expression<bool>? outgoing,
    Expression<int>? ts,
    Expression<int>? seconds,
    Expression<String>? result,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (peerId != null) 'peer_id': peerId,
      if (video != null) 'video': video,
      if (outgoing != null) 'outgoing': outgoing,
      if (ts != null) 'ts': ts,
      if (seconds != null) 'seconds': seconds,
      if (result != null) 'result': result,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CallLogCompanion copyWith({
    Value<String>? id,
    Value<String>? peerId,
    Value<bool>? video,
    Value<bool>? outgoing,
    Value<int>? ts,
    Value<int>? seconds,
    Value<String>? result,
    Value<int>? rowid,
  }) {
    return CallLogCompanion(
      id: id ?? this.id,
      peerId: peerId ?? this.peerId,
      video: video ?? this.video,
      outgoing: outgoing ?? this.outgoing,
      ts: ts ?? this.ts,
      seconds: seconds ?? this.seconds,
      result: result ?? this.result,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (peerId.present) {
      map['peer_id'] = Variable<String>(peerId.value);
    }
    if (video.present) {
      map['video'] = Variable<bool>(video.value);
    }
    if (outgoing.present) {
      map['outgoing'] = Variable<bool>(outgoing.value);
    }
    if (ts.present) {
      map['ts'] = Variable<int>(ts.value);
    }
    if (seconds.present) {
      map['seconds'] = Variable<int>(seconds.value);
    }
    if (result.present) {
      map['result'] = Variable<String>(result.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CallLogCompanion(')
          ..write('id: $id, ')
          ..write('peerId: $peerId, ')
          ..write('video: $video, ')
          ..write('outgoing: $outgoing, ')
          ..write('ts: $ts, ')
          ..write('seconds: $seconds, ')
          ..write('result: $result, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReactionsTable extends Reactions
    with TableInfo<$ReactionsTable, Reaction> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReactionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _emojiMeta = const VerificationMeta('emoji');
  @override
  late final GeneratedColumn<String> emoji = GeneratedColumn<String>(
    'emoji',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [messageId, userId, emoji];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reactions';
  @override
  VerificationContext validateIntegrity(
    Insertable<Reaction> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_messageIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('emoji')) {
      context.handle(
        _emojiMeta,
        emoji.isAcceptableOrUnknown(data['emoji']!, _emojiMeta),
      );
    } else if (isInserting) {
      context.missing(_emojiMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {messageId, userId};
  @override
  Reaction map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Reaction(
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      emoji: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}emoji'],
      )!,
    );
  }

  @override
  $ReactionsTable createAlias(String alias) {
    return $ReactionsTable(attachedDatabase, alias);
  }
}

class Reaction extends DataClass implements Insertable<Reaction> {
  final String messageId;
  final String userId;
  final String emoji;
  const Reaction({
    required this.messageId,
    required this.userId,
    required this.emoji,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['message_id'] = Variable<String>(messageId);
    map['user_id'] = Variable<String>(userId);
    map['emoji'] = Variable<String>(emoji);
    return map;
  }

  ReactionsCompanion toCompanion(bool nullToAbsent) {
    return ReactionsCompanion(
      messageId: Value(messageId),
      userId: Value(userId),
      emoji: Value(emoji),
    );
  }

  factory Reaction.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Reaction(
      messageId: serializer.fromJson<String>(json['messageId']),
      userId: serializer.fromJson<String>(json['userId']),
      emoji: serializer.fromJson<String>(json['emoji']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'messageId': serializer.toJson<String>(messageId),
      'userId': serializer.toJson<String>(userId),
      'emoji': serializer.toJson<String>(emoji),
    };
  }

  Reaction copyWith({String? messageId, String? userId, String? emoji}) =>
      Reaction(
        messageId: messageId ?? this.messageId,
        userId: userId ?? this.userId,
        emoji: emoji ?? this.emoji,
      );
  Reaction copyWithCompanion(ReactionsCompanion data) {
    return Reaction(
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      userId: data.userId.present ? data.userId.value : this.userId,
      emoji: data.emoji.present ? data.emoji.value : this.emoji,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Reaction(')
          ..write('messageId: $messageId, ')
          ..write('userId: $userId, ')
          ..write('emoji: $emoji')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(messageId, userId, emoji);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Reaction &&
          other.messageId == this.messageId &&
          other.userId == this.userId &&
          other.emoji == this.emoji);
}

class ReactionsCompanion extends UpdateCompanion<Reaction> {
  final Value<String> messageId;
  final Value<String> userId;
  final Value<String> emoji;
  final Value<int> rowid;
  const ReactionsCompanion({
    this.messageId = const Value.absent(),
    this.userId = const Value.absent(),
    this.emoji = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReactionsCompanion.insert({
    required String messageId,
    required String userId,
    required String emoji,
    this.rowid = const Value.absent(),
  }) : messageId = Value(messageId),
       userId = Value(userId),
       emoji = Value(emoji);
  static Insertable<Reaction> custom({
    Expression<String>? messageId,
    Expression<String>? userId,
    Expression<String>? emoji,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (messageId != null) 'message_id': messageId,
      if (userId != null) 'user_id': userId,
      if (emoji != null) 'emoji': emoji,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReactionsCompanion copyWith({
    Value<String>? messageId,
    Value<String>? userId,
    Value<String>? emoji,
    Value<int>? rowid,
  }) {
    return ReactionsCompanion(
      messageId: messageId ?? this.messageId,
      userId: userId ?? this.userId,
      emoji: emoji ?? this.emoji,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (emoji.present) {
      map['emoji'] = Variable<String>(emoji.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReactionsCompanion(')
          ..write('messageId: $messageId, ')
          ..write('userId: $userId, ')
          ..write('emoji: $emoji, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ControlOutboxTable extends ControlOutbox
    with TableInfo<$ControlOutboxTable, ControlOutboxData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ControlOutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _toUserMeta = const VerificationMeta('toUser');
  @override
  late final GeneratedColumn<String> toUser = GeneratedColumn<String>(
    'to_user',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _extraMeta = const VerificationMeta('extra');
  @override
  late final GeneratedColumn<String> extra = GeneratedColumn<String>(
    'extra',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _tsMeta = const VerificationMeta('ts');
  @override
  late final GeneratedColumn<int> ts = GeneratedColumn<int>(
    'ts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _wireMeta = const VerificationMeta('wire');
  @override
  late final GeneratedColumn<String> wire = GeneratedColumn<String>(
    'wire',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wireKindMeta = const VerificationMeta(
    'wireKind',
  );
  @override
  late final GeneratedColumn<String> wireKind = GeneratedColumn<String>(
    'wire_kind',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    toUser,
    kind,
    body,
    extra,
    ts,
    wire,
    wireKind,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'control_outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<ControlOutboxData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('to_user')) {
      context.handle(
        _toUserMeta,
        toUser.isAcceptableOrUnknown(data['to_user']!, _toUserMeta),
      );
    } else if (isInserting) {
      context.missing(_toUserMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('extra')) {
      context.handle(
        _extraMeta,
        extra.isAcceptableOrUnknown(data['extra']!, _extraMeta),
      );
    }
    if (data.containsKey('ts')) {
      context.handle(_tsMeta, ts.isAcceptableOrUnknown(data['ts']!, _tsMeta));
    } else if (isInserting) {
      context.missing(_tsMeta);
    }
    if (data.containsKey('wire')) {
      context.handle(
        _wireMeta,
        wire.isAcceptableOrUnknown(data['wire']!, _wireMeta),
      );
    }
    if (data.containsKey('wire_kind')) {
      context.handle(
        _wireKindMeta,
        wireKind.isAcceptableOrUnknown(data['wire_kind']!, _wireKindMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ControlOutboxData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ControlOutboxData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      toUser: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}to_user'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      extra: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extra'],
      )!,
      ts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ts'],
      )!,
      wire: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wire'],
      ),
      wireKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}wire_kind'],
      ),
    );
  }

  @override
  $ControlOutboxTable createAlias(String alias) {
    return $ControlOutboxTable(attachedDatabase, alias);
  }
}

class ControlOutboxData extends DataClass
    implements Insertable<ControlOutboxData> {
  final String id;
  final String toUser;
  final String kind;
  final String body;
  final String extra;
  final int ts;
  final String? wire;
  final String? wireKind;
  const ControlOutboxData({
    required this.id,
    required this.toUser,
    required this.kind,
    required this.body,
    required this.extra,
    required this.ts,
    this.wire,
    this.wireKind,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['to_user'] = Variable<String>(toUser);
    map['kind'] = Variable<String>(kind);
    map['body'] = Variable<String>(body);
    map['extra'] = Variable<String>(extra);
    map['ts'] = Variable<int>(ts);
    if (!nullToAbsent || wire != null) {
      map['wire'] = Variable<String>(wire);
    }
    if (!nullToAbsent || wireKind != null) {
      map['wire_kind'] = Variable<String>(wireKind);
    }
    return map;
  }

  ControlOutboxCompanion toCompanion(bool nullToAbsent) {
    return ControlOutboxCompanion(
      id: Value(id),
      toUser: Value(toUser),
      kind: Value(kind),
      body: Value(body),
      extra: Value(extra),
      ts: Value(ts),
      wire: wire == null && nullToAbsent ? const Value.absent() : Value(wire),
      wireKind: wireKind == null && nullToAbsent
          ? const Value.absent()
          : Value(wireKind),
    );
  }

  factory ControlOutboxData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ControlOutboxData(
      id: serializer.fromJson<String>(json['id']),
      toUser: serializer.fromJson<String>(json['toUser']),
      kind: serializer.fromJson<String>(json['kind']),
      body: serializer.fromJson<String>(json['body']),
      extra: serializer.fromJson<String>(json['extra']),
      ts: serializer.fromJson<int>(json['ts']),
      wire: serializer.fromJson<String?>(json['wire']),
      wireKind: serializer.fromJson<String?>(json['wireKind']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'toUser': serializer.toJson<String>(toUser),
      'kind': serializer.toJson<String>(kind),
      'body': serializer.toJson<String>(body),
      'extra': serializer.toJson<String>(extra),
      'ts': serializer.toJson<int>(ts),
      'wire': serializer.toJson<String?>(wire),
      'wireKind': serializer.toJson<String?>(wireKind),
    };
  }

  ControlOutboxData copyWith({
    String? id,
    String? toUser,
    String? kind,
    String? body,
    String? extra,
    int? ts,
    Value<String?> wire = const Value.absent(),
    Value<String?> wireKind = const Value.absent(),
  }) => ControlOutboxData(
    id: id ?? this.id,
    toUser: toUser ?? this.toUser,
    kind: kind ?? this.kind,
    body: body ?? this.body,
    extra: extra ?? this.extra,
    ts: ts ?? this.ts,
    wire: wire.present ? wire.value : this.wire,
    wireKind: wireKind.present ? wireKind.value : this.wireKind,
  );
  ControlOutboxData copyWithCompanion(ControlOutboxCompanion data) {
    return ControlOutboxData(
      id: data.id.present ? data.id.value : this.id,
      toUser: data.toUser.present ? data.toUser.value : this.toUser,
      kind: data.kind.present ? data.kind.value : this.kind,
      body: data.body.present ? data.body.value : this.body,
      extra: data.extra.present ? data.extra.value : this.extra,
      ts: data.ts.present ? data.ts.value : this.ts,
      wire: data.wire.present ? data.wire.value : this.wire,
      wireKind: data.wireKind.present ? data.wireKind.value : this.wireKind,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ControlOutboxData(')
          ..write('id: $id, ')
          ..write('toUser: $toUser, ')
          ..write('kind: $kind, ')
          ..write('body: $body, ')
          ..write('extra: $extra, ')
          ..write('ts: $ts, ')
          ..write('wire: $wire, ')
          ..write('wireKind: $wireKind')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, toUser, kind, body, extra, ts, wire, wireKind);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ControlOutboxData &&
          other.id == this.id &&
          other.toUser == this.toUser &&
          other.kind == this.kind &&
          other.body == this.body &&
          other.extra == this.extra &&
          other.ts == this.ts &&
          other.wire == this.wire &&
          other.wireKind == this.wireKind);
}

class ControlOutboxCompanion extends UpdateCompanion<ControlOutboxData> {
  final Value<String> id;
  final Value<String> toUser;
  final Value<String> kind;
  final Value<String> body;
  final Value<String> extra;
  final Value<int> ts;
  final Value<String?> wire;
  final Value<String?> wireKind;
  final Value<int> rowid;
  const ControlOutboxCompanion({
    this.id = const Value.absent(),
    this.toUser = const Value.absent(),
    this.kind = const Value.absent(),
    this.body = const Value.absent(),
    this.extra = const Value.absent(),
    this.ts = const Value.absent(),
    this.wire = const Value.absent(),
    this.wireKind = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ControlOutboxCompanion.insert({
    required String id,
    required String toUser,
    required String kind,
    required String body,
    this.extra = const Value.absent(),
    required int ts,
    this.wire = const Value.absent(),
    this.wireKind = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       toUser = Value(toUser),
       kind = Value(kind),
       body = Value(body),
       ts = Value(ts);
  static Insertable<ControlOutboxData> custom({
    Expression<String>? id,
    Expression<String>? toUser,
    Expression<String>? kind,
    Expression<String>? body,
    Expression<String>? extra,
    Expression<int>? ts,
    Expression<String>? wire,
    Expression<String>? wireKind,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (toUser != null) 'to_user': toUser,
      if (kind != null) 'kind': kind,
      if (body != null) 'body': body,
      if (extra != null) 'extra': extra,
      if (ts != null) 'ts': ts,
      if (wire != null) 'wire': wire,
      if (wireKind != null) 'wire_kind': wireKind,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ControlOutboxCompanion copyWith({
    Value<String>? id,
    Value<String>? toUser,
    Value<String>? kind,
    Value<String>? body,
    Value<String>? extra,
    Value<int>? ts,
    Value<String?>? wire,
    Value<String?>? wireKind,
    Value<int>? rowid,
  }) {
    return ControlOutboxCompanion(
      id: id ?? this.id,
      toUser: toUser ?? this.toUser,
      kind: kind ?? this.kind,
      body: body ?? this.body,
      extra: extra ?? this.extra,
      ts: ts ?? this.ts,
      wire: wire ?? this.wire,
      wireKind: wireKind ?? this.wireKind,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (toUser.present) {
      map['to_user'] = Variable<String>(toUser.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (extra.present) {
      map['extra'] = Variable<String>(extra.value);
    }
    if (ts.present) {
      map['ts'] = Variable<int>(ts.value);
    }
    if (wire.present) {
      map['wire'] = Variable<String>(wire.value);
    }
    if (wireKind.present) {
      map['wire_kind'] = Variable<String>(wireKind.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ControlOutboxCompanion(')
          ..write('id: $id, ')
          ..write('toUser: $toUser, ')
          ..write('kind: $kind, ')
          ..write('body: $body, ')
          ..write('extra: $extra, ')
          ..write('ts: $ts, ')
          ..write('wire: $wire, ')
          ..write('wireKind: $wireKind, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PollVotesTable extends PollVotes
    with TableInfo<$PollVotesTable, PollVote> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PollVotesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _optionsMeta = const VerificationMeta(
    'options',
  );
  @override
  late final GeneratedColumn<String> options = GeneratedColumn<String>(
    'options',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tsMeta = const VerificationMeta('ts');
  @override
  late final GeneratedColumn<int> ts = GeneratedColumn<int>(
    'ts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [messageId, userId, options, ts];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'poll_votes';
  @override
  VerificationContext validateIntegrity(
    Insertable<PollVote> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_messageIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('options')) {
      context.handle(
        _optionsMeta,
        options.isAcceptableOrUnknown(data['options']!, _optionsMeta),
      );
    } else if (isInserting) {
      context.missing(_optionsMeta);
    }
    if (data.containsKey('ts')) {
      context.handle(_tsMeta, ts.isAcceptableOrUnknown(data['ts']!, _tsMeta));
    } else if (isInserting) {
      context.missing(_tsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {messageId, userId};
  @override
  PollVote map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PollVote(
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      options: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}options'],
      )!,
      ts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ts'],
      )!,
    );
  }

  @override
  $PollVotesTable createAlias(String alias) {
    return $PollVotesTable(attachedDatabase, alias);
  }
}

class PollVote extends DataClass implements Insertable<PollVote> {
  final String messageId;
  final String userId;
  final String options;
  final int ts;
  const PollVote({
    required this.messageId,
    required this.userId,
    required this.options,
    required this.ts,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['message_id'] = Variable<String>(messageId);
    map['user_id'] = Variable<String>(userId);
    map['options'] = Variable<String>(options);
    map['ts'] = Variable<int>(ts);
    return map;
  }

  PollVotesCompanion toCompanion(bool nullToAbsent) {
    return PollVotesCompanion(
      messageId: Value(messageId),
      userId: Value(userId),
      options: Value(options),
      ts: Value(ts),
    );
  }

  factory PollVote.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PollVote(
      messageId: serializer.fromJson<String>(json['messageId']),
      userId: serializer.fromJson<String>(json['userId']),
      options: serializer.fromJson<String>(json['options']),
      ts: serializer.fromJson<int>(json['ts']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'messageId': serializer.toJson<String>(messageId),
      'userId': serializer.toJson<String>(userId),
      'options': serializer.toJson<String>(options),
      'ts': serializer.toJson<int>(ts),
    };
  }

  PollVote copyWith({
    String? messageId,
    String? userId,
    String? options,
    int? ts,
  }) => PollVote(
    messageId: messageId ?? this.messageId,
    userId: userId ?? this.userId,
    options: options ?? this.options,
    ts: ts ?? this.ts,
  );
  PollVote copyWithCompanion(PollVotesCompanion data) {
    return PollVote(
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      userId: data.userId.present ? data.userId.value : this.userId,
      options: data.options.present ? data.options.value : this.options,
      ts: data.ts.present ? data.ts.value : this.ts,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PollVote(')
          ..write('messageId: $messageId, ')
          ..write('userId: $userId, ')
          ..write('options: $options, ')
          ..write('ts: $ts')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(messageId, userId, options, ts);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PollVote &&
          other.messageId == this.messageId &&
          other.userId == this.userId &&
          other.options == this.options &&
          other.ts == this.ts);
}

class PollVotesCompanion extends UpdateCompanion<PollVote> {
  final Value<String> messageId;
  final Value<String> userId;
  final Value<String> options;
  final Value<int> ts;
  final Value<int> rowid;
  const PollVotesCompanion({
    this.messageId = const Value.absent(),
    this.userId = const Value.absent(),
    this.options = const Value.absent(),
    this.ts = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PollVotesCompanion.insert({
    required String messageId,
    required String userId,
    required String options,
    required int ts,
    this.rowid = const Value.absent(),
  }) : messageId = Value(messageId),
       userId = Value(userId),
       options = Value(options),
       ts = Value(ts);
  static Insertable<PollVote> custom({
    Expression<String>? messageId,
    Expression<String>? userId,
    Expression<String>? options,
    Expression<int>? ts,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (messageId != null) 'message_id': messageId,
      if (userId != null) 'user_id': userId,
      if (options != null) 'options': options,
      if (ts != null) 'ts': ts,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PollVotesCompanion copyWith({
    Value<String>? messageId,
    Value<String>? userId,
    Value<String>? options,
    Value<int>? ts,
    Value<int>? rowid,
  }) {
    return PollVotesCompanion(
      messageId: messageId ?? this.messageId,
      userId: userId ?? this.userId,
      options: options ?? this.options,
      ts: ts ?? this.ts,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (options.present) {
      map['options'] = Variable<String>(options.value);
    }
    if (ts.present) {
      map['ts'] = Variable<int>(ts.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PollVotesCompanion(')
          ..write('messageId: $messageId, ')
          ..write('userId: $userId, ')
          ..write('options: $options, ')
          ..write('ts: $ts, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ScheduledTable extends Scheduled
    with TableInfo<$ScheduledTable, ScheduledData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScheduledTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chatIdMeta = const VerificationMeta('chatId');
  @override
  late final GeneratedColumn<String> chatId = GeneratedColumn<String>(
    'chat_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sendAtMeta = const VerificationMeta('sendAt');
  @override
  late final GeneratedColumn<int> sendAt = GeneratedColumn<int>(
    'send_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, chatId, body, sendAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'scheduled';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScheduledData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('chat_id')) {
      context.handle(
        _chatIdMeta,
        chatId.isAcceptableOrUnknown(data['chat_id']!, _chatIdMeta),
      );
    } else if (isInserting) {
      context.missing(_chatIdMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('send_at')) {
      context.handle(
        _sendAtMeta,
        sendAt.isAcceptableOrUnknown(data['send_at']!, _sendAtMeta),
      );
    } else if (isInserting) {
      context.missing(_sendAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ScheduledData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScheduledData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      chatId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chat_id'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      sendAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}send_at'],
      )!,
    );
  }

  @override
  $ScheduledTable createAlias(String alias) {
    return $ScheduledTable(attachedDatabase, alias);
  }
}

class ScheduledData extends DataClass implements Insertable<ScheduledData> {
  final String id;
  final String chatId;
  final String body;
  final int sendAt;
  const ScheduledData({
    required this.id,
    required this.chatId,
    required this.body,
    required this.sendAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['chat_id'] = Variable<String>(chatId);
    map['body'] = Variable<String>(body);
    map['send_at'] = Variable<int>(sendAt);
    return map;
  }

  ScheduledCompanion toCompanion(bool nullToAbsent) {
    return ScheduledCompanion(
      id: Value(id),
      chatId: Value(chatId),
      body: Value(body),
      sendAt: Value(sendAt),
    );
  }

  factory ScheduledData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScheduledData(
      id: serializer.fromJson<String>(json['id']),
      chatId: serializer.fromJson<String>(json['chatId']),
      body: serializer.fromJson<String>(json['body']),
      sendAt: serializer.fromJson<int>(json['sendAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'chatId': serializer.toJson<String>(chatId),
      'body': serializer.toJson<String>(body),
      'sendAt': serializer.toJson<int>(sendAt),
    };
  }

  ScheduledData copyWith({
    String? id,
    String? chatId,
    String? body,
    int? sendAt,
  }) => ScheduledData(
    id: id ?? this.id,
    chatId: chatId ?? this.chatId,
    body: body ?? this.body,
    sendAt: sendAt ?? this.sendAt,
  );
  ScheduledData copyWithCompanion(ScheduledCompanion data) {
    return ScheduledData(
      id: data.id.present ? data.id.value : this.id,
      chatId: data.chatId.present ? data.chatId.value : this.chatId,
      body: data.body.present ? data.body.value : this.body,
      sendAt: data.sendAt.present ? data.sendAt.value : this.sendAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledData(')
          ..write('id: $id, ')
          ..write('chatId: $chatId, ')
          ..write('body: $body, ')
          ..write('sendAt: $sendAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, chatId, body, sendAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScheduledData &&
          other.id == this.id &&
          other.chatId == this.chatId &&
          other.body == this.body &&
          other.sendAt == this.sendAt);
}

class ScheduledCompanion extends UpdateCompanion<ScheduledData> {
  final Value<String> id;
  final Value<String> chatId;
  final Value<String> body;
  final Value<int> sendAt;
  final Value<int> rowid;
  const ScheduledCompanion({
    this.id = const Value.absent(),
    this.chatId = const Value.absent(),
    this.body = const Value.absent(),
    this.sendAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ScheduledCompanion.insert({
    required String id,
    required String chatId,
    required String body,
    required int sendAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       chatId = Value(chatId),
       body = Value(body),
       sendAt = Value(sendAt);
  static Insertable<ScheduledData> custom({
    Expression<String>? id,
    Expression<String>? chatId,
    Expression<String>? body,
    Expression<int>? sendAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (chatId != null) 'chat_id': chatId,
      if (body != null) 'body': body,
      if (sendAt != null) 'send_at': sendAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ScheduledCompanion copyWith({
    Value<String>? id,
    Value<String>? chatId,
    Value<String>? body,
    Value<int>? sendAt,
    Value<int>? rowid,
  }) {
    return ScheduledCompanion(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      body: body ?? this.body,
      sendAt: sendAt ?? this.sendAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (chatId.present) {
      map['chat_id'] = Variable<String>(chatId.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (sendAt.present) {
      map['send_at'] = Variable<int>(sendAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledCompanion(')
          ..write('id: $id, ')
          ..write('chatId: $chatId, ')
          ..write('body: $body, ')
          ..write('sendAt: $sendAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StatusViewsTable extends StatusViews
    with TableInfo<$StatusViewsTable, StatusView> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StatusViewsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _statusIdMeta = const VerificationMeta(
    'statusId',
  );
  @override
  late final GeneratedColumn<String> statusId = GeneratedColumn<String>(
    'status_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tsMeta = const VerificationMeta('ts');
  @override
  late final GeneratedColumn<int> ts = GeneratedColumn<int>(
    'ts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [statusId, userId, ts];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'status_views';
  @override
  VerificationContext validateIntegrity(
    Insertable<StatusView> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('status_id')) {
      context.handle(
        _statusIdMeta,
        statusId.isAcceptableOrUnknown(data['status_id']!, _statusIdMeta),
      );
    } else if (isInserting) {
      context.missing(_statusIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('ts')) {
      context.handle(_tsMeta, ts.isAcceptableOrUnknown(data['ts']!, _tsMeta));
    } else if (isInserting) {
      context.missing(_tsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {statusId, userId};
  @override
  StatusView map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StatusView(
      statusId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      ts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ts'],
      )!,
    );
  }

  @override
  $StatusViewsTable createAlias(String alias) {
    return $StatusViewsTable(attachedDatabase, alias);
  }
}

class StatusView extends DataClass implements Insertable<StatusView> {
  final String statusId;
  final String userId;
  final int ts;
  const StatusView({
    required this.statusId,
    required this.userId,
    required this.ts,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['status_id'] = Variable<String>(statusId);
    map['user_id'] = Variable<String>(userId);
    map['ts'] = Variable<int>(ts);
    return map;
  }

  StatusViewsCompanion toCompanion(bool nullToAbsent) {
    return StatusViewsCompanion(
      statusId: Value(statusId),
      userId: Value(userId),
      ts: Value(ts),
    );
  }

  factory StatusView.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StatusView(
      statusId: serializer.fromJson<String>(json['statusId']),
      userId: serializer.fromJson<String>(json['userId']),
      ts: serializer.fromJson<int>(json['ts']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'statusId': serializer.toJson<String>(statusId),
      'userId': serializer.toJson<String>(userId),
      'ts': serializer.toJson<int>(ts),
    };
  }

  StatusView copyWith({String? statusId, String? userId, int? ts}) =>
      StatusView(
        statusId: statusId ?? this.statusId,
        userId: userId ?? this.userId,
        ts: ts ?? this.ts,
      );
  StatusView copyWithCompanion(StatusViewsCompanion data) {
    return StatusView(
      statusId: data.statusId.present ? data.statusId.value : this.statusId,
      userId: data.userId.present ? data.userId.value : this.userId,
      ts: data.ts.present ? data.ts.value : this.ts,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StatusView(')
          ..write('statusId: $statusId, ')
          ..write('userId: $userId, ')
          ..write('ts: $ts')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(statusId, userId, ts);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StatusView &&
          other.statusId == this.statusId &&
          other.userId == this.userId &&
          other.ts == this.ts);
}

class StatusViewsCompanion extends UpdateCompanion<StatusView> {
  final Value<String> statusId;
  final Value<String> userId;
  final Value<int> ts;
  final Value<int> rowid;
  const StatusViewsCompanion({
    this.statusId = const Value.absent(),
    this.userId = const Value.absent(),
    this.ts = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StatusViewsCompanion.insert({
    required String statusId,
    required String userId,
    required int ts,
    this.rowid = const Value.absent(),
  }) : statusId = Value(statusId),
       userId = Value(userId),
       ts = Value(ts);
  static Insertable<StatusView> custom({
    Expression<String>? statusId,
    Expression<String>? userId,
    Expression<int>? ts,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (statusId != null) 'status_id': statusId,
      if (userId != null) 'user_id': userId,
      if (ts != null) 'ts': ts,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StatusViewsCompanion copyWith({
    Value<String>? statusId,
    Value<String>? userId,
    Value<int>? ts,
    Value<int>? rowid,
  }) {
    return StatusViewsCompanion(
      statusId: statusId ?? this.statusId,
      userId: userId ?? this.userId,
      ts: ts ?? this.ts,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (statusId.present) {
      map['status_id'] = Variable<String>(statusId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (ts.present) {
      map['ts'] = Variable<int>(ts.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StatusViewsCompanion(')
          ..write('statusId: $statusId, ')
          ..write('userId: $userId, ')
          ..write('ts: $ts, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentJobsTable extends AgentJobs
    with TableInfo<$AgentJobsTable, AgentJob> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentJobsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _whatMeta = const VerificationMeta('what');
  @override
  late final GeneratedColumn<String> what = GeneratedColumn<String>(
    'what',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<int> at = GeneratedColumn<int>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _repeatMeta = const VerificationMeta('repeat');
  @override
  late final GeneratedColumn<String> repeat = GeneratedColumn<String>(
    'repeat',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('none'),
  );
  static const VerificationMeta _reminderMeta = const VerificationMeta(
    'reminder',
  );
  @override
  late final GeneratedColumn<bool> reminder = GeneratedColumn<bool>(
    'reminder',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("reminder" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  @override
  List<GeneratedColumn> get $columns => [id, what, at, repeat, reminder];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_jobs';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentJob> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('what')) {
      context.handle(
        _whatMeta,
        what.isAcceptableOrUnknown(data['what']!, _whatMeta),
      );
    } else if (isInserting) {
      context.missing(_whatMeta);
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    if (data.containsKey('repeat')) {
      context.handle(
        _repeatMeta,
        repeat.isAcceptableOrUnknown(data['repeat']!, _repeatMeta),
      );
    }
    if (data.containsKey('reminder')) {
      context.handle(
        _reminderMeta,
        reminder.isAcceptableOrUnknown(data['reminder']!, _reminderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentJob map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentJob(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      what: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}what'],
      )!,
      at: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}at'],
      )!,
      repeat: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}repeat'],
      )!,
      reminder: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}reminder'],
      )!,
    );
  }

  @override
  $AgentJobsTable createAlias(String alias) {
    return $AgentJobsTable(attachedDatabase, alias);
  }
}

class AgentJob extends DataClass implements Insertable<AgentJob> {
  final String id;
  final String what;
  final int at;
  final String repeat;
  final bool reminder;
  const AgentJob({
    required this.id,
    required this.what,
    required this.at,
    required this.repeat,
    required this.reminder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['what'] = Variable<String>(what);
    map['at'] = Variable<int>(at);
    map['repeat'] = Variable<String>(repeat);
    map['reminder'] = Variable<bool>(reminder);
    return map;
  }

  AgentJobsCompanion toCompanion(bool nullToAbsent) {
    return AgentJobsCompanion(
      id: Value(id),
      what: Value(what),
      at: Value(at),
      repeat: Value(repeat),
      reminder: Value(reminder),
    );
  }

  factory AgentJob.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentJob(
      id: serializer.fromJson<String>(json['id']),
      what: serializer.fromJson<String>(json['what']),
      at: serializer.fromJson<int>(json['at']),
      repeat: serializer.fromJson<String>(json['repeat']),
      reminder: serializer.fromJson<bool>(json['reminder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'what': serializer.toJson<String>(what),
      'at': serializer.toJson<int>(at),
      'repeat': serializer.toJson<String>(repeat),
      'reminder': serializer.toJson<bool>(reminder),
    };
  }

  AgentJob copyWith({
    String? id,
    String? what,
    int? at,
    String? repeat,
    bool? reminder,
  }) => AgentJob(
    id: id ?? this.id,
    what: what ?? this.what,
    at: at ?? this.at,
    repeat: repeat ?? this.repeat,
    reminder: reminder ?? this.reminder,
  );
  AgentJob copyWithCompanion(AgentJobsCompanion data) {
    return AgentJob(
      id: data.id.present ? data.id.value : this.id,
      what: data.what.present ? data.what.value : this.what,
      at: data.at.present ? data.at.value : this.at,
      repeat: data.repeat.present ? data.repeat.value : this.repeat,
      reminder: data.reminder.present ? data.reminder.value : this.reminder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentJob(')
          ..write('id: $id, ')
          ..write('what: $what, ')
          ..write('at: $at, ')
          ..write('repeat: $repeat, ')
          ..write('reminder: $reminder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, what, at, repeat, reminder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentJob &&
          other.id == this.id &&
          other.what == this.what &&
          other.at == this.at &&
          other.repeat == this.repeat &&
          other.reminder == this.reminder);
}

class AgentJobsCompanion extends UpdateCompanion<AgentJob> {
  final Value<String> id;
  final Value<String> what;
  final Value<int> at;
  final Value<String> repeat;
  final Value<bool> reminder;
  final Value<int> rowid;
  const AgentJobsCompanion({
    this.id = const Value.absent(),
    this.what = const Value.absent(),
    this.at = const Value.absent(),
    this.repeat = const Value.absent(),
    this.reminder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentJobsCompanion.insert({
    required String id,
    required String what,
    required int at,
    this.repeat = const Value.absent(),
    this.reminder = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       what = Value(what),
       at = Value(at);
  static Insertable<AgentJob> custom({
    Expression<String>? id,
    Expression<String>? what,
    Expression<int>? at,
    Expression<String>? repeat,
    Expression<bool>? reminder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (what != null) 'what': what,
      if (at != null) 'at': at,
      if (repeat != null) 'repeat': repeat,
      if (reminder != null) 'reminder': reminder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentJobsCompanion copyWith({
    Value<String>? id,
    Value<String>? what,
    Value<int>? at,
    Value<String>? repeat,
    Value<bool>? reminder,
    Value<int>? rowid,
  }) {
    return AgentJobsCompanion(
      id: id ?? this.id,
      what: what ?? this.what,
      at: at ?? this.at,
      repeat: repeat ?? this.repeat,
      reminder: reminder ?? this.reminder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (what.present) {
      map['what'] = Variable<String>(what.value);
    }
    if (at.present) {
      map['at'] = Variable<int>(at.value);
    }
    if (repeat.present) {
      map['repeat'] = Variable<String>(repeat.value);
    }
    if (reminder.present) {
      map['reminder'] = Variable<bool>(reminder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentJobsCompanion(')
          ..write('id: $id, ')
          ..write('what: $what, ')
          ..write('at: $at, ')
          ..write('repeat: $repeat, ')
          ..write('reminder: $reminder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MemberTagsTable extends MemberTags
    with TableInfo<$MemberTagsTable, MemberTag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MemberTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tagMeta = const VerificationMeta('tag');
  @override
  late final GeneratedColumn<String> tag = GeneratedColumn<String>(
    'tag',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [groupId, userId, tag];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'member_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<MemberTag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    } else if (isInserting) {
      context.missing(_groupIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('tag')) {
      context.handle(
        _tagMeta,
        tag.isAcceptableOrUnknown(data['tag']!, _tagMeta),
      );
    } else if (isInserting) {
      context.missing(_tagMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {groupId, userId};
  @override
  MemberTag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MemberTag(
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      tag: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tag'],
      )!,
    );
  }

  @override
  $MemberTagsTable createAlias(String alias) {
    return $MemberTagsTable(attachedDatabase, alias);
  }
}

class MemberTag extends DataClass implements Insertable<MemberTag> {
  final String groupId;
  final String userId;
  final String tag;
  const MemberTag({
    required this.groupId,
    required this.userId,
    required this.tag,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['group_id'] = Variable<String>(groupId);
    map['user_id'] = Variable<String>(userId);
    map['tag'] = Variable<String>(tag);
    return map;
  }

  MemberTagsCompanion toCompanion(bool nullToAbsent) {
    return MemberTagsCompanion(
      groupId: Value(groupId),
      userId: Value(userId),
      tag: Value(tag),
    );
  }

  factory MemberTag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MemberTag(
      groupId: serializer.fromJson<String>(json['groupId']),
      userId: serializer.fromJson<String>(json['userId']),
      tag: serializer.fromJson<String>(json['tag']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'groupId': serializer.toJson<String>(groupId),
      'userId': serializer.toJson<String>(userId),
      'tag': serializer.toJson<String>(tag),
    };
  }

  MemberTag copyWith({String? groupId, String? userId, String? tag}) =>
      MemberTag(
        groupId: groupId ?? this.groupId,
        userId: userId ?? this.userId,
        tag: tag ?? this.tag,
      );
  MemberTag copyWithCompanion(MemberTagsCompanion data) {
    return MemberTag(
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      userId: data.userId.present ? data.userId.value : this.userId,
      tag: data.tag.present ? data.tag.value : this.tag,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MemberTag(')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId, ')
          ..write('tag: $tag')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(groupId, userId, tag);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MemberTag &&
          other.groupId == this.groupId &&
          other.userId == this.userId &&
          other.tag == this.tag);
}

class MemberTagsCompanion extends UpdateCompanion<MemberTag> {
  final Value<String> groupId;
  final Value<String> userId;
  final Value<String> tag;
  final Value<int> rowid;
  const MemberTagsCompanion({
    this.groupId = const Value.absent(),
    this.userId = const Value.absent(),
    this.tag = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MemberTagsCompanion.insert({
    required String groupId,
    required String userId,
    required String tag,
    this.rowid = const Value.absent(),
  }) : groupId = Value(groupId),
       userId = Value(userId),
       tag = Value(tag);
  static Insertable<MemberTag> custom({
    Expression<String>? groupId,
    Expression<String>? userId,
    Expression<String>? tag,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (groupId != null) 'group_id': groupId,
      if (userId != null) 'user_id': userId,
      if (tag != null) 'tag': tag,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MemberTagsCompanion copyWith({
    Value<String>? groupId,
    Value<String>? userId,
    Value<String>? tag,
    Value<int>? rowid,
  }) {
    return MemberTagsCompanion(
      groupId: groupId ?? this.groupId,
      userId: userId ?? this.userId,
      tag: tag ?? this.tag,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (tag.present) {
      map['tag'] = Variable<String>(tag.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MemberTagsCompanion(')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId, ')
          ..write('tag: $tag, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDb extends GeneratedDatabase {
  _$AppDb(QueryExecutor e) : super(e);
  $AppDbManager get managers => $AppDbManager(this);
  late final $ContactsTable contacts = $ContactsTable(this);
  late final $ChatsTable chats = $ChatsTable(this);
  late final $MessagesTable messages = $MessagesTable(this);
  late final $SignalKvTable signalKv = $SignalKvTable(this);
  late final $SignalPreKeysTable signalPreKeys = $SignalPreKeysTable(this);
  late final $SignalSignedPreKeysTable signalSignedPreKeys =
      $SignalSignedPreKeysTable(this);
  late final $SignalSessionsTable signalSessions = $SignalSessionsTable(this);
  late final $SignalIdentitiesTable signalIdentities = $SignalIdentitiesTable(
    this,
  );
  late final $MediaCacheTable mediaCache = $MediaCacheTable(this);
  late final $GroupsTable groups = $GroupsTable(this);
  late final $GroupMembersTable groupMembers = $GroupMembersTable(this);
  late final $GroupReceiptsTable groupReceipts = $GroupReceiptsTable(this);
  late final $StatusesTable statuses = $StatusesTable(this);
  late final $CallLogTable callLog = $CallLogTable(this);
  late final $ReactionsTable reactions = $ReactionsTable(this);
  late final $ControlOutboxTable controlOutbox = $ControlOutboxTable(this);
  late final $PollVotesTable pollVotes = $PollVotesTable(this);
  late final $ScheduledTable scheduled = $ScheduledTable(this);
  late final $StatusViewsTable statusViews = $StatusViewsTable(this);
  late final $AgentJobsTable agentJobs = $AgentJobsTable(this);
  late final $MemberTagsTable memberTags = $MemberTagsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    contacts,
    chats,
    messages,
    signalKv,
    signalPreKeys,
    signalSignedPreKeys,
    signalSessions,
    signalIdentities,
    mediaCache,
    groups,
    groupMembers,
    groupReceipts,
    statuses,
    callLog,
    reactions,
    controlOutbox,
    pollVotes,
    scheduled,
    statusViews,
    agentJobs,
    memberTags,
  ];
}

typedef $$ContactsTableCreateCompanionBuilder = ContactsCompanion Function({
  required String id,
  required String phone,
  Value<String> name,
  Value<int> lastSeen,
  Value<String> about,
  Value<String> photo,
  Value<int> rowid,
});
typedef $$ContactsTableUpdateCompanionBuilder = ContactsCompanion Function({
  Value<String> id,
  Value<String> phone,
  Value<String> name,
  Value<int> lastSeen,
  Value<String> about,
  Value<String> photo,
  Value<int> rowid,
});

class $$ContactsTableFilterComposer extends Composer<_$AppDb, $ContactsTable> {
  $$ContactsTableFilterComposer({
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

  ColumnFilters<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSeen => $composableBuilder(
    column: $table.lastSeen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get about => $composableBuilder(
    column: $table.about,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photo => $composableBuilder(
    column: $table.photo,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ContactsTableOrderingComposer
    extends Composer<_$AppDb, $ContactsTable> {
  $$ContactsTableOrderingComposer({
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

  ColumnOrderings<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSeen => $composableBuilder(
    column: $table.lastSeen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get about => $composableBuilder(
    column: $table.about,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photo => $composableBuilder(
    column: $table.photo,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ContactsTableAnnotationComposer
    extends Composer<_$AppDb, $ContactsTable> {
  $$ContactsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get phone =>
      $composableBuilder(column: $table.phone, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get lastSeen =>
      $composableBuilder(column: $table.lastSeen, builder: (column) => column);

  GeneratedColumn<String> get about =>
      $composableBuilder(column: $table.about, builder: (column) => column);

  GeneratedColumn<String> get photo =>
      $composableBuilder(column: $table.photo, builder: (column) => column);
}

class $$ContactsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ContactsTable,
          Contact,
          $$ContactsTableFilterComposer,
          $$ContactsTableOrderingComposer,
          $$ContactsTableAnnotationComposer,
          $$ContactsTableCreateCompanionBuilder,
          $$ContactsTableUpdateCompanionBuilder,
          (Contact, BaseReferences<_$AppDb, $ContactsTable, Contact>),
          Contact,
          PrefetchHooks Function()
        > {
  $$ContactsTableTableManager(_$AppDb db, $ContactsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ContactsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ContactsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ContactsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> phone = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> lastSeen = const Value.absent(),
                Value<String> about = const Value.absent(),
                Value<String> photo = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ContactsCompanion(
                id: id,
                phone: phone,
                name: name,
                lastSeen: lastSeen,
                about: about,
                photo: photo,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String phone,
                Value<String> name = const Value.absent(),
                Value<int> lastSeen = const Value.absent(),
                Value<String> about = const Value.absent(),
                Value<String> photo = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ContactsCompanion.insert(
                id: id,
                phone: phone,
                name: name,
                lastSeen: lastSeen,
                about: about,
                photo: photo,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ContactsTable, Contact>(table),
                  BaseReferences<_$AppDb, $ContactsTable, Contact>(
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

typedef $$ContactsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ContactsTable,
      Contact,
      $$ContactsTableFilterComposer,
      $$ContactsTableOrderingComposer,
      $$ContactsTableAnnotationComposer,
      $$ContactsTableCreateCompanionBuilder,
      $$ContactsTableUpdateCompanionBuilder,
      (Contact, BaseReferences<_$AppDb, $ContactsTable, Contact>),
      Contact,
      PrefetchHooks Function()
    >;
typedef $$ChatsTableCreateCompanionBuilder = ChatsCompanion Function({
  required String peerId,
  Value<String> lastText,
  Value<bool> lastFromMe,
  Value<String?> lastMessageId,
  Value<int> lastTs,
  Value<int> unread,
  Value<bool> pinned,
  Value<bool> isGroup,
  Value<String?> pinnedMessage,
  Value<int> pinnedUntil,
  Value<bool> archived,
  Value<int> mutedUntil,
  Value<bool> favorite,
  Value<bool> markedUnread,
  Value<int> timer,
  Value<String> wallpaper,
  Value<bool> locked,
  Value<String> liveKey,
  Value<String> peerLiveKey,
  Value<int> readReceipts,
  Value<int> deliveryReceipts,
  Value<int> lastSeenRule,
  Value<bool> keepMine,
  Value<bool> keepTheirs,
  Value<bool> guarded,
  Value<int> rowid,
});
typedef $$ChatsTableUpdateCompanionBuilder = ChatsCompanion Function({
  Value<String> peerId,
  Value<String> lastText,
  Value<bool> lastFromMe,
  Value<String?> lastMessageId,
  Value<int> lastTs,
  Value<int> unread,
  Value<bool> pinned,
  Value<bool> isGroup,
  Value<String?> pinnedMessage,
  Value<int> pinnedUntil,
  Value<bool> archived,
  Value<int> mutedUntil,
  Value<bool> favorite,
  Value<bool> markedUnread,
  Value<int> timer,
  Value<String> wallpaper,
  Value<bool> locked,
  Value<String> liveKey,
  Value<String> peerLiveKey,
  Value<int> readReceipts,
  Value<int> deliveryReceipts,
  Value<int> lastSeenRule,
  Value<bool> keepMine,
  Value<bool> keepTheirs,
  Value<bool> guarded,
  Value<int> rowid,
});

class $$ChatsTableFilterComposer extends Composer<_$AppDb, $ChatsTable> {
  $$ChatsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get peerId => $composableBuilder(
    column: $table.peerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastText => $composableBuilder(
    column: $table.lastText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get lastFromMe => $composableBuilder(
    column: $table.lastFromMe,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastMessageId => $composableBuilder(
    column: $table.lastMessageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastTs => $composableBuilder(
    column: $table.lastTs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get unread => $composableBuilder(
    column: $table.unread,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get pinned => $composableBuilder(
    column: $table.pinned,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isGroup => $composableBuilder(
    column: $table.isGroup,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pinnedMessage => $composableBuilder(
    column: $table.pinnedMessage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pinnedUntil => $composableBuilder(
    column: $table.pinnedUntil,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get mutedUntil => $composableBuilder(
    column: $table.mutedUntil,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get markedUnread => $composableBuilder(
    column: $table.markedUnread,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get timer => $composableBuilder(
    column: $table.timer,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get wallpaper => $composableBuilder(
    column: $table.wallpaper,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get locked => $composableBuilder(
    column: $table.locked,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get liveKey => $composableBuilder(
    column: $table.liveKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get peerLiveKey => $composableBuilder(
    column: $table.peerLiveKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get readReceipts => $composableBuilder(
    column: $table.readReceipts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deliveryReceipts => $composableBuilder(
    column: $table.deliveryReceipts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastSeenRule => $composableBuilder(
    column: $table.lastSeenRule,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get keepMine => $composableBuilder(
    column: $table.keepMine,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get keepTheirs => $composableBuilder(
    column: $table.keepTheirs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get guarded => $composableBuilder(
    column: $table.guarded,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ChatsTableOrderingComposer extends Composer<_$AppDb, $ChatsTable> {
  $$ChatsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get peerId => $composableBuilder(
    column: $table.peerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastText => $composableBuilder(
    column: $table.lastText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get lastFromMe => $composableBuilder(
    column: $table.lastFromMe,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastMessageId => $composableBuilder(
    column: $table.lastMessageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastTs => $composableBuilder(
    column: $table.lastTs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get unread => $composableBuilder(
    column: $table.unread,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get pinned => $composableBuilder(
    column: $table.pinned,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isGroup => $composableBuilder(
    column: $table.isGroup,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pinnedMessage => $composableBuilder(
    column: $table.pinnedMessage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pinnedUntil => $composableBuilder(
    column: $table.pinnedUntil,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get mutedUntil => $composableBuilder(
    column: $table.mutedUntil,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get favorite => $composableBuilder(
    column: $table.favorite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get markedUnread => $composableBuilder(
    column: $table.markedUnread,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get timer => $composableBuilder(
    column: $table.timer,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get wallpaper => $composableBuilder(
    column: $table.wallpaper,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get locked => $composableBuilder(
    column: $table.locked,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get liveKey => $composableBuilder(
    column: $table.liveKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get peerLiveKey => $composableBuilder(
    column: $table.peerLiveKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get readReceipts => $composableBuilder(
    column: $table.readReceipts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deliveryReceipts => $composableBuilder(
    column: $table.deliveryReceipts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastSeenRule => $composableBuilder(
    column: $table.lastSeenRule,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get keepMine => $composableBuilder(
    column: $table.keepMine,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get keepTheirs => $composableBuilder(
    column: $table.keepTheirs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get guarded => $composableBuilder(
    column: $table.guarded,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChatsTableAnnotationComposer extends Composer<_$AppDb, $ChatsTable> {
  $$ChatsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get peerId =>
      $composableBuilder(column: $table.peerId, builder: (column) => column);

  GeneratedColumn<String> get lastText =>
      $composableBuilder(column: $table.lastText, builder: (column) => column);

  GeneratedColumn<bool> get lastFromMe => $composableBuilder(
    column: $table.lastFromMe,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastMessageId => $composableBuilder(
    column: $table.lastMessageId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastTs =>
      $composableBuilder(column: $table.lastTs, builder: (column) => column);

  GeneratedColumn<int> get unread =>
      $composableBuilder(column: $table.unread, builder: (column) => column);

  GeneratedColumn<bool> get pinned =>
      $composableBuilder(column: $table.pinned, builder: (column) => column);

  GeneratedColumn<bool> get isGroup =>
      $composableBuilder(column: $table.isGroup, builder: (column) => column);

  GeneratedColumn<String> get pinnedMessage => $composableBuilder(
    column: $table.pinnedMessage,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pinnedUntil => $composableBuilder(
    column: $table.pinnedUntil,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get archived =>
      $composableBuilder(column: $table.archived, builder: (column) => column);

  GeneratedColumn<int> get mutedUntil => $composableBuilder(
    column: $table.mutedUntil,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get favorite =>
      $composableBuilder(column: $table.favorite, builder: (column) => column);

  GeneratedColumn<bool> get markedUnread => $composableBuilder(
    column: $table.markedUnread,
    builder: (column) => column,
  );

  GeneratedColumn<int> get timer =>
      $composableBuilder(column: $table.timer, builder: (column) => column);

  GeneratedColumn<String> get wallpaper =>
      $composableBuilder(column: $table.wallpaper, builder: (column) => column);

  GeneratedColumn<bool> get locked =>
      $composableBuilder(column: $table.locked, builder: (column) => column);

  GeneratedColumn<String> get liveKey =>
      $composableBuilder(column: $table.liveKey, builder: (column) => column);

  GeneratedColumn<String> get peerLiveKey => $composableBuilder(
    column: $table.peerLiveKey,
    builder: (column) => column,
  );

  GeneratedColumn<int> get readReceipts => $composableBuilder(
    column: $table.readReceipts,
    builder: (column) => column,
  );

  GeneratedColumn<int> get deliveryReceipts => $composableBuilder(
    column: $table.deliveryReceipts,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastSeenRule => $composableBuilder(
    column: $table.lastSeenRule,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get keepMine =>
      $composableBuilder(column: $table.keepMine, builder: (column) => column);

  GeneratedColumn<bool> get keepTheirs => $composableBuilder(
    column: $table.keepTheirs,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get guarded =>
      $composableBuilder(column: $table.guarded, builder: (column) => column);
}

class $$ChatsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ChatsTable,
          Chat,
          $$ChatsTableFilterComposer,
          $$ChatsTableOrderingComposer,
          $$ChatsTableAnnotationComposer,
          $$ChatsTableCreateCompanionBuilder,
          $$ChatsTableUpdateCompanionBuilder,
          (Chat, BaseReferences<_$AppDb, $ChatsTable, Chat>),
          Chat,
          PrefetchHooks Function()
        > {
  $$ChatsTableTableManager(_$AppDb db, $ChatsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChatsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChatsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChatsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> peerId = const Value.absent(),
                Value<String> lastText = const Value.absent(),
                Value<bool> lastFromMe = const Value.absent(),
                Value<String?> lastMessageId = const Value.absent(),
                Value<int> lastTs = const Value.absent(),
                Value<int> unread = const Value.absent(),
                Value<bool> pinned = const Value.absent(),
                Value<bool> isGroup = const Value.absent(),
                Value<String?> pinnedMessage = const Value.absent(),
                Value<int> pinnedUntil = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> mutedUntil = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<bool> markedUnread = const Value.absent(),
                Value<int> timer = const Value.absent(),
                Value<String> wallpaper = const Value.absent(),
                Value<bool> locked = const Value.absent(),
                Value<String> liveKey = const Value.absent(),
                Value<String> peerLiveKey = const Value.absent(),
                Value<int> readReceipts = const Value.absent(),
                Value<int> deliveryReceipts = const Value.absent(),
                Value<int> lastSeenRule = const Value.absent(),
                Value<bool> keepMine = const Value.absent(),
                Value<bool> keepTheirs = const Value.absent(),
                Value<bool> guarded = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChatsCompanion(
                peerId: peerId,
                lastText: lastText,
                lastFromMe: lastFromMe,
                lastMessageId: lastMessageId,
                lastTs: lastTs,
                unread: unread,
                pinned: pinned,
                isGroup: isGroup,
                pinnedMessage: pinnedMessage,
                pinnedUntil: pinnedUntil,
                archived: archived,
                mutedUntil: mutedUntil,
                favorite: favorite,
                markedUnread: markedUnread,
                timer: timer,
                wallpaper: wallpaper,
                locked: locked,
                liveKey: liveKey,
                peerLiveKey: peerLiveKey,
                readReceipts: readReceipts,
                deliveryReceipts: deliveryReceipts,
                lastSeenRule: lastSeenRule,
                keepMine: keepMine,
                keepTheirs: keepTheirs,
                guarded: guarded,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String peerId,
                Value<String> lastText = const Value.absent(),
                Value<bool> lastFromMe = const Value.absent(),
                Value<String?> lastMessageId = const Value.absent(),
                Value<int> lastTs = const Value.absent(),
                Value<int> unread = const Value.absent(),
                Value<bool> pinned = const Value.absent(),
                Value<bool> isGroup = const Value.absent(),
                Value<String?> pinnedMessage = const Value.absent(),
                Value<int> pinnedUntil = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> mutedUntil = const Value.absent(),
                Value<bool> favorite = const Value.absent(),
                Value<bool> markedUnread = const Value.absent(),
                Value<int> timer = const Value.absent(),
                Value<String> wallpaper = const Value.absent(),
                Value<bool> locked = const Value.absent(),
                Value<String> liveKey = const Value.absent(),
                Value<String> peerLiveKey = const Value.absent(),
                Value<int> readReceipts = const Value.absent(),
                Value<int> deliveryReceipts = const Value.absent(),
                Value<int> lastSeenRule = const Value.absent(),
                Value<bool> keepMine = const Value.absent(),
                Value<bool> keepTheirs = const Value.absent(),
                Value<bool> guarded = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChatsCompanion.insert(
                peerId: peerId,
                lastText: lastText,
                lastFromMe: lastFromMe,
                lastMessageId: lastMessageId,
                lastTs: lastTs,
                unread: unread,
                pinned: pinned,
                isGroup: isGroup,
                pinnedMessage: pinnedMessage,
                pinnedUntil: pinnedUntil,
                archived: archived,
                mutedUntil: mutedUntil,
                favorite: favorite,
                markedUnread: markedUnread,
                timer: timer,
                wallpaper: wallpaper,
                locked: locked,
                liveKey: liveKey,
                peerLiveKey: peerLiveKey,
                readReceipts: readReceipts,
                deliveryReceipts: deliveryReceipts,
                lastSeenRule: lastSeenRule,
                keepMine: keepMine,
                keepTheirs: keepTheirs,
                guarded: guarded,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChatsTable, Chat>(table),
                  BaseReferences<_$AppDb, $ChatsTable, Chat>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ChatsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ChatsTable,
      Chat,
      $$ChatsTableFilterComposer,
      $$ChatsTableOrderingComposer,
      $$ChatsTableAnnotationComposer,
      $$ChatsTableCreateCompanionBuilder,
      $$ChatsTableUpdateCompanionBuilder,
      (Chat, BaseReferences<_$AppDb, $ChatsTable, Chat>),
      Chat,
      PrefetchHooks Function()
    >;
typedef $$MessagesTableCreateCompanionBuilder = MessagesCompanion Function({
  required String id,
  required String chatId,
  required bool fromMe,
  required String body,
  Value<String> kind,
  required int ts,
  Value<int?> serverTs,
  Value<int> status,
  Value<bool> readByMe,
  Value<bool> readReceiptSent,
  Value<String?> wire,
  Value<String?> wireKind,
  Value<String?> senderId,
  Value<String?> replyTo,
  Value<int> editedAt,
  Value<bool> starred,
  Value<bool> forwarded,
  Value<int> expiresAt,
  Value<String> preview,
  Value<int?> deliveredAt,
  Value<int?> readAt,
  Value<int> rowid,
});
typedef $$MessagesTableUpdateCompanionBuilder = MessagesCompanion Function({
  Value<String> id,
  Value<String> chatId,
  Value<bool> fromMe,
  Value<String> body,
  Value<String> kind,
  Value<int> ts,
  Value<int?> serverTs,
  Value<int> status,
  Value<bool> readByMe,
  Value<bool> readReceiptSent,
  Value<String?> wire,
  Value<String?> wireKind,
  Value<String?> senderId,
  Value<String?> replyTo,
  Value<int> editedAt,
  Value<bool> starred,
  Value<bool> forwarded,
  Value<int> expiresAt,
  Value<String> preview,
  Value<int?> deliveredAt,
  Value<int?> readAt,
  Value<int> rowid,
});

class $$MessagesTableFilterComposer extends Composer<_$AppDb, $MessagesTable> {
  $$MessagesTableFilterComposer({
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

  ColumnFilters<String> get chatId => $composableBuilder(
    column: $table.chatId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get fromMe => $composableBuilder(
    column: $table.fromMe,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverTs => $composableBuilder(
    column: $table.serverTs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get readByMe => $composableBuilder(
    column: $table.readByMe,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get readReceiptSent => $composableBuilder(
    column: $table.readReceiptSent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get wire => $composableBuilder(
    column: $table.wire,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get wireKind => $composableBuilder(
    column: $table.wireKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get senderId => $composableBuilder(
    column: $table.senderId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get replyTo => $composableBuilder(
    column: $table.replyTo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get editedAt => $composableBuilder(
    column: $table.editedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get starred => $composableBuilder(
    column: $table.starred,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get forwarded => $composableBuilder(
    column: $table.forwarded,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get preview => $composableBuilder(
    column: $table.preview,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deliveredAt => $composableBuilder(
    column: $table.deliveredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get readAt => $composableBuilder(
    column: $table.readAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MessagesTableOrderingComposer
    extends Composer<_$AppDb, $MessagesTable> {
  $$MessagesTableOrderingComposer({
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

  ColumnOrderings<String> get chatId => $composableBuilder(
    column: $table.chatId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get fromMe => $composableBuilder(
    column: $table.fromMe,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverTs => $composableBuilder(
    column: $table.serverTs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get readByMe => $composableBuilder(
    column: $table.readByMe,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get readReceiptSent => $composableBuilder(
    column: $table.readReceiptSent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get wire => $composableBuilder(
    column: $table.wire,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get wireKind => $composableBuilder(
    column: $table.wireKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get senderId => $composableBuilder(
    column: $table.senderId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get replyTo => $composableBuilder(
    column: $table.replyTo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get editedAt => $composableBuilder(
    column: $table.editedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get starred => $composableBuilder(
    column: $table.starred,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get forwarded => $composableBuilder(
    column: $table.forwarded,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get preview => $composableBuilder(
    column: $table.preview,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deliveredAt => $composableBuilder(
    column: $table.deliveredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get readAt => $composableBuilder(
    column: $table.readAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MessagesTableAnnotationComposer
    extends Composer<_$AppDb, $MessagesTable> {
  $$MessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get chatId =>
      $composableBuilder(column: $table.chatId, builder: (column) => column);

  GeneratedColumn<bool> get fromMe =>
      $composableBuilder(column: $table.fromMe, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get ts =>
      $composableBuilder(column: $table.ts, builder: (column) => column);

  GeneratedColumn<int> get serverTs =>
      $composableBuilder(column: $table.serverTs, builder: (column) => column);

  GeneratedColumn<int> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<bool> get readByMe =>
      $composableBuilder(column: $table.readByMe, builder: (column) => column);

  GeneratedColumn<bool> get readReceiptSent => $composableBuilder(
    column: $table.readReceiptSent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get wire =>
      $composableBuilder(column: $table.wire, builder: (column) => column);

  GeneratedColumn<String> get wireKind =>
      $composableBuilder(column: $table.wireKind, builder: (column) => column);

  GeneratedColumn<String> get senderId =>
      $composableBuilder(column: $table.senderId, builder: (column) => column);

  GeneratedColumn<String> get replyTo =>
      $composableBuilder(column: $table.replyTo, builder: (column) => column);

  GeneratedColumn<int> get editedAt =>
      $composableBuilder(column: $table.editedAt, builder: (column) => column);

  GeneratedColumn<bool> get starred =>
      $composableBuilder(column: $table.starred, builder: (column) => column);

  GeneratedColumn<bool> get forwarded =>
      $composableBuilder(column: $table.forwarded, builder: (column) => column);

  GeneratedColumn<int> get expiresAt =>
      $composableBuilder(column: $table.expiresAt, builder: (column) => column);

  GeneratedColumn<String> get preview =>
      $composableBuilder(column: $table.preview, builder: (column) => column);

  GeneratedColumn<int> get deliveredAt => $composableBuilder(
    column: $table.deliveredAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get readAt =>
      $composableBuilder(column: $table.readAt, builder: (column) => column);
}

class $$MessagesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $MessagesTable,
          Message,
          $$MessagesTableFilterComposer,
          $$MessagesTableOrderingComposer,
          $$MessagesTableAnnotationComposer,
          $$MessagesTableCreateCompanionBuilder,
          $$MessagesTableUpdateCompanionBuilder,
          (Message, BaseReferences<_$AppDb, $MessagesTable, Message>),
          Message,
          PrefetchHooks Function()
        > {
  $$MessagesTableTableManager(_$AppDb db, $MessagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> chatId = const Value.absent(),
                Value<bool> fromMe = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> ts = const Value.absent(),
                Value<int?> serverTs = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<bool> readByMe = const Value.absent(),
                Value<bool> readReceiptSent = const Value.absent(),
                Value<String?> wire = const Value.absent(),
                Value<String?> wireKind = const Value.absent(),
                Value<String?> senderId = const Value.absent(),
                Value<String?> replyTo = const Value.absent(),
                Value<int> editedAt = const Value.absent(),
                Value<bool> starred = const Value.absent(),
                Value<bool> forwarded = const Value.absent(),
                Value<int> expiresAt = const Value.absent(),
                Value<String> preview = const Value.absent(),
                Value<int?> deliveredAt = const Value.absent(),
                Value<int?> readAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MessagesCompanion(
                id: id,
                chatId: chatId,
                fromMe: fromMe,
                body: body,
                kind: kind,
                ts: ts,
                serverTs: serverTs,
                status: status,
                readByMe: readByMe,
                readReceiptSent: readReceiptSent,
                wire: wire,
                wireKind: wireKind,
                senderId: senderId,
                replyTo: replyTo,
                editedAt: editedAt,
                starred: starred,
                forwarded: forwarded,
                expiresAt: expiresAt,
                preview: preview,
                deliveredAt: deliveredAt,
                readAt: readAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String chatId,
                required bool fromMe,
                required String body,
                Value<String> kind = const Value.absent(),
                required int ts,
                Value<int?> serverTs = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<bool> readByMe = const Value.absent(),
                Value<bool> readReceiptSent = const Value.absent(),
                Value<String?> wire = const Value.absent(),
                Value<String?> wireKind = const Value.absent(),
                Value<String?> senderId = const Value.absent(),
                Value<String?> replyTo = const Value.absent(),
                Value<int> editedAt = const Value.absent(),
                Value<bool> starred = const Value.absent(),
                Value<bool> forwarded = const Value.absent(),
                Value<int> expiresAt = const Value.absent(),
                Value<String> preview = const Value.absent(),
                Value<int?> deliveredAt = const Value.absent(),
                Value<int?> readAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MessagesCompanion.insert(
                id: id,
                chatId: chatId,
                fromMe: fromMe,
                body: body,
                kind: kind,
                ts: ts,
                serverTs: serverTs,
                status: status,
                readByMe: readByMe,
                readReceiptSent: readReceiptSent,
                wire: wire,
                wireKind: wireKind,
                senderId: senderId,
                replyTo: replyTo,
                editedAt: editedAt,
                starred: starred,
                forwarded: forwarded,
                expiresAt: expiresAt,
                preview: preview,
                deliveredAt: deliveredAt,
                readAt: readAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MessagesTable, Message>(table),
                  BaseReferences<_$AppDb, $MessagesTable, Message>(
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

typedef $$MessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $MessagesTable,
      Message,
      $$MessagesTableFilterComposer,
      $$MessagesTableOrderingComposer,
      $$MessagesTableAnnotationComposer,
      $$MessagesTableCreateCompanionBuilder,
      $$MessagesTableUpdateCompanionBuilder,
      (Message, BaseReferences<_$AppDb, $MessagesTable, Message>),
      Message,
      PrefetchHooks Function()
    >;
typedef $$SignalKvTableCreateCompanionBuilder = SignalKvCompanion Function({
  required String key,
  required Uint8List value,
  Value<int> rowid,
});
typedef $$SignalKvTableUpdateCompanionBuilder = SignalKvCompanion Function({
  Value<String> key,
  Value<Uint8List> value,
  Value<int> rowid,
});

class $$SignalKvTableFilterComposer extends Composer<_$AppDb, $SignalKvTable> {
  $$SignalKvTableFilterComposer({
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

  ColumnFilters<Uint8List> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SignalKvTableOrderingComposer
    extends Composer<_$AppDb, $SignalKvTable> {
  $$SignalKvTableOrderingComposer({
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

  ColumnOrderings<Uint8List> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SignalKvTableAnnotationComposer
    extends Composer<_$AppDb, $SignalKvTable> {
  $$SignalKvTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<Uint8List> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SignalKvTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SignalKvTable,
          SignalKvData,
          $$SignalKvTableFilterComposer,
          $$SignalKvTableOrderingComposer,
          $$SignalKvTableAnnotationComposer,
          $$SignalKvTableCreateCompanionBuilder,
          $$SignalKvTableUpdateCompanionBuilder,
          (SignalKvData, BaseReferences<_$AppDb, $SignalKvTable, SignalKvData>),
          SignalKvData,
          PrefetchHooks Function()
        > {
  $$SignalKvTableTableManager(_$AppDb db, $SignalKvTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SignalKvTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SignalKvTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SignalKvTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<Uint8List> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => SignalKvCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required Uint8List value,
            Value<int> rowid = const Value.absent(),
          }) => SignalKvCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SignalKvTable, SignalKvData>(table),
                  BaseReferences<_$AppDb, $SignalKvTable, SignalKvData>(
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

typedef $$SignalKvTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SignalKvTable,
      SignalKvData,
      $$SignalKvTableFilterComposer,
      $$SignalKvTableOrderingComposer,
      $$SignalKvTableAnnotationComposer,
      $$SignalKvTableCreateCompanionBuilder,
      $$SignalKvTableUpdateCompanionBuilder,
      (SignalKvData, BaseReferences<_$AppDb, $SignalKvTable, SignalKvData>),
      SignalKvData,
      PrefetchHooks Function()
    >;
typedef $$SignalPreKeysTableCreateCompanionBuilder =
    SignalPreKeysCompanion Function({Value<int> id, required Uint8List record});
typedef $$SignalPreKeysTableUpdateCompanionBuilder =
    SignalPreKeysCompanion Function({Value<int> id, Value<Uint8List> record});

class $$SignalPreKeysTableFilterComposer
    extends Composer<_$AppDb, $SignalPreKeysTable> {
  $$SignalPreKeysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get record => $composableBuilder(
    column: $table.record,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SignalPreKeysTableOrderingComposer
    extends Composer<_$AppDb, $SignalPreKeysTable> {
  $$SignalPreKeysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get record => $composableBuilder(
    column: $table.record,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SignalPreKeysTableAnnotationComposer
    extends Composer<_$AppDb, $SignalPreKeysTable> {
  $$SignalPreKeysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<Uint8List> get record =>
      $composableBuilder(column: $table.record, builder: (column) => column);
}

class $$SignalPreKeysTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SignalPreKeysTable,
          SignalPreKey,
          $$SignalPreKeysTableFilterComposer,
          $$SignalPreKeysTableOrderingComposer,
          $$SignalPreKeysTableAnnotationComposer,
          $$SignalPreKeysTableCreateCompanionBuilder,
          $$SignalPreKeysTableUpdateCompanionBuilder,
          (
            SignalPreKey,
            BaseReferences<_$AppDb, $SignalPreKeysTable, SignalPreKey>,
          ),
          SignalPreKey,
          PrefetchHooks Function()
        > {
  $$SignalPreKeysTableTableManager(_$AppDb db, $SignalPreKeysTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SignalPreKeysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SignalPreKeysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SignalPreKeysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<Uint8List> record = const Value.absent(),
          }) => SignalPreKeysCompanion(id: id, record: record),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required Uint8List record,
          }) => SignalPreKeysCompanion.insert(id: id, record: record),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SignalPreKeysTable, SignalPreKey>(table),
                  BaseReferences<_$AppDb, $SignalPreKeysTable, SignalPreKey>(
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

typedef $$SignalPreKeysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SignalPreKeysTable,
      SignalPreKey,
      $$SignalPreKeysTableFilterComposer,
      $$SignalPreKeysTableOrderingComposer,
      $$SignalPreKeysTableAnnotationComposer,
      $$SignalPreKeysTableCreateCompanionBuilder,
      $$SignalPreKeysTableUpdateCompanionBuilder,
      (
        SignalPreKey,
        BaseReferences<_$AppDb, $SignalPreKeysTable, SignalPreKey>,
      ),
      SignalPreKey,
      PrefetchHooks Function()
    >;
typedef $$SignalSignedPreKeysTableCreateCompanionBuilder =
    SignalSignedPreKeysCompanion Function({
      Value<int> id,
      required Uint8List record,
    });
typedef $$SignalSignedPreKeysTableUpdateCompanionBuilder =
    SignalSignedPreKeysCompanion Function({
      Value<int> id,
      Value<Uint8List> record,
    });

class $$SignalSignedPreKeysTableFilterComposer
    extends Composer<_$AppDb, $SignalSignedPreKeysTable> {
  $$SignalSignedPreKeysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get record => $composableBuilder(
    column: $table.record,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SignalSignedPreKeysTableOrderingComposer
    extends Composer<_$AppDb, $SignalSignedPreKeysTable> {
  $$SignalSignedPreKeysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get record => $composableBuilder(
    column: $table.record,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SignalSignedPreKeysTableAnnotationComposer
    extends Composer<_$AppDb, $SignalSignedPreKeysTable> {
  $$SignalSignedPreKeysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<Uint8List> get record =>
      $composableBuilder(column: $table.record, builder: (column) => column);
}

class $$SignalSignedPreKeysTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SignalSignedPreKeysTable,
          SignalSignedPreKey,
          $$SignalSignedPreKeysTableFilterComposer,
          $$SignalSignedPreKeysTableOrderingComposer,
          $$SignalSignedPreKeysTableAnnotationComposer,
          $$SignalSignedPreKeysTableCreateCompanionBuilder,
          $$SignalSignedPreKeysTableUpdateCompanionBuilder,
          (
            SignalSignedPreKey,
            BaseReferences<
              _$AppDb,
              $SignalSignedPreKeysTable,
              SignalSignedPreKey
            >,
          ),
          SignalSignedPreKey,
          PrefetchHooks Function()
        > {
  $$SignalSignedPreKeysTableTableManager(
    _$AppDb db,
    $SignalSignedPreKeysTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SignalSignedPreKeysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SignalSignedPreKeysTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$SignalSignedPreKeysTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<Uint8List> record = const Value.absent(),
          }) => SignalSignedPreKeysCompanion(id: id, record: record),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required Uint8List record,
          }) => SignalSignedPreKeysCompanion.insert(id: id, record: record),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SignalSignedPreKeysTable, SignalSignedPreKey>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDb,
                    $SignalSignedPreKeysTable,
                    SignalSignedPreKey
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SignalSignedPreKeysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SignalSignedPreKeysTable,
      SignalSignedPreKey,
      $$SignalSignedPreKeysTableFilterComposer,
      $$SignalSignedPreKeysTableOrderingComposer,
      $$SignalSignedPreKeysTableAnnotationComposer,
      $$SignalSignedPreKeysTableCreateCompanionBuilder,
      $$SignalSignedPreKeysTableUpdateCompanionBuilder,
      (
        SignalSignedPreKey,
        BaseReferences<_$AppDb, $SignalSignedPreKeysTable, SignalSignedPreKey>,
      ),
      SignalSignedPreKey,
      PrefetchHooks Function()
    >;
typedef $$SignalSessionsTableCreateCompanionBuilder =
    SignalSessionsCompanion Function({
      required String address,
      required Uint8List record,
      Value<int> rowid,
    });
typedef $$SignalSessionsTableUpdateCompanionBuilder =
    SignalSessionsCompanion Function({
      Value<String> address,
      Value<Uint8List> record,
      Value<int> rowid,
    });

class $$SignalSessionsTableFilterComposer
    extends Composer<_$AppDb, $SignalSessionsTable> {
  $$SignalSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get record => $composableBuilder(
    column: $table.record,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SignalSessionsTableOrderingComposer
    extends Composer<_$AppDb, $SignalSessionsTable> {
  $$SignalSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get record => $composableBuilder(
    column: $table.record,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SignalSessionsTableAnnotationComposer
    extends Composer<_$AppDb, $SignalSessionsTable> {
  $$SignalSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get address =>
      $composableBuilder(column: $table.address, builder: (column) => column);

  GeneratedColumn<Uint8List> get record =>
      $composableBuilder(column: $table.record, builder: (column) => column);
}

class $$SignalSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SignalSessionsTable,
          SignalSession,
          $$SignalSessionsTableFilterComposer,
          $$SignalSessionsTableOrderingComposer,
          $$SignalSessionsTableAnnotationComposer,
          $$SignalSessionsTableCreateCompanionBuilder,
          $$SignalSessionsTableUpdateCompanionBuilder,
          (
            SignalSession,
            BaseReferences<_$AppDb, $SignalSessionsTable, SignalSession>,
          ),
          SignalSession,
          PrefetchHooks Function()
        > {
  $$SignalSessionsTableTableManager(_$AppDb db, $SignalSessionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SignalSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SignalSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SignalSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> address = const Value.absent(),
                Value<Uint8List> record = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SignalSessionsCompanion(
                address: address,
                record: record,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String address,
                required Uint8List record,
                Value<int> rowid = const Value.absent(),
              }) => SignalSessionsCompanion.insert(
                address: address,
                record: record,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SignalSessionsTable, SignalSession>(table),
                  BaseReferences<_$AppDb, $SignalSessionsTable, SignalSession>(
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

typedef $$SignalSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SignalSessionsTable,
      SignalSession,
      $$SignalSessionsTableFilterComposer,
      $$SignalSessionsTableOrderingComposer,
      $$SignalSessionsTableAnnotationComposer,
      $$SignalSessionsTableCreateCompanionBuilder,
      $$SignalSessionsTableUpdateCompanionBuilder,
      (
        SignalSession,
        BaseReferences<_$AppDb, $SignalSessionsTable, SignalSession>,
      ),
      SignalSession,
      PrefetchHooks Function()
    >;
typedef $$SignalIdentitiesTableCreateCompanionBuilder =
    SignalIdentitiesCompanion Function({
      required String address,
      required Uint8List identityKey,
      Value<int> rowid,
    });
typedef $$SignalIdentitiesTableUpdateCompanionBuilder =
    SignalIdentitiesCompanion Function({
      Value<String> address,
      Value<Uint8List> identityKey,
      Value<int> rowid,
    });

class $$SignalIdentitiesTableFilterComposer
    extends Composer<_$AppDb, $SignalIdentitiesTable> {
  $$SignalIdentitiesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get identityKey => $composableBuilder(
    column: $table.identityKey,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SignalIdentitiesTableOrderingComposer
    extends Composer<_$AppDb, $SignalIdentitiesTable> {
  $$SignalIdentitiesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get identityKey => $composableBuilder(
    column: $table.identityKey,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SignalIdentitiesTableAnnotationComposer
    extends Composer<_$AppDb, $SignalIdentitiesTable> {
  $$SignalIdentitiesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get address =>
      $composableBuilder(column: $table.address, builder: (column) => column);

  GeneratedColumn<Uint8List> get identityKey => $composableBuilder(
    column: $table.identityKey,
    builder: (column) => column,
  );
}

class $$SignalIdentitiesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SignalIdentitiesTable,
          SignalIdentity,
          $$SignalIdentitiesTableFilterComposer,
          $$SignalIdentitiesTableOrderingComposer,
          $$SignalIdentitiesTableAnnotationComposer,
          $$SignalIdentitiesTableCreateCompanionBuilder,
          $$SignalIdentitiesTableUpdateCompanionBuilder,
          (
            SignalIdentity,
            BaseReferences<_$AppDb, $SignalIdentitiesTable, SignalIdentity>,
          ),
          SignalIdentity,
          PrefetchHooks Function()
        > {
  $$SignalIdentitiesTableTableManager(_$AppDb db, $SignalIdentitiesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SignalIdentitiesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SignalIdentitiesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SignalIdentitiesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> address = const Value.absent(),
                Value<Uint8List> identityKey = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SignalIdentitiesCompanion(
                address: address,
                identityKey: identityKey,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String address,
                required Uint8List identityKey,
                Value<int> rowid = const Value.absent(),
              }) => SignalIdentitiesCompanion.insert(
                address: address,
                identityKey: identityKey,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SignalIdentitiesTable, SignalIdentity>(table),
                  BaseReferences<
                    _$AppDb,
                    $SignalIdentitiesTable,
                    SignalIdentity
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SignalIdentitiesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SignalIdentitiesTable,
      SignalIdentity,
      $$SignalIdentitiesTableFilterComposer,
      $$SignalIdentitiesTableOrderingComposer,
      $$SignalIdentitiesTableAnnotationComposer,
      $$SignalIdentitiesTableCreateCompanionBuilder,
      $$SignalIdentitiesTableUpdateCompanionBuilder,
      (
        SignalIdentity,
        BaseReferences<_$AppDb, $SignalIdentitiesTable, SignalIdentity>,
      ),
      SignalIdentity,
      PrefetchHooks Function()
    >;
typedef $$MediaCacheTableCreateCompanionBuilder = MediaCacheCompanion Function({
  required String key,
  required String mime,
  required Uint8List bytes,
  Value<int> rowid,
});
typedef $$MediaCacheTableUpdateCompanionBuilder = MediaCacheCompanion Function({
  Value<String> key,
  Value<String> mime,
  Value<Uint8List> bytes,
  Value<int> rowid,
});

class $$MediaCacheTableFilterComposer
    extends Composer<_$AppDb, $MediaCacheTable> {
  $$MediaCacheTableFilterComposer({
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

  ColumnFilters<String> get mime => $composableBuilder(
    column: $table.mime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get bytes => $composableBuilder(
    column: $table.bytes,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MediaCacheTableOrderingComposer
    extends Composer<_$AppDb, $MediaCacheTable> {
  $$MediaCacheTableOrderingComposer({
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

  ColumnOrderings<String> get mime => $composableBuilder(
    column: $table.mime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get bytes => $composableBuilder(
    column: $table.bytes,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MediaCacheTableAnnotationComposer
    extends Composer<_$AppDb, $MediaCacheTable> {
  $$MediaCacheTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get mime =>
      $composableBuilder(column: $table.mime, builder: (column) => column);

  GeneratedColumn<Uint8List> get bytes =>
      $composableBuilder(column: $table.bytes, builder: (column) => column);
}

class $$MediaCacheTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $MediaCacheTable,
          MediaCacheData,
          $$MediaCacheTableFilterComposer,
          $$MediaCacheTableOrderingComposer,
          $$MediaCacheTableAnnotationComposer,
          $$MediaCacheTableCreateCompanionBuilder,
          $$MediaCacheTableUpdateCompanionBuilder,
          (
            MediaCacheData,
            BaseReferences<_$AppDb, $MediaCacheTable, MediaCacheData>,
          ),
          MediaCacheData,
          PrefetchHooks Function()
        > {
  $$MediaCacheTableTableManager(_$AppDb db, $MediaCacheTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MediaCacheTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MediaCacheTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MediaCacheTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> mime = const Value.absent(),
                Value<Uint8List> bytes = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MediaCacheCompanion(
                key: key,
                mime: mime,
                bytes: bytes,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String mime,
                required Uint8List bytes,
                Value<int> rowid = const Value.absent(),
              }) => MediaCacheCompanion.insert(
                key: key,
                mime: mime,
                bytes: bytes,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MediaCacheTable, MediaCacheData>(table),
                  BaseReferences<_$AppDb, $MediaCacheTable, MediaCacheData>(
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

typedef $$MediaCacheTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $MediaCacheTable,
      MediaCacheData,
      $$MediaCacheTableFilterComposer,
      $$MediaCacheTableOrderingComposer,
      $$MediaCacheTableAnnotationComposer,
      $$MediaCacheTableCreateCompanionBuilder,
      $$MediaCacheTableUpdateCompanionBuilder,
      (
        MediaCacheData,
        BaseReferences<_$AppDb, $MediaCacheTable, MediaCacheData>,
      ),
      MediaCacheData,
      PrefetchHooks Function()
    >;
typedef $$GroupsTableCreateCompanionBuilder = GroupsCompanion Function({
  required String id,
  required String name,
  required String createdBy,
  required int createdAt,
  Value<String> admins,
  Value<String> description,
  Value<String> photo,
  Value<String> perms,
  Value<String> invite,
  Value<int> rowid,
});
typedef $$GroupsTableUpdateCompanionBuilder = GroupsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> createdBy,
  Value<int> createdAt,
  Value<String> admins,
  Value<String> description,
  Value<String> photo,
  Value<String> perms,
  Value<String> invite,
  Value<int> rowid,
});

class $$GroupsTableFilterComposer extends Composer<_$AppDb, $GroupsTable> {
  $$GroupsTableFilterComposer({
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

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get admins => $composableBuilder(
    column: $table.admins,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photo => $composableBuilder(
    column: $table.photo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get perms => $composableBuilder(
    column: $table.perms,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get invite => $composableBuilder(
    column: $table.invite,
    builder: (column) => ColumnFilters(column),
  );
}

class $$GroupsTableOrderingComposer extends Composer<_$AppDb, $GroupsTable> {
  $$GroupsTableOrderingComposer({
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

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get admins => $composableBuilder(
    column: $table.admins,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photo => $composableBuilder(
    column: $table.photo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get perms => $composableBuilder(
    column: $table.perms,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get invite => $composableBuilder(
    column: $table.invite,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$GroupsTableAnnotationComposer extends Composer<_$AppDb, $GroupsTable> {
  $$GroupsTableAnnotationComposer({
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

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get admins =>
      $composableBuilder(column: $table.admins, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get photo =>
      $composableBuilder(column: $table.photo, builder: (column) => column);

  GeneratedColumn<String> get perms =>
      $composableBuilder(column: $table.perms, builder: (column) => column);

  GeneratedColumn<String> get invite =>
      $composableBuilder(column: $table.invite, builder: (column) => column);
}

class $$GroupsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $GroupsTable,
          Group,
          $$GroupsTableFilterComposer,
          $$GroupsTableOrderingComposer,
          $$GroupsTableAnnotationComposer,
          $$GroupsTableCreateCompanionBuilder,
          $$GroupsTableUpdateCompanionBuilder,
          (Group, BaseReferences<_$AppDb, $GroupsTable, Group>),
          Group,
          PrefetchHooks Function()
        > {
  $$GroupsTableTableManager(_$AppDb db, $GroupsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GroupsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GroupsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GroupsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<String> admins = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String> photo = const Value.absent(),
                Value<String> perms = const Value.absent(),
                Value<String> invite = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GroupsCompanion(
                id: id,
                name: name,
                createdBy: createdBy,
                createdAt: createdAt,
                admins: admins,
                description: description,
                photo: photo,
                perms: perms,
                invite: invite,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String createdBy,
                required int createdAt,
                Value<String> admins = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String> photo = const Value.absent(),
                Value<String> perms = const Value.absent(),
                Value<String> invite = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GroupsCompanion.insert(
                id: id,
                name: name,
                createdBy: createdBy,
                createdAt: createdAt,
                admins: admins,
                description: description,
                photo: photo,
                perms: perms,
                invite: invite,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GroupsTable, Group>(table),
                  BaseReferences<_$AppDb, $GroupsTable, Group>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$GroupsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $GroupsTable,
      Group,
      $$GroupsTableFilterComposer,
      $$GroupsTableOrderingComposer,
      $$GroupsTableAnnotationComposer,
      $$GroupsTableCreateCompanionBuilder,
      $$GroupsTableUpdateCompanionBuilder,
      (Group, BaseReferences<_$AppDb, $GroupsTable, Group>),
      Group,
      PrefetchHooks Function()
    >;
typedef $$GroupMembersTableCreateCompanionBuilder =
    GroupMembersCompanion Function({
      required String groupId,
      required String userId,
      Value<int> rowid,
    });
typedef $$GroupMembersTableUpdateCompanionBuilder =
    GroupMembersCompanion Function({
      Value<String> groupId,
      Value<String> userId,
      Value<int> rowid,
    });

class $$GroupMembersTableFilterComposer
    extends Composer<_$AppDb, $GroupMembersTable> {
  $$GroupMembersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$GroupMembersTableOrderingComposer
    extends Composer<_$AppDb, $GroupMembersTable> {
  $$GroupMembersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$GroupMembersTableAnnotationComposer
    extends Composer<_$AppDb, $GroupMembersTable> {
  $$GroupMembersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get groupId =>
      $composableBuilder(column: $table.groupId, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);
}

class $$GroupMembersTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $GroupMembersTable,
          GroupMember,
          $$GroupMembersTableFilterComposer,
          $$GroupMembersTableOrderingComposer,
          $$GroupMembersTableAnnotationComposer,
          $$GroupMembersTableCreateCompanionBuilder,
          $$GroupMembersTableUpdateCompanionBuilder,
          (
            GroupMember,
            BaseReferences<_$AppDb, $GroupMembersTable, GroupMember>,
          ),
          GroupMember,
          PrefetchHooks Function()
        > {
  $$GroupMembersTableTableManager(_$AppDb db, $GroupMembersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GroupMembersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GroupMembersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GroupMembersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> groupId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GroupMembersCompanion(
                groupId: groupId,
                userId: userId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String groupId,
                required String userId,
                Value<int> rowid = const Value.absent(),
              }) => GroupMembersCompanion.insert(
                groupId: groupId,
                userId: userId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GroupMembersTable, GroupMember>(table),
                  BaseReferences<_$AppDb, $GroupMembersTable, GroupMember>(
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

typedef $$GroupMembersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $GroupMembersTable,
      GroupMember,
      $$GroupMembersTableFilterComposer,
      $$GroupMembersTableOrderingComposer,
      $$GroupMembersTableAnnotationComposer,
      $$GroupMembersTableCreateCompanionBuilder,
      $$GroupMembersTableUpdateCompanionBuilder,
      (GroupMember, BaseReferences<_$AppDb, $GroupMembersTable, GroupMember>),
      GroupMember,
      PrefetchHooks Function()
    >;
typedef $$GroupReceiptsTableCreateCompanionBuilder =
    GroupReceiptsCompanion Function({
      required String messageId,
      required String userId,
      required int status,
      Value<int?> deliveredAt,
      Value<int?> readAt,
      Value<int> rowid,
    });
typedef $$GroupReceiptsTableUpdateCompanionBuilder =
    GroupReceiptsCompanion Function({
      Value<String> messageId,
      Value<String> userId,
      Value<int> status,
      Value<int?> deliveredAt,
      Value<int?> readAt,
      Value<int> rowid,
    });

class $$GroupReceiptsTableFilterComposer
    extends Composer<_$AppDb, $GroupReceiptsTable> {
  $$GroupReceiptsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deliveredAt => $composableBuilder(
    column: $table.deliveredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get readAt => $composableBuilder(
    column: $table.readAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$GroupReceiptsTableOrderingComposer
    extends Composer<_$AppDb, $GroupReceiptsTable> {
  $$GroupReceiptsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deliveredAt => $composableBuilder(
    column: $table.deliveredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get readAt => $composableBuilder(
    column: $table.readAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$GroupReceiptsTableAnnotationComposer
    extends Composer<_$AppDb, $GroupReceiptsTable> {
  $$GroupReceiptsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<int> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get deliveredAt => $composableBuilder(
    column: $table.deliveredAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get readAt =>
      $composableBuilder(column: $table.readAt, builder: (column) => column);
}

class $$GroupReceiptsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $GroupReceiptsTable,
          GroupReceipt,
          $$GroupReceiptsTableFilterComposer,
          $$GroupReceiptsTableOrderingComposer,
          $$GroupReceiptsTableAnnotationComposer,
          $$GroupReceiptsTableCreateCompanionBuilder,
          $$GroupReceiptsTableUpdateCompanionBuilder,
          (
            GroupReceipt,
            BaseReferences<_$AppDb, $GroupReceiptsTable, GroupReceipt>,
          ),
          GroupReceipt,
          PrefetchHooks Function()
        > {
  $$GroupReceiptsTableTableManager(_$AppDb db, $GroupReceiptsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GroupReceiptsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GroupReceiptsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GroupReceiptsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> messageId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<int?> deliveredAt = const Value.absent(),
                Value<int?> readAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GroupReceiptsCompanion(
                messageId: messageId,
                userId: userId,
                status: status,
                deliveredAt: deliveredAt,
                readAt: readAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String messageId,
                required String userId,
                required int status,
                Value<int?> deliveredAt = const Value.absent(),
                Value<int?> readAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GroupReceiptsCompanion.insert(
                messageId: messageId,
                userId: userId,
                status: status,
                deliveredAt: deliveredAt,
                readAt: readAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GroupReceiptsTable, GroupReceipt>(table),
                  BaseReferences<_$AppDb, $GroupReceiptsTable, GroupReceipt>(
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

typedef $$GroupReceiptsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $GroupReceiptsTable,
      GroupReceipt,
      $$GroupReceiptsTableFilterComposer,
      $$GroupReceiptsTableOrderingComposer,
      $$GroupReceiptsTableAnnotationComposer,
      $$GroupReceiptsTableCreateCompanionBuilder,
      $$GroupReceiptsTableUpdateCompanionBuilder,
      (
        GroupReceipt,
        BaseReferences<_$AppDb, $GroupReceiptsTable, GroupReceipt>,
      ),
      GroupReceipt,
      PrefetchHooks Function()
    >;
typedef $$StatusesTableCreateCompanionBuilder = StatusesCompanion Function({
  required String id,
  required String userId,
  required String kind,
  required String body,
  Value<int> color,
  required int ts,
  Value<bool> viewed,
  Value<int> rowid,
});
typedef $$StatusesTableUpdateCompanionBuilder = StatusesCompanion Function({
  Value<String> id,
  Value<String> userId,
  Value<String> kind,
  Value<String> body,
  Value<int> color,
  Value<int> ts,
  Value<bool> viewed,
  Value<int> rowid,
});

class $$StatusesTableFilterComposer extends Composer<_$AppDb, $StatusesTable> {
  $$StatusesTableFilterComposer({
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

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get viewed => $composableBuilder(
    column: $table.viewed,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StatusesTableOrderingComposer
    extends Composer<_$AppDb, $StatusesTable> {
  $$StatusesTableOrderingComposer({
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

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get viewed => $composableBuilder(
    column: $table.viewed,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StatusesTableAnnotationComposer
    extends Composer<_$AppDb, $StatusesTable> {
  $$StatusesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<int> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<int> get ts =>
      $composableBuilder(column: $table.ts, builder: (column) => column);

  GeneratedColumn<bool> get viewed =>
      $composableBuilder(column: $table.viewed, builder: (column) => column);
}

class $$StatusesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $StatusesTable,
          StatusUpdate,
          $$StatusesTableFilterComposer,
          $$StatusesTableOrderingComposer,
          $$StatusesTableAnnotationComposer,
          $$StatusesTableCreateCompanionBuilder,
          $$StatusesTableUpdateCompanionBuilder,
          (StatusUpdate, BaseReferences<_$AppDb, $StatusesTable, StatusUpdate>),
          StatusUpdate,
          PrefetchHooks Function()
        > {
  $$StatusesTableTableManager(_$AppDb db, $StatusesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StatusesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StatusesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StatusesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<int> color = const Value.absent(),
                Value<int> ts = const Value.absent(),
                Value<bool> viewed = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StatusesCompanion(
                id: id,
                userId: userId,
                kind: kind,
                body: body,
                color: color,
                ts: ts,
                viewed: viewed,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String userId,
                required String kind,
                required String body,
                Value<int> color = const Value.absent(),
                required int ts,
                Value<bool> viewed = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StatusesCompanion.insert(
                id: id,
                userId: userId,
                kind: kind,
                body: body,
                color: color,
                ts: ts,
                viewed: viewed,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StatusesTable, StatusUpdate>(table),
                  BaseReferences<_$AppDb, $StatusesTable, StatusUpdate>(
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

typedef $$StatusesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $StatusesTable,
      StatusUpdate,
      $$StatusesTableFilterComposer,
      $$StatusesTableOrderingComposer,
      $$StatusesTableAnnotationComposer,
      $$StatusesTableCreateCompanionBuilder,
      $$StatusesTableUpdateCompanionBuilder,
      (StatusUpdate, BaseReferences<_$AppDb, $StatusesTable, StatusUpdate>),
      StatusUpdate,
      PrefetchHooks Function()
    >;
typedef $$CallLogTableCreateCompanionBuilder = CallLogCompanion Function({
  required String id,
  required String peerId,
  required bool video,
  required bool outgoing,
  required int ts,
  Value<int> seconds,
  required String result,
  Value<int> rowid,
});
typedef $$CallLogTableUpdateCompanionBuilder = CallLogCompanion Function({
  Value<String> id,
  Value<String> peerId,
  Value<bool> video,
  Value<bool> outgoing,
  Value<int> ts,
  Value<int> seconds,
  Value<String> result,
  Value<int> rowid,
});

class $$CallLogTableFilterComposer extends Composer<_$AppDb, $CallLogTable> {
  $$CallLogTableFilterComposer({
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

  ColumnFilters<String> get peerId => $composableBuilder(
    column: $table.peerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get video => $composableBuilder(
    column: $table.video,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get outgoing => $composableBuilder(
    column: $table.outgoing,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seconds => $composableBuilder(
    column: $table.seconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get result => $composableBuilder(
    column: $table.result,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CallLogTableOrderingComposer extends Composer<_$AppDb, $CallLogTable> {
  $$CallLogTableOrderingComposer({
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

  ColumnOrderings<String> get peerId => $composableBuilder(
    column: $table.peerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get video => $composableBuilder(
    column: $table.video,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get outgoing => $composableBuilder(
    column: $table.outgoing,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seconds => $composableBuilder(
    column: $table.seconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get result => $composableBuilder(
    column: $table.result,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CallLogTableAnnotationComposer
    extends Composer<_$AppDb, $CallLogTable> {
  $$CallLogTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get peerId =>
      $composableBuilder(column: $table.peerId, builder: (column) => column);

  GeneratedColumn<bool> get video =>
      $composableBuilder(column: $table.video, builder: (column) => column);

  GeneratedColumn<bool> get outgoing =>
      $composableBuilder(column: $table.outgoing, builder: (column) => column);

  GeneratedColumn<int> get ts =>
      $composableBuilder(column: $table.ts, builder: (column) => column);

  GeneratedColumn<int> get seconds =>
      $composableBuilder(column: $table.seconds, builder: (column) => column);

  GeneratedColumn<String> get result =>
      $composableBuilder(column: $table.result, builder: (column) => column);
}

class $$CallLogTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $CallLogTable,
          CallLogData,
          $$CallLogTableFilterComposer,
          $$CallLogTableOrderingComposer,
          $$CallLogTableAnnotationComposer,
          $$CallLogTableCreateCompanionBuilder,
          $$CallLogTableUpdateCompanionBuilder,
          (CallLogData, BaseReferences<_$AppDb, $CallLogTable, CallLogData>),
          CallLogData,
          PrefetchHooks Function()
        > {
  $$CallLogTableTableManager(_$AppDb db, $CallLogTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CallLogTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CallLogTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CallLogTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> peerId = const Value.absent(),
                Value<bool> video = const Value.absent(),
                Value<bool> outgoing = const Value.absent(),
                Value<int> ts = const Value.absent(),
                Value<int> seconds = const Value.absent(),
                Value<String> result = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CallLogCompanion(
                id: id,
                peerId: peerId,
                video: video,
                outgoing: outgoing,
                ts: ts,
                seconds: seconds,
                result: result,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String peerId,
                required bool video,
                required bool outgoing,
                required int ts,
                Value<int> seconds = const Value.absent(),
                required String result,
                Value<int> rowid = const Value.absent(),
              }) => CallLogCompanion.insert(
                id: id,
                peerId: peerId,
                video: video,
                outgoing: outgoing,
                ts: ts,
                seconds: seconds,
                result: result,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CallLogTable, CallLogData>(table),
                  BaseReferences<_$AppDb, $CallLogTable, CallLogData>(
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

typedef $$CallLogTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $CallLogTable,
      CallLogData,
      $$CallLogTableFilterComposer,
      $$CallLogTableOrderingComposer,
      $$CallLogTableAnnotationComposer,
      $$CallLogTableCreateCompanionBuilder,
      $$CallLogTableUpdateCompanionBuilder,
      (CallLogData, BaseReferences<_$AppDb, $CallLogTable, CallLogData>),
      CallLogData,
      PrefetchHooks Function()
    >;
typedef $$ReactionsTableCreateCompanionBuilder = ReactionsCompanion Function({
  required String messageId,
  required String userId,
  required String emoji,
  Value<int> rowid,
});
typedef $$ReactionsTableUpdateCompanionBuilder = ReactionsCompanion Function({
  Value<String> messageId,
  Value<String> userId,
  Value<String> emoji,
  Value<int> rowid,
});

class $$ReactionsTableFilterComposer
    extends Composer<_$AppDb, $ReactionsTable> {
  $$ReactionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get emoji => $composableBuilder(
    column: $table.emoji,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReactionsTableOrderingComposer
    extends Composer<_$AppDb, $ReactionsTable> {
  $$ReactionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get emoji => $composableBuilder(
    column: $table.emoji,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReactionsTableAnnotationComposer
    extends Composer<_$AppDb, $ReactionsTable> {
  $$ReactionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get emoji =>
      $composableBuilder(column: $table.emoji, builder: (column) => column);
}

class $$ReactionsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ReactionsTable,
          Reaction,
          $$ReactionsTableFilterComposer,
          $$ReactionsTableOrderingComposer,
          $$ReactionsTableAnnotationComposer,
          $$ReactionsTableCreateCompanionBuilder,
          $$ReactionsTableUpdateCompanionBuilder,
          (Reaction, BaseReferences<_$AppDb, $ReactionsTable, Reaction>),
          Reaction,
          PrefetchHooks Function()
        > {
  $$ReactionsTableTableManager(_$AppDb db, $ReactionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReactionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReactionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReactionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> messageId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> emoji = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReactionsCompanion(
                messageId: messageId,
                userId: userId,
                emoji: emoji,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String messageId,
                required String userId,
                required String emoji,
                Value<int> rowid = const Value.absent(),
              }) => ReactionsCompanion.insert(
                messageId: messageId,
                userId: userId,
                emoji: emoji,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReactionsTable, Reaction>(table),
                  BaseReferences<_$AppDb, $ReactionsTable, Reaction>(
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

typedef $$ReactionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ReactionsTable,
      Reaction,
      $$ReactionsTableFilterComposer,
      $$ReactionsTableOrderingComposer,
      $$ReactionsTableAnnotationComposer,
      $$ReactionsTableCreateCompanionBuilder,
      $$ReactionsTableUpdateCompanionBuilder,
      (Reaction, BaseReferences<_$AppDb, $ReactionsTable, Reaction>),
      Reaction,
      PrefetchHooks Function()
    >;
typedef $$ControlOutboxTableCreateCompanionBuilder =
    ControlOutboxCompanion Function({
      required String id,
      required String toUser,
      required String kind,
      required String body,
      Value<String> extra,
      required int ts,
      Value<String?> wire,
      Value<String?> wireKind,
      Value<int> rowid,
    });
typedef $$ControlOutboxTableUpdateCompanionBuilder =
    ControlOutboxCompanion Function({
      Value<String> id,
      Value<String> toUser,
      Value<String> kind,
      Value<String> body,
      Value<String> extra,
      Value<int> ts,
      Value<String?> wire,
      Value<String?> wireKind,
      Value<int> rowid,
    });

class $$ControlOutboxTableFilterComposer
    extends Composer<_$AppDb, $ControlOutboxTable> {
  $$ControlOutboxTableFilterComposer({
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

  ColumnFilters<String> get toUser => $composableBuilder(
    column: $table.toUser,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get extra => $composableBuilder(
    column: $table.extra,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get wire => $composableBuilder(
    column: $table.wire,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get wireKind => $composableBuilder(
    column: $table.wireKind,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ControlOutboxTableOrderingComposer
    extends Composer<_$AppDb, $ControlOutboxTable> {
  $$ControlOutboxTableOrderingComposer({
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

  ColumnOrderings<String> get toUser => $composableBuilder(
    column: $table.toUser,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extra => $composableBuilder(
    column: $table.extra,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get wire => $composableBuilder(
    column: $table.wire,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get wireKind => $composableBuilder(
    column: $table.wireKind,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ControlOutboxTableAnnotationComposer
    extends Composer<_$AppDb, $ControlOutboxTable> {
  $$ControlOutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get toUser =>
      $composableBuilder(column: $table.toUser, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get extra =>
      $composableBuilder(column: $table.extra, builder: (column) => column);

  GeneratedColumn<int> get ts =>
      $composableBuilder(column: $table.ts, builder: (column) => column);

  GeneratedColumn<String> get wire =>
      $composableBuilder(column: $table.wire, builder: (column) => column);

  GeneratedColumn<String> get wireKind =>
      $composableBuilder(column: $table.wireKind, builder: (column) => column);
}

class $$ControlOutboxTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ControlOutboxTable,
          ControlOutboxData,
          $$ControlOutboxTableFilterComposer,
          $$ControlOutboxTableOrderingComposer,
          $$ControlOutboxTableAnnotationComposer,
          $$ControlOutboxTableCreateCompanionBuilder,
          $$ControlOutboxTableUpdateCompanionBuilder,
          (
            ControlOutboxData,
            BaseReferences<_$AppDb, $ControlOutboxTable, ControlOutboxData>,
          ),
          ControlOutboxData,
          PrefetchHooks Function()
        > {
  $$ControlOutboxTableTableManager(_$AppDb db, $ControlOutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ControlOutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ControlOutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ControlOutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> toUser = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> extra = const Value.absent(),
                Value<int> ts = const Value.absent(),
                Value<String?> wire = const Value.absent(),
                Value<String?> wireKind = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ControlOutboxCompanion(
                id: id,
                toUser: toUser,
                kind: kind,
                body: body,
                extra: extra,
                ts: ts,
                wire: wire,
                wireKind: wireKind,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String toUser,
                required String kind,
                required String body,
                Value<String> extra = const Value.absent(),
                required int ts,
                Value<String?> wire = const Value.absent(),
                Value<String?> wireKind = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ControlOutboxCompanion.insert(
                id: id,
                toUser: toUser,
                kind: kind,
                body: body,
                extra: extra,
                ts: ts,
                wire: wire,
                wireKind: wireKind,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ControlOutboxTable, ControlOutboxData>(table),
                  BaseReferences<
                    _$AppDb,
                    $ControlOutboxTable,
                    ControlOutboxData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ControlOutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ControlOutboxTable,
      ControlOutboxData,
      $$ControlOutboxTableFilterComposer,
      $$ControlOutboxTableOrderingComposer,
      $$ControlOutboxTableAnnotationComposer,
      $$ControlOutboxTableCreateCompanionBuilder,
      $$ControlOutboxTableUpdateCompanionBuilder,
      (
        ControlOutboxData,
        BaseReferences<_$AppDb, $ControlOutboxTable, ControlOutboxData>,
      ),
      ControlOutboxData,
      PrefetchHooks Function()
    >;
typedef $$PollVotesTableCreateCompanionBuilder = PollVotesCompanion Function({
  required String messageId,
  required String userId,
  required String options,
  required int ts,
  Value<int> rowid,
});
typedef $$PollVotesTableUpdateCompanionBuilder = PollVotesCompanion Function({
  Value<String> messageId,
  Value<String> userId,
  Value<String> options,
  Value<int> ts,
  Value<int> rowid,
});

class $$PollVotesTableFilterComposer
    extends Composer<_$AppDb, $PollVotesTable> {
  $$PollVotesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get options => $composableBuilder(
    column: $table.options,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PollVotesTableOrderingComposer
    extends Composer<_$AppDb, $PollVotesTable> {
  $$PollVotesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get options => $composableBuilder(
    column: $table.options,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PollVotesTableAnnotationComposer
    extends Composer<_$AppDb, $PollVotesTable> {
  $$PollVotesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get options =>
      $composableBuilder(column: $table.options, builder: (column) => column);

  GeneratedColumn<int> get ts =>
      $composableBuilder(column: $table.ts, builder: (column) => column);
}

class $$PollVotesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $PollVotesTable,
          PollVote,
          $$PollVotesTableFilterComposer,
          $$PollVotesTableOrderingComposer,
          $$PollVotesTableAnnotationComposer,
          $$PollVotesTableCreateCompanionBuilder,
          $$PollVotesTableUpdateCompanionBuilder,
          (PollVote, BaseReferences<_$AppDb, $PollVotesTable, PollVote>),
          PollVote,
          PrefetchHooks Function()
        > {
  $$PollVotesTableTableManager(_$AppDb db, $PollVotesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PollVotesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PollVotesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PollVotesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> messageId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> options = const Value.absent(),
                Value<int> ts = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PollVotesCompanion(
                messageId: messageId,
                userId: userId,
                options: options,
                ts: ts,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String messageId,
                required String userId,
                required String options,
                required int ts,
                Value<int> rowid = const Value.absent(),
              }) => PollVotesCompanion.insert(
                messageId: messageId,
                userId: userId,
                options: options,
                ts: ts,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PollVotesTable, PollVote>(table),
                  BaseReferences<_$AppDb, $PollVotesTable, PollVote>(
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

typedef $$PollVotesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $PollVotesTable,
      PollVote,
      $$PollVotesTableFilterComposer,
      $$PollVotesTableOrderingComposer,
      $$PollVotesTableAnnotationComposer,
      $$PollVotesTableCreateCompanionBuilder,
      $$PollVotesTableUpdateCompanionBuilder,
      (PollVote, BaseReferences<_$AppDb, $PollVotesTable, PollVote>),
      PollVote,
      PrefetchHooks Function()
    >;
typedef $$ScheduledTableCreateCompanionBuilder = ScheduledCompanion Function({
  required String id,
  required String chatId,
  required String body,
  required int sendAt,
  Value<int> rowid,
});
typedef $$ScheduledTableUpdateCompanionBuilder = ScheduledCompanion Function({
  Value<String> id,
  Value<String> chatId,
  Value<String> body,
  Value<int> sendAt,
  Value<int> rowid,
});

class $$ScheduledTableFilterComposer
    extends Composer<_$AppDb, $ScheduledTable> {
  $$ScheduledTableFilterComposer({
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

  ColumnFilters<String> get chatId => $composableBuilder(
    column: $table.chatId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sendAt => $composableBuilder(
    column: $table.sendAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ScheduledTableOrderingComposer
    extends Composer<_$AppDb, $ScheduledTable> {
  $$ScheduledTableOrderingComposer({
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

  ColumnOrderings<String> get chatId => $composableBuilder(
    column: $table.chatId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sendAt => $composableBuilder(
    column: $table.sendAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ScheduledTableAnnotationComposer
    extends Composer<_$AppDb, $ScheduledTable> {
  $$ScheduledTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get chatId =>
      $composableBuilder(column: $table.chatId, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<int> get sendAt =>
      $composableBuilder(column: $table.sendAt, builder: (column) => column);
}

class $$ScheduledTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ScheduledTable,
          ScheduledData,
          $$ScheduledTableFilterComposer,
          $$ScheduledTableOrderingComposer,
          $$ScheduledTableAnnotationComposer,
          $$ScheduledTableCreateCompanionBuilder,
          $$ScheduledTableUpdateCompanionBuilder,
          (
            ScheduledData,
            BaseReferences<_$AppDb, $ScheduledTable, ScheduledData>,
          ),
          ScheduledData,
          PrefetchHooks Function()
        > {
  $$ScheduledTableTableManager(_$AppDb db, $ScheduledTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ScheduledTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ScheduledTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ScheduledTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> chatId = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<int> sendAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ScheduledCompanion(
                id: id,
                chatId: chatId,
                body: body,
                sendAt: sendAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String chatId,
                required String body,
                required int sendAt,
                Value<int> rowid = const Value.absent(),
              }) => ScheduledCompanion.insert(
                id: id,
                chatId: chatId,
                body: body,
                sendAt: sendAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ScheduledTable, ScheduledData>(table),
                  BaseReferences<_$AppDb, $ScheduledTable, ScheduledData>(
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

typedef $$ScheduledTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ScheduledTable,
      ScheduledData,
      $$ScheduledTableFilterComposer,
      $$ScheduledTableOrderingComposer,
      $$ScheduledTableAnnotationComposer,
      $$ScheduledTableCreateCompanionBuilder,
      $$ScheduledTableUpdateCompanionBuilder,
      (ScheduledData, BaseReferences<_$AppDb, $ScheduledTable, ScheduledData>),
      ScheduledData,
      PrefetchHooks Function()
    >;
typedef $$StatusViewsTableCreateCompanionBuilder =
    StatusViewsCompanion Function({
      required String statusId,
      required String userId,
      required int ts,
      Value<int> rowid,
    });
typedef $$StatusViewsTableUpdateCompanionBuilder =
    StatusViewsCompanion Function({
      Value<String> statusId,
      Value<String> userId,
      Value<int> ts,
      Value<int> rowid,
    });

class $$StatusViewsTableFilterComposer
    extends Composer<_$AppDb, $StatusViewsTable> {
  $$StatusViewsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get statusId => $composableBuilder(
    column: $table.statusId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StatusViewsTableOrderingComposer
    extends Composer<_$AppDb, $StatusViewsTable> {
  $$StatusViewsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get statusId => $composableBuilder(
    column: $table.statusId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ts => $composableBuilder(
    column: $table.ts,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StatusViewsTableAnnotationComposer
    extends Composer<_$AppDb, $StatusViewsTable> {
  $$StatusViewsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get statusId =>
      $composableBuilder(column: $table.statusId, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<int> get ts =>
      $composableBuilder(column: $table.ts, builder: (column) => column);
}

class $$StatusViewsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $StatusViewsTable,
          StatusView,
          $$StatusViewsTableFilterComposer,
          $$StatusViewsTableOrderingComposer,
          $$StatusViewsTableAnnotationComposer,
          $$StatusViewsTableCreateCompanionBuilder,
          $$StatusViewsTableUpdateCompanionBuilder,
          (StatusView, BaseReferences<_$AppDb, $StatusViewsTable, StatusView>),
          StatusView,
          PrefetchHooks Function()
        > {
  $$StatusViewsTableTableManager(_$AppDb db, $StatusViewsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StatusViewsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StatusViewsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StatusViewsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> statusId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<int> ts = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StatusViewsCompanion(
                statusId: statusId,
                userId: userId,
                ts: ts,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String statusId,
                required String userId,
                required int ts,
                Value<int> rowid = const Value.absent(),
              }) => StatusViewsCompanion.insert(
                statusId: statusId,
                userId: userId,
                ts: ts,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StatusViewsTable, StatusView>(table),
                  BaseReferences<_$AppDb, $StatusViewsTable, StatusView>(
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

typedef $$StatusViewsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $StatusViewsTable,
      StatusView,
      $$StatusViewsTableFilterComposer,
      $$StatusViewsTableOrderingComposer,
      $$StatusViewsTableAnnotationComposer,
      $$StatusViewsTableCreateCompanionBuilder,
      $$StatusViewsTableUpdateCompanionBuilder,
      (StatusView, BaseReferences<_$AppDb, $StatusViewsTable, StatusView>),
      StatusView,
      PrefetchHooks Function()
    >;
typedef $$AgentJobsTableCreateCompanionBuilder = AgentJobsCompanion Function({
  required String id,
  required String what,
  required int at,
  Value<String> repeat,
  Value<bool> reminder,
  Value<int> rowid,
});
typedef $$AgentJobsTableUpdateCompanionBuilder = AgentJobsCompanion Function({
  Value<String> id,
  Value<String> what,
  Value<int> at,
  Value<String> repeat,
  Value<bool> reminder,
  Value<int> rowid,
});

class $$AgentJobsTableFilterComposer
    extends Composer<_$AppDb, $AgentJobsTable> {
  $$AgentJobsTableFilterComposer({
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

  ColumnFilters<String> get what => $composableBuilder(
    column: $table.what,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get repeat => $composableBuilder(
    column: $table.repeat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get reminder => $composableBuilder(
    column: $table.reminder,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentJobsTableOrderingComposer
    extends Composer<_$AppDb, $AgentJobsTable> {
  $$AgentJobsTableOrderingComposer({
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

  ColumnOrderings<String> get what => $composableBuilder(
    column: $table.what,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get repeat => $composableBuilder(
    column: $table.repeat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get reminder => $composableBuilder(
    column: $table.reminder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentJobsTableAnnotationComposer
    extends Composer<_$AppDb, $AgentJobsTable> {
  $$AgentJobsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get what =>
      $composableBuilder(column: $table.what, builder: (column) => column);

  GeneratedColumn<int> get at =>
      $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<String> get repeat =>
      $composableBuilder(column: $table.repeat, builder: (column) => column);

  GeneratedColumn<bool> get reminder =>
      $composableBuilder(column: $table.reminder, builder: (column) => column);
}

class $$AgentJobsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $AgentJobsTable,
          AgentJob,
          $$AgentJobsTableFilterComposer,
          $$AgentJobsTableOrderingComposer,
          $$AgentJobsTableAnnotationComposer,
          $$AgentJobsTableCreateCompanionBuilder,
          $$AgentJobsTableUpdateCompanionBuilder,
          (AgentJob, BaseReferences<_$AppDb, $AgentJobsTable, AgentJob>),
          AgentJob,
          PrefetchHooks Function()
        > {
  $$AgentJobsTableTableManager(_$AppDb db, $AgentJobsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentJobsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentJobsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentJobsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> what = const Value.absent(),
                Value<int> at = const Value.absent(),
                Value<String> repeat = const Value.absent(),
                Value<bool> reminder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentJobsCompanion(
                id: id,
                what: what,
                at: at,
                repeat: repeat,
                reminder: reminder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String what,
                required int at,
                Value<String> repeat = const Value.absent(),
                Value<bool> reminder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentJobsCompanion.insert(
                id: id,
                what: what,
                at: at,
                repeat: repeat,
                reminder: reminder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentJobsTable, AgentJob>(table),
                  BaseReferences<_$AppDb, $AgentJobsTable, AgentJob>(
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

typedef $$AgentJobsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $AgentJobsTable,
      AgentJob,
      $$AgentJobsTableFilterComposer,
      $$AgentJobsTableOrderingComposer,
      $$AgentJobsTableAnnotationComposer,
      $$AgentJobsTableCreateCompanionBuilder,
      $$AgentJobsTableUpdateCompanionBuilder,
      (AgentJob, BaseReferences<_$AppDb, $AgentJobsTable, AgentJob>),
      AgentJob,
      PrefetchHooks Function()
    >;
typedef $$MemberTagsTableCreateCompanionBuilder = MemberTagsCompanion Function({
  required String groupId,
  required String userId,
  required String tag,
  Value<int> rowid,
});
typedef $$MemberTagsTableUpdateCompanionBuilder = MemberTagsCompanion Function({
  Value<String> groupId,
  Value<String> userId,
  Value<String> tag,
  Value<int> rowid,
});

class $$MemberTagsTableFilterComposer
    extends Composer<_$AppDb, $MemberTagsTable> {
  $$MemberTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tag => $composableBuilder(
    column: $table.tag,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MemberTagsTableOrderingComposer
    extends Composer<_$AppDb, $MemberTagsTable> {
  $$MemberTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get groupId => $composableBuilder(
    column: $table.groupId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tag => $composableBuilder(
    column: $table.tag,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MemberTagsTableAnnotationComposer
    extends Composer<_$AppDb, $MemberTagsTable> {
  $$MemberTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get groupId =>
      $composableBuilder(column: $table.groupId, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get tag =>
      $composableBuilder(column: $table.tag, builder: (column) => column);
}

class $$MemberTagsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $MemberTagsTable,
          MemberTag,
          $$MemberTagsTableFilterComposer,
          $$MemberTagsTableOrderingComposer,
          $$MemberTagsTableAnnotationComposer,
          $$MemberTagsTableCreateCompanionBuilder,
          $$MemberTagsTableUpdateCompanionBuilder,
          (MemberTag, BaseReferences<_$AppDb, $MemberTagsTable, MemberTag>),
          MemberTag,
          PrefetchHooks Function()
        > {
  $$MemberTagsTableTableManager(_$AppDb db, $MemberTagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MemberTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MemberTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MemberTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> groupId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> tag = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MemberTagsCompanion(
                groupId: groupId,
                userId: userId,
                tag: tag,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String groupId,
                required String userId,
                required String tag,
                Value<int> rowid = const Value.absent(),
              }) => MemberTagsCompanion.insert(
                groupId: groupId,
                userId: userId,
                tag: tag,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MemberTagsTable, MemberTag>(table),
                  BaseReferences<_$AppDb, $MemberTagsTable, MemberTag>(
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

typedef $$MemberTagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $MemberTagsTable,
      MemberTag,
      $$MemberTagsTableFilterComposer,
      $$MemberTagsTableOrderingComposer,
      $$MemberTagsTableAnnotationComposer,
      $$MemberTagsTableCreateCompanionBuilder,
      $$MemberTagsTableUpdateCompanionBuilder,
      (MemberTag, BaseReferences<_$AppDb, $MemberTagsTable, MemberTag>),
      MemberTag,
      PrefetchHooks Function()
    >;

class $AppDbManager {
  final _$AppDb _db;
  $AppDbManager(this._db);
  $$ContactsTableTableManager get contacts =>
      $$ContactsTableTableManager(_db, _db.contacts);
  $$ChatsTableTableManager get chats =>
      $$ChatsTableTableManager(_db, _db.chats);
  $$MessagesTableTableManager get messages =>
      $$MessagesTableTableManager(_db, _db.messages);
  $$SignalKvTableTableManager get signalKv =>
      $$SignalKvTableTableManager(_db, _db.signalKv);
  $$SignalPreKeysTableTableManager get signalPreKeys =>
      $$SignalPreKeysTableTableManager(_db, _db.signalPreKeys);
  $$SignalSignedPreKeysTableTableManager get signalSignedPreKeys =>
      $$SignalSignedPreKeysTableTableManager(_db, _db.signalSignedPreKeys);
  $$SignalSessionsTableTableManager get signalSessions =>
      $$SignalSessionsTableTableManager(_db, _db.signalSessions);
  $$SignalIdentitiesTableTableManager get signalIdentities =>
      $$SignalIdentitiesTableTableManager(_db, _db.signalIdentities);
  $$MediaCacheTableTableManager get mediaCache =>
      $$MediaCacheTableTableManager(_db, _db.mediaCache);
  $$GroupsTableTableManager get groups =>
      $$GroupsTableTableManager(_db, _db.groups);
  $$GroupMembersTableTableManager get groupMembers =>
      $$GroupMembersTableTableManager(_db, _db.groupMembers);
  $$GroupReceiptsTableTableManager get groupReceipts =>
      $$GroupReceiptsTableTableManager(_db, _db.groupReceipts);
  $$StatusesTableTableManager get statuses =>
      $$StatusesTableTableManager(_db, _db.statuses);
  $$CallLogTableTableManager get callLog =>
      $$CallLogTableTableManager(_db, _db.callLog);
  $$ReactionsTableTableManager get reactions =>
      $$ReactionsTableTableManager(_db, _db.reactions);
  $$ControlOutboxTableTableManager get controlOutbox =>
      $$ControlOutboxTableTableManager(_db, _db.controlOutbox);
  $$PollVotesTableTableManager get pollVotes =>
      $$PollVotesTableTableManager(_db, _db.pollVotes);
  $$ScheduledTableTableManager get scheduled =>
      $$ScheduledTableTableManager(_db, _db.scheduled);
  $$StatusViewsTableTableManager get statusViews =>
      $$StatusViewsTableTableManager(_db, _db.statusViews);
  $$AgentJobsTableTableManager get agentJobs =>
      $$AgentJobsTableTableManager(_db, _db.agentJobs);
  $$MemberTagsTableTableManager get memberTags =>
      $$MemberTagsTableTableManager(_db, _db.memberTags);
}
