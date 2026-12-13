import 'package:flutter/widgets.dart';

String pratibhaCategoryLabel(BuildContext context, String? id) {
  final english = Localizations.localeOf(context).languageCode == 'en';
  return switch (id) {
    null => english ? 'All' : 'सभी',
    'Shiksha' => english ? 'Education' : 'शिक्षा',
    'Sarkari Seva' => english ? 'Government service' : 'सरकारी सेवा',
    'Pratiyogi Pariksha' => english ? 'Competitive exams' : 'प्रतियोगी परीक्षा',
    'Khel' => english ? 'Sports' : 'खेल',
    'Seva' => english ? 'Community service' : 'सेवा / समाज',
    'Kala' => english ? 'Arts and culture' : 'कला / संस्कृति',
    'Vyavsay' => english ? 'Business' : 'व्यवसाय',
    'Anya' => english ? 'Other' : 'अन्य',
    _ => id,
  };
}
