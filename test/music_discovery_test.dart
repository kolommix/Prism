import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/features/library/presentation/add_folder.dart';

void main() {
  test('Windows uses physical folders and honors redirected downloads', () {
    final roots = standardAudioFolders(home: 'home', android: false, downloads: 'elsewhere', cloud: 'cloud');
    expect(
      roots.map((x) => p.relative(x)),
      unorderedEquals([p.join('home', 'Music'), 'elsewhere', p.join('cloud', 'Music')]),
    );
  });
  test('Android uses primary media folders without cloud or duplicates', () {
    expect(
      standardAudioFolders(home: 'root', android: true, cloud: 'unused').map((x) => p.relative(x)),
      unorderedEquals([p.join('root', 'Music'), p.join('root', 'Download')]),
    );
    expect(standardAudioFolders(home: 'root', android: false, cloud: 'root'), hasLength(2));
  });
}
