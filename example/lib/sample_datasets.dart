/// Built-in and remote datasets used by the interactive `flutter_json_tree` showcase.
class ExampleDataset {
  /// Creates a dataset entry.
  const ExampleDataset({
    required this.id,
    required this.label,
    required this.subtitle,
    this.localBuilder,
    this.url,
    this.isCustom = false,
  });

  /// Stable dataset identifier.
  final String id;

  /// Human-readable display label.
  final String label;

  /// Short description shown beside the selector.
  final String subtitle;

  /// Synchronous generator for local datasets.
  final Object? Function()? localBuilder;

  /// Remote JSON endpoint, if any.
  final String? url;

  /// Whether this entry uses user-edited JSON input.
  final bool isCustom;
}

/// Default JSON text loaded into the custom JSON editor.
const String defaultCustomJsonText = '''{
  "project": "flutter_json_tree",
  "version": "0.0.1",
  "features": [
    "search",
    "jsonpath",
    "multi-select",
    "adaptive-metrics"
  ],
  "accent": "#4F46E5",
  "docs": "https://pub.dev/packages/flutter_json_tree"
}''';

/// Sample JSONPath expressions offered as quick-run chips.
const List<String> sampleJsonPaths = <String>[
  r'$.contributors[*].name',
  r'$..id',
  r'$.metadata.*',
  r'$.items[-1]',
];

/// Available showcase datasets.
final List<ExampleDataset> exampleDatasets = <ExampleDataset>[
  ExampleDataset(
    id: 'showcase',
    label: 'Showcase',
    subtitle: 'Nested, links, colors, cycle',
    localBuilder: buildShowcaseDataset,
  ),
  ExampleDataset(
    id: 'order',
    label: 'REST Order',
    subtitle: 'API payload example',
    localBuilder: buildOrderDataset,
  ),
  ExampleDataset(
    id: 'people',
    label: 'People (nested, missing cells)',
    subtitle: 'Repeated cities, nested addresses, gaps',
    localBuilder: buildPeopleDataset,
  ),
  ExampleDataset(
    id: 'large',
    label: 'Large (2,500 items)',
    subtitle: '~22,500 nodes',
    localBuilder: () => buildLargeDataset(2500),
  ),
  ExampleDataset(
    id: 'mb1',
    label: 'Users, 1 MB',
    subtitle: '3,200 users, 53,000 nodes',
    localBuilder: () => buildUsersDataset(3200),
  ),
  ExampleDataset(
    id: 'mb10',
    label: 'Users, 10 MB',
    subtitle: '32,000 users, 530,000 nodes',
    localBuilder: () => buildUsersDataset(32000),
  ),
  const ExampleDataset(
    id: 'github',
    label: 'GitHub: Flutter',
    subtitle: 'Remote API object',
    url: 'https://api.github.com/repos/flutter/flutter',
  ),
  const ExampleDataset(
    id: 'users',
    label: 'DummyJSON: Users',
    subtitle: 'Remote nested list',
    url: 'https://dummyjson.com/users?limit=20',
  ),
  const ExampleDataset(
    id: 'custom',
    label: 'Custom JSON',
    subtitle: 'Edit your own payload',
    isCustom: true,
  ),
];

/// Builds the default showcase dataset featuring circular references, hex
/// colors, URLs, special keys, and a medium array.
Object buildShowcaseDataset() {
  final root = <String, Object?>{
    'metadata': <String, Object?>{
      'id': 'jt_showcase_001',
      'generatedAt': '2026-12-06T10:30:00Z',
      'refreshSeconds': 900,
      'keepFor': 'P1M',
      'status': 'active',
      'tags': ['flutter', 'json', 'tree-view', 'adaptive'],
      'palette': {'primary': '#4F46E5', 'accent': '#00BFA5', 'warn': '#FF7043'},
      'embeddedJson': '{"theme": "dark", "retries": 3, "flags": [true, false]}',
      'nested': {
        'deep': {
          'evenDeeper': {
            'level4': {
              'message':
                  'Deep nesting stays responsive with flat-list rendering.',
              'reachable': true,
            },
          },
        },
      },
    },
    'specialKeys': {
      'key with spaces': 'Supported',
      'key.with.dots': 'Escaped in JSONPath',
      'key/with/slashes': 'Supported',
      r"$['quoted']": 'Handled cleanly',
    },
    'contributors': [
      {
        'id': 1,
        'name': 'Alex',
        'role': 'Maintainer',
        'links': {
          'repo': 'https://github.com/karnadii/flutter_json_tree',
          'site': null,
        },
      },
      {
        'id': 2,
        'name': 'Sam',
        'role': 'Design Systems',
        'links': {'docs': 'https://pub.dev/packages/flutter_json_tree'},
      },
    ],
    'items': List<Map<String, Object?>>.generate(
      40,
      (i) => {
        'id': i,
        'label': 'Record #$i',
        'even': i.isEven,
        'metrics': {'score': i * 12.5, 'active': i % 3 == 0},
      },
    ),
    'circularRef': <String, Object?>{},
  };

  (root['circularRef']! as Map<String, Object?>)['self'] = root;
  (root['metadata']! as Map<String, Object?>)['parent'] = root;
  return root;
}

/// Builds a realistic e-commerce REST payload.
Object buildOrderDataset() => {
  'orderId': 'ORD-2026-90412',
  'currency': 'USD',
  'totalCents': 14850,
  'paid': true,
  'customer': {
    'id': 'cust_841',
    'name': 'Jordan Lee',
    'email': 'jordan@example.com',
    'tier': 'plus',
  },
  'shippingAddress': {
    'line1': '742 Evergreen Terrace',
    'city': 'Springfield',
    'postalCode': '97477',
    'country': 'US',
  },
  'items': [
    {
      'sku': 'KB-MECH-75',
      'title': 'Compact Mechanical Keyboard',
      'qty': 1,
      'unitCents': 11900,
    },
    {
      'sku': 'CBL-USBC-2M',
      'title': 'Braided USB-C Cable',
      'qty': 2,
      'unitCents': 1475,
    },
  ],
  'trackingUrl': 'https://example.com/track/ORD-2026-90412',
  'notes': null,
};

/// Builds a people dataset with nested objects, repeated values, and
/// missing cells — shaped to exercise Table search, filtering, scope,
/// and row selection across all three modes.
Object buildPeopleDataset() => <String, Object?>{
  'people': <Object?>[
    <String, Object?>{
      'id': 1,
      'name': 'Ada Lovelace',
      'city': 'London',
      'address': {'city': 'London', 'zip': 'SW1A'},
      'tags': ['math', 'poetry'],
      'active': true,
    },
    <String, Object?>{
      'id': 2,
      'name': 'Alan Turing',
      'city': 'London',
      'address': {'city': 'London'},
      'tags': ['crypto'],
      // 'active' intentionally missing.
    },
    <String, Object?>{
      'id': 3,
      'name': 'Grace Hopper',
      // 'city' intentionally missing.
      'address': {'city': 'New York', 'zip': '10001'},
      'tags': <Object?>[],
      'active': true,
      'nickname': 'Amazing Grace',
    },
    <String, Object?>{
      'id': 4,
      'name': 'Edsger Dijkstra',
      'city': 'Amsterdam',
      // 'address' intentionally missing.
      'tags': ['math'],
      'active': false,
    },
  ],
};

/// Generates a synthetic array of [count] objects for performance testing.
Object buildLargeDataset(int count) => List<Map<String, Object?>>.generate(
  count,
  (i) => {
    'id': i,
    'label': 'Item #$i',
    'category': i.isEven ? 'even' : 'odd',
    'payload': {'value': i * 100, 'flagged': i % 10 == 0},
  },
);

/// Generates [count] users, about 330 characters each in Code.
Object buildUsersDataset(int count) {
  const words = [
    'maple', 'river', 'stone', 'cloud', 'amber', 'cedar', 'ember', 'frost', //
  ];
  String word(int seed) => words[seed * 7919 % words.length];
  return <String, Object?>{
    'version': 1,
    'users': [
      for (var i = 0; i < count; i++)
        <String, Object?>{
          'id': i,
          'name': '${word(i)} ${word(i ~/ 8 + 3)}',
          'email': '${word(i + 1)}$i@example.com',
          'active': i.isEven,
          'score': i * 7919 % 100000 / 100,
          'address': <String, Object?>{
            'street': '$i ${word(i + 2)} street',
            'city': word(i ~/ 5),
            'zip': '${10000 + i % 90000}',
          },
          'tags': <Object?>[word(i + 4), word(i ~/ 3)],
          'note': null,
        },
    ],
  };
}
