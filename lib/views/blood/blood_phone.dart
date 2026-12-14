String normalizeBloodPhone(String value) {
  const digits = '०१२३४५६७८९';
  return value.trim().replaceAllMapped(
    RegExp('[०-९]'),
    (match) => digits.indexOf(match[0]!).toString(),
  );
}

bool isValidBloodPhone(String? value) =>
    RegExp(r'^\+?[0-9]{10,15}$').hasMatch(normalizeBloodPhone(value ?? ''));
