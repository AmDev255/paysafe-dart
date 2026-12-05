import 'dart:convert';

import 'package:paysafe_tz/paysafe_tz.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  const id = 'pay_01KD7Q2M8XN4T6R9V3B5C7E1FH';
  final topup = <String, dynamic>{
    'id': id,
    'object': 'topup',
    'status': 'created',
    'amount': 500000,
    'currency': 'TZS',
    'fee': null,
    'net': null,
    'phone': '+255712345000',
    'prompt': false,
    'checkout': null,
    'reference': 'FLOAT-DEC-03',
    'description': 'Balance top-up',
    'failure': null,
    'livemode': false,
    'expires_at': '2026-12-03T10:30:00.000Z',
    'succeeded_at': null,
    'created_at': '2026-12-03T10:00:00.000Z',
    'updated_at': '2026-12-03T10:00:00.000Z',
  };
  Map<String, dynamic> list(
          List<Map<String, dynamic>> items, bool hasMore, String? cursor) =>
      {
        'object': 'list',
        'data': items,
        'has_more': hasMore,
        'next_cursor': cursor
      };

  test('create sends the documented request and idempotency key', () async {
    final h = Harness()..enqueueJson(202, topup);
    final result = await h.client.topups.create(
        const CreateTopupParams(
            amount: 500000,
            phone: '+255712345000',
            prompt: false,
            reference: 'FLOAT-DEC-03'),
        RequestOptions(idempotencyKey: 'topup-1'));
    final r = h.request();
    expect(r.method, 'POST');
    expect(r.url.path, '/v1/topups');
    expect(r.header('Idempotency-Key'), 'topup-1');
    expect(jsonDecode(r.bodyText), {
      'amount': 500000,
      'phone': '+255712345000',
      'prompt': false,
      'reference': 'FLOAT-DEC-03'
    });
    expect(result.id, id);
    expect(result.checkout, isNull);
    expect(result.fee, isNull);
    expect(result.prompt, isFalse);
  });

  test('create generates a key and omits prompt when unset', () async {
    final h = Harness()..enqueueJson(202, topup);
    await h.client.topups
        .create(const CreateTopupParams(amount: 5000, phone: '+255712345000'));
    expect(h.request().header('Idempotency-Key'), isNotEmpty);
    expect(jsonDecode(h.request().bodyText), isNot(contains('prompt')));
  });

  for (final bad in [
    const CreateTopupParams(amount: 999, phone: '+255712345000'),
    const CreateTopupParams(amount: 10000001, phone: '+255712345000'),
    const CreateTopupParams(amount: 5000, phone: '0712345000'),
    const CreateTopupParams(
        amount: 5000, phone: '+255712345000', currency: 'USD'),
    CreateTopupParams(
        amount: 5000, phone: '+255712345000', reference: 'x' * 121),
    CreateTopupParams(
        amount: 5000, phone: '+255712345000', description: 'x' * 256),
    const CreateTopupParams(
        amount: 5000, phone: '+255712345000', expiresIn: 59),
    const CreateTopupParams(
        amount: 5000, phone: '+255712345000', expiresIn: 86401),
  ]) {
    test('create rejects invalid params before sending: ${bad.toJson()}',
        () async {
      final h = Harness();
      await expectLater(
          h.client.topups.create(bad), throwsA(isA<InvalidRequestException>()));
      expect(h.requestCount, 0);
    });
  }

  test('get exposes checkout', () async {
    final h = Harness()
      ..enqueueJson(200, {
        ...topup,
        'status': 'requires_action',
        'checkout': {'pay_token': '80008000', 'qr': '000201010212', 'url': null}
      });
    final result = await h.client.topups.get(id);
    final r = h.request();
    expect(r.method, 'GET');
    expect(r.url.path, '/v1/topups/$id');
    expect(r.header('Idempotency-Key'), isNull);
    expect(result.checkout?.payToken, '80008000');
    expect(result.checkout?.url, isNull);
    expect(result.isTerminal, isFalse);
  });

  test('get rejects a malformed id', () async {
    final h = Harness();
    await expectLater(h.client.topups.get('../payments'),
        throwsA(isA<InvalidRequestException>()));
    expect(h.requestCount, 0);
  });

  test('list auto pages with the same limit', () async {
    final h = Harness()
      ..enqueueJson(
          200,
          list([
            {...topup, 'id': 'pay_1'}
          ], true, 'c2'))
      ..enqueueJson(
          200,
          list([
            {...topup, 'id': 'pay_2'}
          ], false, null));
    final page = await h.client.topups.list(const ListParams(limit: 1));
    expect(
        await page.autoPaging().map((t) => t.id).toList(), ['pay_1', 'pay_2']);
    expect(h.request(0).url.path, '/v1/topups');
    expect(h.request(1).url.query, 'limit=1&cursor=c2');
  });
}
