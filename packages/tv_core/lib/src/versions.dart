/// Compara dos versiones, número a número: `1.10` es mayor que `1.9`. Lo que no es un número cuenta como 0.
int compareVersions(String a, String b) {
  List<int> numbers(String version) => version.split('.').map((part) => int.tryParse(part.trim()) ?? 0).toList();
  final (left, right) = (numbers(a), numbers(b));
  for (var i = 0; i < left.length || i < right.length; i++) {
    final difference = (i < left.length ? left[i] : 0) - (i < right.length ? right[i] : 0);
    if (difference != 0) return difference;
  }
  return 0;
}
