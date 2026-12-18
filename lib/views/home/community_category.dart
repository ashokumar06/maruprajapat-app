// Hindi keys are persisted and used for exact API filters.
const communityCategories = {
  'शिक्षा • सेवा': 'Education • Service',
  'सेवा • सहयोग': 'Service • Support',
  'शिक्षा • मार्गदर्शन': 'Education • Guidance',
  'सेवा • स्वास्थ्य': 'Service • Health',
  'युवा • विकास': 'Youth • Development',
  'महिला • उत्थान': 'Women’s Empowerment',
};

String communityCategoryLabel(String category, bool isEnglish) =>
    isEnglish ? communityCategories[category] ?? category : category;
