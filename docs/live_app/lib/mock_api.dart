class DemoTodo {
  final int id;
  final String text;
  final bool isDone;

  const DemoTodo({
    required this.id,
    required this.text,
    this.isDone = false,
  });

  DemoTodo copyWith({int? id, String? text, bool? isDone}) {
    return DemoTodo(
      id: id ?? this.id,
      text: text ?? this.text,
      isDone: isDone ?? this.isDone,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'text': text,
        'isDone': isDone,
      };

  factory DemoTodo.fromMap(Map<String, dynamic> map) {
    return DemoTodo(
      id: map['id'] as int,
      text: map['text'] as String,
      isDone: map['isDone'] as bool? ?? false,
    );
  }
}

class DemoPage {
  final int page;
  final bool hasMore;
  final bool hasPrevious;
  final List<String> items;

  const DemoPage({
    required this.page,
    required this.hasMore,
    required this.hasPrevious,
    required this.items,
  });

  Map<String, dynamic> toMap() => {
        'page': page,
        'hasMore': hasMore,
        'hasPrevious': hasPrevious,
        'items': items,
      };

  factory DemoPage.fromMap(Map<String, dynamic> map) {
    return DemoPage(
      page: map['page'] as int,
      hasMore: map['hasMore'] as bool,
      hasPrevious: (map['hasPrevious'] as bool?) ?? (map['page'] as int) > 1,
      items: (map['items'] as List).cast<String>(),
    );
  }
}

class DemoUser {
  final int id;
  final String name;
  final String role;

  const DemoUser({
    required this.id,
    required this.name,
    required this.role,
  });
}

class LiveMockApi {
  LiveMockApi._();
  static final LiveMockApi instance = LiveMockApi._();

  static const int minPage = 1;
  static const int maxPage = 10;

  int networkLatencyMs = 550;

  // Stale-while-revalidate state
  int staleFetchCount = 0;
  bool failNextStaleRefresh = false;

  // Optimistic mutation todos state
  bool failNextTodoMutation = false;
  int _nextTodoId = 4;
  final List<DemoTodo> _optTodos = [
    const DemoTodo(id: 1, text: 'Try adding a todo below', isDone: true),
    const DemoTodo(id: 2, text: 'Toggle "Fail next write" to test rollback'),
    const DemoTodo(id: 3, text: 'Inspect live mutations in DevTools'),
  ];

  // Dedupe & dependent query state
  int sharedUserFetchCount = 0;
  static const List<DemoUser> users = [
    DemoUser(id: 1, name: 'Alice', role: 'Core Maintainer'),
    DemoUser(id: 2, name: 'Marco', role: 'Mobile Lead'),
    DemoUser(id: 3, name: 'Priya', role: 'UI Engineer'),
  ];

  // Infinite pagination state
  bool failNextPage = false;

  // GC profile state
  int gcFetchCount = 0;

  // Retry state
  int retryAttemptCounter = 0;
  int flakyFailuresRemaining = 0;

  Future<void> _delay([int? ms]) {
    return Future<void>.delayed(Duration(milliseconds: ms ?? networkLatencyMs));
  }

  Future<List<String>> fetchStaleTodos() async {
    staleFetchCount++;
    final n = staleFetchCount;
    await _delay();
    if (failNextStaleRefresh) {
      failNextStaleRefresh = false;
      throw Exception('Simulated 503 network error on fetch #$n');
    }
    return [
      'Publish v3.1 release notes (sync #$n)',
      'Review cached data freshness (sync #$n)',
    ];
  }

  Future<List<DemoTodo>> fetchTodos() async {
    await _delay(450);
    return List<DemoTodo>.from(_optTodos);
  }

  Future<DemoTodo> addTodo(String text) async {
    await _delay(650);
    if (failNextTodoMutation) {
      failNextTodoMutation = false;
      throw Exception('Server rejected "$text"');
    }
    final created = DemoTodo(id: _nextTodoId++, text: text);
    _optTodos.add(created);
    return created;
  }

  Future<DemoTodo> toggleTodo(int id, bool done) async {
    await _delay(500);
    if (failNextTodoMutation) {
      failNextTodoMutation = false;
      throw Exception('Failed to update todo #$id');
    }
    final idx = _optTodos.indexWhere((t) => t.id == id);
    if (idx != -1) {
      _optTodos[idx] = _optTodos[idx].copyWith(isDone: done);
      return _optTodos[idx];
    }
    throw Exception('Todo #$id not found');
  }

  Future<String> fetchSharedUser() async {
    sharedUserFetchCount++;
    final n = sharedUserFetchCount;
    await _delay(650);
    return 'Alice Chen · Request #$n';
  }

  Future<List<DemoUser>> fetchUsers() async {
    await _delay(350);
    return users;
  }

  Future<List<String>> fetchNotesForUser(int userId) async {
    await _delay(500);
    return [
      'User #$userId · Setup CacheProvider',
      'User #$userId · Add staleDuration: 30s',
      'User #$userId · Open DevTools overlay',
    ];
  }

  Future<DemoPage> fetchPage(int page) async {
    await _delay(450);
    if (failNextPage) {
      failNextPage = false;
      throw Exception('Error loading page $page');
    }
    final start = (page - 1) * 4 + 1;
    return DemoPage(
      page: page,
      hasPrevious: page > minPage,
      hasMore: page < maxPage,
      items: List<String>.generate(
        4,
        (i) => 'Page $page · Item #${start + i}',
      ),
    );
  }

  Future<String> fetchGcProfile() async {
    gcFetchCount++;
    final n = gcFetchCount;
    await _delay(400);
    return 'User #42 · Loaded (call #$n)';
  }

  Future<String> fetchFlakyData() async {
    retryAttemptCounter++;
    final attempt = retryAttemptCounter;
    await _delay(400);
    if (flakyFailuresRemaining > 0) {
      flakyFailuresRemaining--;
      throw Exception('Transient socket error on call #$attempt');
    }
    return 'Recovered cleanly on server call #$attempt';
  }
}
