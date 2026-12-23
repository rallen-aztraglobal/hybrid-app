import 'package:flutter_test/flutter_test.dart';
import 'package:unitshift/gate/b_side_url.dart';

void main() {
  group('withAttribution', () {
    test('纯域名补上 af_id 与 af_campaign', () {
      final out = withAttribution(
        'https://www.waveplay.co/',
        afId: '1702345678901-1234567890123456789',
        afCampaign: 'MA090_P177',
      );
      final u = Uri.parse(out);
      expect(u.host, 'www.waveplay.co');
      expect(u.queryParameters['af_id'], '1702345678901-1234567890123456789');
      expect(u.queryParameters['af_campaign'], 'MA090_P177');
    });

    test('保留服务端已有参数与落地页路径', () {
      final out = withAttribution(
        'https://www.waveplay.co/promo?lang=en&tag=a&tag=b',
        afId: '1-2',
      );
      final u = Uri.parse(out);
      expect(u.path, '/promo');
      expect(u.queryParameters['lang'], 'en');
      expect(u.queryParametersAll['tag'], <String>['a', 'b']);
      expect(u.queryParameters['af_id'], '1-2');
      expect(u.queryParameters.containsKey('af_campaign'), isFalse);
    });

    test('同名参数被替换而不是重复', () {
      final out = withAttribution(
        'https://www.waveplay.co/?af_id=old&af_campaign=old',
        afId: 'new',
        afCampaign: 'X_P1',
      );
      final u = Uri.parse(out);
      expect(u.queryParametersAll['af_id'], <String>['new']);
      expect(u.queryParametersAll['af_campaign'], <String>['X_P1']);
    });

    test('campaign 里的空格等字符被正确转义、可原样解回', () {
      final out = withAttribution(
        'https://www.waveplay.co/',
        afId: '1-2',
        afCampaign: 'FB Promo & More_P9',
      );
      expect(Uri.parse(out).queryParameters['af_campaign'], 'FB Promo & More_P9');
    });

    test('没有值或地址非法时原样返回', () {
      const url = 'https://www.waveplay.co/?palcode=1';
      expect(withAttribution(url), url);
      expect(withAttribution(url, afId: '  ', afCampaign: ''), url);
      expect(withAttribution('not a url', afId: '1-2'), 'not a url');
    });
  });

  test('withAttribution：服务端参数一个字节不动（含解不成 UTF-8 的转义），不抛', () {
    expect(
      withAttribution('https://www.waveplay.co/?x=%FF&lang=a%20b&k=1+2', afId: '1-2'),
      'https://www.waveplay.co/?x=%FF&lang=a%20b&k=1+2&af_id=1-2',
    );
  });

  test('withAttribution：空格编成 %20、加号编成 %2B（Wave Play 前端按字面读 +）', () {
    expect(
      withAttribution('https://www.waveplay.co/', afId: '1-2', afCampaign: 'WP Android - BR+X_P177'),
      'https://www.waveplay.co/?af_id=1-2&af_campaign=WP%20Android%20-%20BR%2BX_P177',
    );
  });

  test('withAttribution：纯域名（服务端没参数时原样下发、不带 /）补根路径', () {
    expect(
      withAttribution('https://www.waveplay.co', afId: '1-2'),
      'https://www.waveplay.co/?af_id=1-2',
    );
  });

  group('resolveAgainstBSide', () {
    final base = Uri.parse(
      'https://www.waveplay.co/?af_id=1-2&af_campaign=MA_P7&lang=en',
    );

    test('相对路径带上基址参数（Uri.resolve 本会丢掉）', () {
      final u = resolveAgainstBSide(base, '/promotions')!;
      expect(u.path, '/promotions');
      expect(u.queryParameters['af_id'], '1-2');
      expect(u.queryParameters['af_campaign'], 'MA_P7');
      expect(u.queryParameters['lang'], 'en');
    });

    test('推送自带的同名参数优先', () {
      final u = resolveAgainstBSide(base, '/promotions?lang=tl&id=5')!;
      expect(u.queryParameters['lang'], 'tl');
      expect(u.queryParameters['id'], '5');
      expect(u.queryParameters['af_id'], '1-2');
    });

    test('外站绝对地址不带归因参数', () {
      final u = resolveAgainstBSide(base, 'https://other.example/x')!;
      expect(u.host, 'other.example');
      expect(u.queryParameters.containsKey('af_id'), isFalse);
    });

    test('基址没有参数时等同 Uri.resolve', () {
      final plain = Uri.parse('https://www.waveplay.co/');
      expect(resolveAgainstBSide(plain, '/a?b=1').toString(),
          'https://www.waveplay.co/a?b=1');
    });

    test('推送路径里有解不成 UTF-8 的转义：原样保留、照常补基址参数，不抛', () {
      final u = resolveAgainstBSide(base, '/a?x=%E0%A4');
      expect(u, isNotNull);
      expect(u!.path, '/a');
      expect(u.query, endsWith('x=%E0%A4'));
      expect(u.query, contains('af_id=1-2'));
    });
  });
}
