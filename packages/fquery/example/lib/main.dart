// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:basic/models/infinity.dart';
import 'package:basic/models/post.dart';
import 'package:basic/models/todos.dart';
import 'package:basic/pages/home.dart';
import 'package:basic/pages/infinity_page.dart';
import 'package:basic/pages/posts_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:fquery/fquery.dart';
import 'package:fquery_devtools/fquery_devtools.dart';
import 'pages/todos_page.dart';

final queryCache = QueryCache();

void main() {
  runApp(const App());
}

class App extends StatelessWidget {
  const App({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return CacheProvider(
      cache: queryCache,
      child: FqueryDevtools(
        dataSerializer: (value) {
          if (value is PageResult) {
            return {
              'page': value.page,
              'hasMore': value.hasMore,
              'content': value.content,
            };
          }
          return value;
        },
        dataDeserializer: (key, json) {
          if (key.raw.isNotEmpty && key.raw.first == 'todos' && json is List) {
            return json
                .whereType<Map>()
                .map((e) => Todo.fromMap(Map<String, dynamic>.from(e)))
                .toList();
          }
          if (key.raw.isNotEmpty && key.raw.first == 'posts' && json is Map) {
            return Post.fromMap(Map<String, dynamic>.from(json));
          }
          return json;
        },
        child: CupertinoApp(
          debugShowCheckedModeBanner: false,
          initialRoute: '/',
          theme: const CupertinoThemeData(
            brightness: Brightness.light,
          ),
          routes: {
            '/': (context) => const Home(),
            '/todos': (context) => const TodosPage(),
            '/posts': (context) => const PostsPage(),
            '/infinity': (context) => const InfinityPage(),
          },
        ),
      ),
    );
  }
}
