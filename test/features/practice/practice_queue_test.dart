import 'package:ai_english/features/practice/practice_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String id(String s) => s;

  test('no postponed keeps the open order', () {
    expect(practiceQueue(['a', 'b', 'c'], [], id), ['a', 'b', 'c']);
  });

  test('postponed go to the end in the order they were postponed', () {
    expect(practiceQueue(['a', 'b', 'c'], ['b', 'a'], id), ['c', 'b', 'a']);
  });

  test('a postponed card that is no longer open is skipped', () {
    expect(practiceQueue(['a', 'c'], ['b'], id), ['a', 'c']);
  });

  test('the only card postponed stays first', () {
    expect(practiceQueue(['a'], ['a'], id), ['a']);
  });

  test('new cards arriving go before postponed ones', () {
    expect(practiceQueue(['a', 'b', 'd'], ['a'], id), ['b', 'd', 'a']);
  });
}
