/// What the language model is told of an action beyond its title: what it
/// does, when to use it and when not, what it returns, and every argument
/// with its unit, range and default. [example] is one set of arguments.
///
/// `docs/voice_tools.json` is made from this and the actions; a test holds
/// every action and argument to it.
class Guide {
  const Guide(this.text, {this.params = const {}, this.example});
  final String text;
  final Map<String, String> params;
  final Map<String, Object?>? example;
}
