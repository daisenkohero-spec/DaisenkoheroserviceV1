/// Shared vocabulary for technician qualification fields.
///
/// Keys are stored in Firestore (stable, language-neutral); the Thai labels
/// are shown in the UI. Keeping them here means the dispatcher profile editor
/// and the technician list show the same wording, and the future Dispatch
/// engine (see FSM_PLATFORM_DESIGN.md §5) matches on the same skill keys.
library;

/// What kind of work a technician can take. Stored as a list of these keys.
const Map<String, String> kTechSkills = {
  'clean': 'ล้างแอร์',
  'repair': 'ซ่อมแอร์',
  'install': 'ติดตั้งแอร์',
  'move': 'ย้าย / ถอดแอร์',
  'bigsystem': 'ระบบใหญ่ (VRF / Chiller / ท่อลม)',
  'electrical': 'งานไฟฟ้า / ระบบควบคุม',
};

/// Training / certification level. The Daisenko differentiator: every
/// technician should pass Daisenko Hero Academy (Daikin Level 1) before taking jobs.
const Map<String, String> kAcademyLevels = {
  'none': 'ยังไม่ผ่านอบรม',
  'academy': 'ผ่าน Daisenko Hero Academy',
  'daikin_l1': 'Daikin Level 1',
  'daikin_l2': 'Daikin Level 2',
  'senior': 'ช่างอาวุโส / หัวหน้าทีม',
};

/// Common service areas around the Daisenko base — quick-add chips in the
/// profile editor (the admin can still type any other area).
const List<String> kAreaSuggestions = [
  'ธัญบุรี',
  'รังสิต',
  'ลำลูกกา',
  'คลองหลวง',
  'ปทุมธานี',
  'ดอนเมือง',
  'หลักสี่',
  'นนทบุรี',
  'บางเขน',
  'สายไหม',
];

/// Human label for a skill key (falls back to the key itself).
String skillLabel(String key) => kTechSkills[key] ?? key;

/// Human label for an Academy-level key (falls back to "ยังไม่ผ่านอบรม").
String academyLabel(String? key) => kAcademyLevels[key] ?? kAcademyLevels['none']!;
