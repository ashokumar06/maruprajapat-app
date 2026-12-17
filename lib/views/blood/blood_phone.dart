String normalizeBloodPhone(String value) {
  const digits = '०१२३४५६७८९';
  final phone = value.trim().replaceAllMapped(
    RegExp('[०-९]'),
    (match) => digits.indexOf(match[0]!).toString(),
  );
  return phone.replaceAllMapped(
    RegExp(r'([0-9])[ \u00a0\u202f-]+(?=[0-9])'),
    (match) => match[1]!,
  );
}

bool isValidBloodPhone(String? value) {
  final phone = normalizeBloodPhone(value ?? '');
  return RegExp(r'^\+?[0-9]{10,15}$').hasMatch(phone) &&
      RegExp(r'^(?:\+|0{0,2})[1-9]').hasMatch(phone);
}
