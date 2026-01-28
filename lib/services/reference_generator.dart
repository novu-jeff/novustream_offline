String makeReference({required String merchant, required String userId}) {
  final ts = DateTime.now().millisecondsSinceEpoch;
  // merchant is 'morong' or 'starita' -> map to prefix:
  final prefix = merchant.toLowerCase() == 'morong' ? 'NST-MRWD' : 'NST-SRWD';
  return '$prefix-$userId-$ts';
}
