import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:yaml/yaml.dart';
import 'package:fl_clash/common/mitm_module.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Host-only modules', () {
    for (final source in [
      '[Host]\nmusic.example.com = music.example.com',
      '[Host]\nMusic.EXAMPLE.COM = music.example.com.',
      'hosts:\n  music.example.com:\n    - "music.example.com"',
      'hosts:\n  music.example.com: music.example.com',
    ]) {
      test('filters self mappings from $source', () {
        expect(parseSupportedModule(source).network.hosts, isEmpty);
      });
    }

    test('retains valid targets when a self mapping is removed', () {
      final module = parseSupportedModule('''
[Host]
music.example.com = music.example.com, 192.0.2.1
alias.example.com = entry.example.com
''');
      expect(module.network.hosts, {
        'music.example.com': ['192.0.2.1'],
        'alias.example.com': ['entry.example.com'],
      });
    });

    test('retains IP mappings, aliases and module metadata', () {
      final module = parseSupportedModule('''
#!name=Entry
[Host]
node.example.com = 192.0.2.1, 192.0.2.2
alias.example.com = node.example.com
''');
      expect(module.name, 'Entry');
      expect(module.network.hosts, {
        'node.example.com': ['192.0.2.1', '192.0.2.2'],
        'alias.example.com': ['node.example.com'],
      });
      expect(module.isEmpty, isFalse);
    });

    test('excludes rewrites, scripts, routing and other network settings', () {
      final module = parseSupportedModule(r'''
[Host]
node.example.com = 192.0.2.1
[General]
dns-server = 203.0.113.53
[Rule]
DOMAIN,example.com,REJECT
[URL Rewrite]
^https://example.com/a https://example.com/b 302
[Script]
sample = type=http-request,pattern=^https://example.com/,script-path=https://example.com/script.js
[MITM]
hostname = example.com
''');
      expect(module.network.hosts, isNotEmpty);
      expect(module.network.nameserver, isNull);
      expect(module.rules, isEmpty);
      expect(module.lines, isEmpty);
      expect(module.resourceUrls, isEmpty);
      expect(module.inlineResources, isEmpty);
      expect(module.ruleProviders, isEmpty);
      expect(module.declaredScripts, 0);
    });

    test(
      'later modules replace matching hosts while retaining other hosts',
      () {
        final merged = mergeMitmModules([], [
          parseSupportedModule(
            '[Host]\na.example.com = 192.0.2.1\nb.example.com = 192.0.2.2',
          ),
          parseSupportedModule('[Host]\na.example.com = 192.0.2.3'),
        ]);
        expect(merged.network.hosts, {
          'a.example.com': ['192.0.2.3'],
          'b.example.com': ['192.0.2.2'],
        });
        expect(merged.mitm.script, isEmpty);
      },
    );

    test(
      'generated profile applies hosts without enabling decryption or module rules',
      () async {
        final profile = await makeRealProfileTask(
          const MakeRealProfileState(
            profilesPath: '/profiles',
            profileId: 7,
            rawConfig: {
              'dns': {'enable': true},
              'rules': ['MATCH,DIRECT'],
            },
            realPatchConfig: PatchClashConfig(mitm: Mitm(enable: true)),
            appendSystemDns: false,
            proxyGroups: [],
            rules: [],
            addedRules: [],
            defaultUA: 'FlClash-Test',
            mitmModules: [
              MitmModuleSource(
                content:
                    '[Host]\nnode.example.com = 192.0.2.1\nmusic.example.com = music.example.com\n[Rule]\nDOMAIN,other.example,REJECT',
              ),
            ],
          ),
        );
        final config = loadYaml(profile.yaml) as YamlMap;
        expect(config['hosts']['node.example.com'], ['192.0.2.1']);
        expect(config['hosts'].containsKey('music.example.com'), isFalse);
        expect(config['dns']['use-hosts'], isTrue);
        expect(config['mitm']['enable'], isFalse);
        expect(
          (config['rules'] as List).join('\n'),
          isNot(contains('other.example')),
        );
      },
    );

    test('non-Host modules have no active content', () {
      final module = parseSupportedModule('[MITM]\nhostname = example.com');
      expect(module.isEmpty, isTrue);
    });
  }, skip: !hostModulesOnly);
}
