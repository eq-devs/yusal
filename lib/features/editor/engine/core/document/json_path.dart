/// Where a value is in a design file, such as `/floors/0/rooms/2/name`.
/// Every value read has one and only a wrong one shows it, so the text is
/// put together only then.
class JsonPath {
  const JsonPath(JsonPath this._parent, this._key);
  const JsonPath._root()
      : _parent = null,
        _key = '';
  static const root = JsonPath._root();

  final JsonPath? _parent;

  /// A field's name, or a place in a list.
  final Object _key;

  JsonPath operator /(Object key) => JsonPath(this, key);

  @override
  String toString() => _parent == null ? '' : '$_parent/$_key';
}
