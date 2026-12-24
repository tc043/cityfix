/// A JSON object.
typedef Json = Map<String, Object?>;

enum ReportStatus {
  pending('pending', 'Pending'),
  inProgress('in_progress', 'In progress'),
  resolved('resolved', 'Resolved'),
  rejected('rejected', 'Rejected');

  const ReportStatus(this.code, this.label);

  /// How the API and the database write it.
  final String code;

  /// How people read it.
  final String label;

  static ReportStatus? tryParse(String? code) {
    for (final status in values) {
      if (status.code == code) return status;
    }
    return null;
  }

  static ReportStatus parse(Object? code) =>
      tryParse(code as String?) ?? (throw FormatException('No such status: $code'));
}

enum Role {
  user,
  moderator,
  admin;

  /// Whether they may change the status of a report and remove what others wrote.
  bool get isStaff => this != user;

  static Role parse(Object? name) => values.byName(name! as String);
}

enum ReportSort { newest, votes }

/// What everyone may know about a user.
class Person {
  const Person({required this.id, required this.name, this.avatar});

  Person.fromJson(Json json)
    : id = json['id']! as String,
      name = json['name']! as String,
      avatar = json['avatar'] as String?;

  final String id;
  final String name;

  /// The path of the picture on the server, such as `/photos/ID`.
  final String? avatar;

  Json toJson() => {'id': id, 'name': name, 'avatar': avatar};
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
  });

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
      mine = json['mine']! as bool;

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
  };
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

/// Something that happened to a report of the user: it has another status, or a comment.
class Notice {
  const Notice({
    required this.id,
    required this.reportId,
    required this.description,
    this.status,
    this.commentBy,
    required this.createdAt,
    required this.read,
  });

  Notice.fromJson(Json json)
    : id = json['id']! as int,
      reportId = json['reportId']! as String,
      description = json['description']! as String,
      status = json['status'] == null ? null : ReportStatus.parse(json['status']),
      commentBy = json['commentBy'] as String?,
      createdAt = _time(json['createdAt']),
      read = json['read']! as bool;

  final int id;
  final String reportId;

  /// The description of the report.
  final String description;

  /// The new status, or null if this is about a comment.
  final ReportStatus? status;

  /// The name of who commented, or null if this is about the status.
  final String? commentBy;
  final DateTime createdAt;
  final bool read;

  Json toJson() => {
    'id': id,
    'reportId': reportId,
    'description': description,
    'status': status?.code,
    'commentBy': commentBy,
    'createdAt': _text(createdAt),
    'read': read,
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
    : byStatus = {
        for (final status in ReportStatus.values)
          status: (json['byStatus']! as Json)[status.code]! as int,
      },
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
