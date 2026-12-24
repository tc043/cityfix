/// A JSON object.
typedef Json = Map<String, Object?>;

enum ReportStatus {
  pending('pending'),
  inProgress('in_progress'),
  resolved('resolved'),
  rejected('rejected'),

  /// One that this version does not know: the server is newer than the app. It is only shown.
  other('other');

  const ReportStatus(this.code);

  /// All that a report can get.
  static const known = [pending, inProgress, resolved, rejected];

  /// Those of a report that is still to be dealt with.
  static const open = {pending, inProgress};

  /// How the API and the database write it.
  final String code;

  static ReportStatus? tryParse(String? code) {
    for (final status in known) {
      if (status.code == code) return status;
    }
    return null;
  }

  /// One that is not known must not keep people from the rest of what the server says.
  static ReportStatus parse(Object? code) => tryParse(code! as String) ?? other;
}

enum Role {
  user,
  moderator,
  admin;

  /// Whether they may change the status of a report and remove what others wrote.
  bool get isStaff => this != user;

  /// One that this version does not know can do no more than everyone, as far as the app shows.
  static Role parse(Object? name) => values.asNameMap()[name! as String] ?? user;
}

enum ReportSort { newest, votes }

/// What everyone may know about a user.
class Person {
  const Person({required this.id, required this.name, this.avatar, this.isStaff = false});

  Person.fromJson(Json json)
    : id = json['id']! as String,
      name = json['name']! as String,
      avatar = json['avatar'] as String?,
      isStaff = json['isStaff'] == true;

  final String id;
  final String name;

  /// The path of the picture on the server, such as `/photos/ID`.
  final String? avatar;

  /// Whether they speak for the city.
  final bool isStaff;

  Json toJson() => {'id': id, 'name': name, 'avatar': avatar, 'isStaff': isStaff};
}

/// The user who is logged in.
class Account extends Person {
  const Account({
    required super.id,
    required super.name,
    super.avatar,
    required this.email,
    required this.role,
    required this.createdAt,
  }) : super(isStaff: role != Role.user);

  Account.fromJson(super.json)
    : email = json['email']! as String,
      role = Role.parse(json['role']),
      createdAt = _time(json['createdAt']),
      super.fromJson();

  final String email;
  final Role role;
  final DateTime createdAt;

  @override
  Json toJson() => {
    ...super.toJson(),
    'email': email,
    'role': role.name,
    'createdAt': _text(createdAt),
  };
}

/// Somebody else, as admins see them.
class PersonDetails {
  const PersonDetails({
    required this.account,
    required this.reports,
    required this.comments,
    this.suspended,
  });

  PersonDetails.fromJson(Json json)
    : account = Account.fromJson(json['account']! as Json),
      reports = json['reports']! as int,
      comments = json['comments']! as int,
      suspended = json['suspended'] as String?;

  final Account account;

  /// How many they have written.
  final int reports;
  final int comments;

  /// Why they can't log in, or null if they can.
  final String? suspended;

  Json toJson() => {
    'account': account.toJson(),
    'reports': reports,
    'comments': comments,
    'suspended': suspended,
  };
}

/// What a server says about itself to everyone.
class About {
  const About({this.contact, this.area});

  About.fromJson(Json json)
    : contact = json['contact'] as String?,
      area = json['area'] == null ? null : Area.fromJson(json['area']! as Json);

  /// How to reach whoever runs it, in their words.
  final String? contact;

  /// Where reports can be, or null for everywhere.
  final Area? area;

  Json toJson() => {'contact': contact, 'area': area?.toJson()};
}

/// A part of the map. If [west] is larger than [east], it goes over the date line.
class Area {
  const Area({required this.south, required this.west, required this.north, required this.east});

  Area.fromJson(Json json)
    : south = (json['south']! as num).toDouble(),
      west = (json['west']! as num).toDouble(),
      north = (json['north']! as num).toDouble(),
      east = (json['east']! as num).toDouble();

  final double south;
  final double west;
  final double north;
  final double east;

  bool contains(double latitude, double longitude) =>
      latitude >= south &&
      latitude <= north &&
      (west <= east
          ? longitude >= west && longitude <= east
          : longitude >= west || longitude <= east);

  Json toJson() => {'south': south, 'west': west, 'north': north, 'east': east};
}

class Report {
  const Report({
    required this.id,
    required this.description,
    required this.latitude,
    required this.longitude,
    this.address,
    required this.status,
    this.photo,
    required this.createdAt,
    this.resolvedAt,
    required this.author,
    required this.votes,
    required this.voted,
    required this.comments,
    required this.mine,
    this.changes,
  });

  Report.fromJson(Json json)
    : id = json['id']! as String,
      description = json['description']! as String,
      latitude = (json['latitude']! as num).toDouble(),
      longitude = (json['longitude']! as num).toDouble(),
      address = json['address'] as String?,
      status = ReportStatus.parse(json['status']),
      photo = json['photo'] as String?,
      createdAt = _time(json['createdAt']),
      resolvedAt = json['resolvedAt'] == null ? null : _time(json['resolvedAt']),
      author = Person.fromJson(json['author']! as Json),
      votes = json['votes']! as int,
      voted = json['voted']! as bool,
      comments = json['comments']! as int,
      mine = json['mine']! as bool,
      changes = json['changes'] == null
          ? null
          : [for (final c in json['changes']! as List<Object?>) StatusChange.fromJson(c! as Json)];

  final String id;
  final String description;
  final double latitude;
  final double longitude;
  final String? address;
  final ReportStatus status;

  /// The path of the photo on the server.
  final String? photo;
  final DateTime createdAt;

  /// When it was resolved, if it is now.
  final DateTime? resolvedAt;
  final Person author;
  final int votes;

  /// Whether the user who asks has voted for it.
  final bool voted;
  final int comments;

  /// Whether the user who asks has reported it.
  final bool mine;

  /// What happened to its status, oldest first, or null if this comes from a list.
  final List<StatusChange>? changes;

  Json toJson() => {
    'id': id,
    'description': description,
    'latitude': latitude,
    'longitude': longitude,
    'address': address,
    'status': status.code,
    'photo': photo,
    'createdAt': _text(createdAt),
    'resolvedAt': resolvedAt == null ? null : _text(resolvedAt!),
    'author': author.toJson(),
    'votes': votes,
    'voted': voted,
    'comments': comments,
    'mine': mine,
    if (changes case final changes?) 'changes': [for (final c in changes) c.toJson()],
  };
}

/// Staff gave a report another status.
class StatusChange {
  const StatusChange({required this.status, this.note, this.by, required this.at});

  StatusChange.fromJson(Json json)
    : status = ReportStatus.parse(json['status']),
      note = json['note'] as String?,
      by = json['by'] as String?,
      at = _time(json['at']);

  final ReportStatus status;

  /// What staff said about it. Always there for a rejection.
  final String? note;

  /// The name of who did it. Only staff see it, and only while that account is there.
  final String? by;
  final DateTime at;

  Json toJson() => {'status': status.code, 'note': note, 'by': by, 'at': _text(at)};
}

/// A new report, as the app sends it. The app makes the ID, so that sending the same report
/// again, after the answer got lost, does not make a second one.
class NewReport {
  const NewReport({
    required this.id,
    required this.description,
    required this.latitude,
    required this.longitude,
    this.address,
    required this.createdAt,
    this.photo,
  });

  final String id;
  final String description;
  final double latitude;
  final double longitude;
  final String? address;

  /// By the clock of the phone.
  final DateTime createdAt;

  /// A JPEG, PNG or WebP picture.
  final List<int>? photo;
}

/// A report on the map.
class ReportPin {
  const ReportPin({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.status,
  });

  ReportPin.fromJson(Json json)
    : id = json['id']! as String,
      latitude = (json['latitude']! as num).toDouble(),
      longitude = (json['longitude']! as num).toDouble(),
      status = ReportStatus.parse(json['status']);

  final String id;
  final double latitude;
  final double longitude;
  final ReportStatus status;

  Json toJson() => {'id': id, 'latitude': latitude, 'longitude': longitude, 'status': status.code};
}

class Comment {
  const Comment({
    required this.id,
    required this.text,
    required this.createdAt,
    required this.author,
    required this.mine,
  });

  Comment.fromJson(Json json)
    : id = json['id']! as int,
      text = json['text']! as String,
      createdAt = _time(json['createdAt']),
      author = Person.fromJson(json['author']! as Json),
      mine = json['mine']! as bool;

  final int id;
  final String text;
  final DateTime createdAt;
  final Person author;
  final bool mine;

  Json toJson() => {
    'id': id,
    'text': text,
    'createdAt': _text(createdAt),
    'author': author.toJson(),
    'mine': mine,
  };
}

enum NoticeKind {
  /// A report of the user has another status.
  status,

  /// Somebody commented on a report of the user.
  comment,

  /// Staff removed a report, or a comment, of the user.
  reportRemoved,
  commentRemoved,

  /// Something that this version does not know.
  other,
}

/// Something that happened to what the user wrote.
class Notice {
  const Notice({
    required this.id,
    required this.kind,
    this.reportId,
    required this.text,
    this.status,
    this.note,
    this.commentBy,
    required this.createdAt,
    required this.read,
  });

  Notice.fromJson(Json json)
    : id = json['id']! as int,
      kind = NoticeKind.values.asNameMap()[json['kind']] ?? NoticeKind.other,
      reportId = json['reportId'] as String?,
      text = json['text']! as String,
      status = json['status'] == null ? null : ReportStatus.parse(json['status']),
      note = json['note'] as String?,
      commentBy = json['commentBy'] as String?,
      createdAt = _time(json['createdAt']),
      read = json['read']! as bool;

  final int id;
  final NoticeKind kind;

  /// The report to open, or null if there is none any more.
  final String? reportId;

  /// The description of the report, or the comment that was removed.
  final String text;

  /// The new status, if this is about that.
  final ReportStatus? status;

  /// Why staff did it, if they said so.
  final String? note;

  /// The name of who commented, if this is about that.
  final String? commentBy;
  final DateTime createdAt;
  final bool read;

  Json toJson() => {
    'id': id,
    'kind': kind.name,
    'reportId': reportId,
    'text': text,
    'status': status?.code,
    'note': note,
    'commentBy': commentBy,
    'createdAt': _text(createdAt),
    'read': read,
  };
}

/// Why somebody reports what another one wrote to the staff.
enum FlagReason {
  spam,
  offensive,

  /// It shows something private about somebody.
  private,

  /// It is not true, or in the wrong place.
  wrong,

  /// Also one that this version does not know.
  other;

  static FlagReason parse(Object? name) => values.asNameMap()[name] ?? other;
}

/// A report or a comment that people have reported to the staff.
class Flagged {
  const Flagged({
    required this.report,
    this.comment,
    required this.reasons,
    required this.notes,
    required this.at,
  });

  Flagged.fromJson(Json json)
    : report = Report.fromJson(json['report']! as Json),
      comment = json['comment'] == null ? null : Comment.fromJson(json['comment']! as Json),
      reasons = _reasons(json['reasons']! as Json),
      notes = [for (final note in json['notes']! as List<Object?>) note! as String],
      at = _time(json['at']);

  final Report report;

  /// The comment on [report] that this is about, or null if it is about the report itself.
  final Comment? comment;

  /// How many people gave each reason.
  final Map<FlagReason, int> reasons;

  /// What they wrote, newest first.
  final List<String> notes;

  /// When it was reported last.
  final DateTime at;

  static Map<FlagReason, int> _reasons(Json json) {
    final reasons = <FlagReason, int>{};
    for (final MapEntry(:key, :value) in json.entries) {
      reasons.update(
        FlagReason.parse(key),
        (n) => n + (value! as int),
        ifAbsent: () => value! as int,
      );
    }
    return reasons;
  }

  Json toJson() => {
    'report': report.toJson(),
    'comment': comment?.toJson(),
    'reasons': {for (final MapEntry(:key, :value) in reasons.entries) key.name: value},
    'notes': notes,
    'at': _text(at),
  };
}

class Stats {
  const Stats({
    required this.byStatus,
    required this.reportedLastDay,
    required this.resolvedLastDay,
    required this.days,
  });

  Stats.fromJson(Json json)
    : byStatus = _byStatus(json['byStatus']! as Json),
      reportedLastDay = json['reportedLastDay']! as int,
      resolvedLastDay = json['resolvedLastDay']! as int,
      days = [for (final day in json['days']! as List<Object?>) DayCount.fromJson(day! as Json)];

  final Map<ReportStatus, int> byStatus;

  /// How many were reported, and how many resolved, in the last 24 hours.
  final int reportedLastDay;
  final int resolvedLastDay;

  /// How many were reported on each day, oldest first, with no day left out.
  final List<DayCount> days;

  int get total => byStatus.values.fold(0, (sum, count) => sum + count);

  /// With [ReportStatus.other] only if the server counts something that this version does not know.
  static Map<ReportStatus, int> _byStatus(Json json) {
    final counts = {for (final status in ReportStatus.known) status: 0};
    for (final MapEntry(:key, :value) in json.entries) {
      counts.update(
        ReportStatus.parse(key),
        (n) => n + (value! as int),
        ifAbsent: () => value! as int,
      );
    }
    return counts;
  }

  Json toJson() => {
    'byStatus': {for (final MapEntry(:key, :value) in byStatus.entries) key.code: value},
    'reportedLastDay': reportedLastDay,
    'resolvedLastDay': resolvedLastDay,
    'days': [for (final day in days) day.toJson()],
  };
}

class DayCount {
  const DayCount(this.day, this.count);

  DayCount.fromJson(Json json)
    : day = DateTime.parse(json['day']! as String),
      count = json['count']! as int;

  /// Midnight at the start of the day.
  final DateTime day;
  final int count;

  Json toJson() => {'day': day.toIso8601String().substring(0, 10), 'count': count};
}

/// A part of a long list. [next] asks for the part after it, and is null at the end.
class Page<T> {
  const Page(this.items, this.next);

  final List<T> items;
  final String? next;
}

/// The API writes times in UTC, and the app shows them where the user is.
DateTime _time(Object? text) => DateTime.parse(text! as String).toLocal();
String _text(DateTime time) => time.toUtc().toIso8601String();
