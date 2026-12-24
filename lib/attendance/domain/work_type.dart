/// The type of work of a Time Out (0149). A helper, a laborer or a team leader
/// is not a trade, so WorkMate asks them which work it was today. It decides
/// the heading their work and photos go under in the morning progress report.
enum WorkType {
  carpentry('Carpentry'),
  electrical('Electrical'),
  ceiling('Ceiling'),
  painting('Painting'),
  tiling('Tiling'),
  masonry('Masonry'),
  plumbing('Plumbing'),
  other('Other');

  const WorkType(this.label);
  final String label;

  /// As the server stores it (attendance_records.timeout_work_type).
  String get wire => name;

  static WorkType? of(String? wire) => values.where((t) => t.wire == wire).firstOrNull;
}

const _general = {'', 'helper', 'laborer', 'worker', 'team leader'};

/// True when a position names no trade. Text in brackets at the end ("Helper
/// (Team A)") is ignored. The server's att_position_is_general says the same;
/// both are tested against one list (test/fixtures/work_type_positions.json).
bool positionIsGeneral(String? position) =>
    _general.contains((position ?? '').trim().replaceFirst(RegExp(r'\s*\([^)]*\)\s*$'), '').trim().toLowerCase());
