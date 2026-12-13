const noticeCategories = {
  'general': (en: 'General', hi: 'सामान्य'),
  'exam': (en: 'Exam', hi: 'परीक्षा'),
  'scholarship': (en: 'Scholarship', hi: 'छात्रवृत्ति'),
  'admission': (en: 'Admission', hi: 'प्रवेश'),
  'job': (en: 'Job', hi: 'नौकरी'),
  'meeting': (en: 'Meeting', hi: 'बैठक'),
  'achievement': (en: 'Achievement', hi: 'उपलब्धि'),
  'condolence': (en: 'Condolence', hi: 'शोक संदेश'),
  'blood_request': (en: 'Blood request', hi: 'रक्त अनुरोध'),
  'emergency': (en: 'Emergency', hi: 'आपातकाल'),
  'lost_found': (en: 'Lost and found', hi: 'खोया-पाया'),
};

String noticeCategoryLabel(String key, bool isEnglish) {
  final label = noticeCategories[key];
  if (label == null) return key.replaceAll('_', ' ');
  return isEnglish ? label.en : label.hi;
}
