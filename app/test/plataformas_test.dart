// PGX-408: identificador único nas lojas e assinatura de release fora do código.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _id = 'app.cotacerta';

void main() {
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();
  final pbx = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();

  test('Android usa o identificador app.cotacerta', () {
    expect(gradle, contains('applicationId = "$_id"'));
    expect(gradle, contains('namespace = "$_id"'));
    expect(File('android/app/src/main/kotlin/app/cotacerta/MainActivity.kt').existsSync(), isTrue);
  });

  test('iOS usa o mesmo identificador', () {
    final ids = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);').allMatches(pbx).map((m) => m.group(1)).toSet();
    expect(ids, {_id, '$_id.RunnerTests'});
  });

  test('release assina com a chave de envio vinda de key.properties ou do ambiente, nunca do código', () {
    expect(gradle, contains('create("release")'));
    expect(gradle, contains('key.properties'));
    expect(gradle, contains('CC_UPLOAD_STORE_PASSWORD'));
    expect(gradle, isNot(contains('storePassword = "')));
    // sem a chave (dev local e CI de debug), o release cai na chave de debug e avisa
    expect(gradle, contains('signingConfigs.getByName("debug")'));
  });

  test('iOS declara o Associated Domains para os links do convite', () {
    final ent = File('ios/Runner/Runner.entitlements');
    expect(ent.existsSync(), isTrue);
    expect(ent.readAsStringSync(), contains('applinks:cotacerta.app'));
    expect(pbx, contains('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'));
  });
}
