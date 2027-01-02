import Foundation
import JavaScriptCore

/// Web basics that JavaScriptCore leaves out and that module scripts expect from their host app.
enum ModuleWebAPI {
  static func install(in context: JSContext) {
    let decode: @convention(block) (String) -> String? = { decodeBase64($0) }
    let encode: @convention(block) (String) -> String? = { $0.data(using: .isoLatin1)?.base64EncodedString() }
    let utf8: @convention(block) (String) -> [Int] = { $0.utf8.map(Int.init) }
    let text: @convention(block) ([Int]) -> String = { String(decoding: $0.map { UInt8(truncatingIfNeeded: $0) }, as: UTF8.self) }
    let random: @convention(block) (Int) -> [Int] = { count in (0..<max(0, min(count, 65_536))).map { _ in Int(UInt32.random(in: .min ... .max)) } }
    let parse: @convention(block) (String, String) -> [String: String]? = { url(String($0), base: String($1)) }
    context.setObject(decode, forKeyedSubscript: "__saizenDecode" as NSString)
    context.setObject(encode, forKeyedSubscript: "__saizenEncode" as NSString)
    context.setObject(utf8, forKeyedSubscript: "__saizenUTF8" as NSString)
    context.setObject(text, forKeyedSubscript: "__saizenText" as NSString)
    context.setObject(random, forKeyedSubscript: "__saizenRandom" as NSString)
    context.setObject(parse, forKeyedSubscript: "__saizenURL" as NSString)
    context.evaluateScript(script)
  }

  static func decodeBase64(_ raw: String) -> String? {
    var clean = raw.filter { !$0.isWhitespace }
    while clean.count % 4 != 0, clean.count % 4 != 1 { clean += "=" }
    return Data(base64Encoded: clean).flatMap { String(data: $0, encoding: .isoLatin1) }
  }

  static func url(_ raw: String, base: String) -> [String: String]? {
    guard let url = URL(string: raw, relativeTo: base.isEmpty ? nil : URL(string: base))?.absoluteURL,
          let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let scheme = parts.scheme, let host = parts.host else { return nil }
    let port = parts.port.map(String.init) ?? ""
    let query = parts.percentEncodedQuery ?? "", hash = parts.percentEncodedFragment ?? ""
    let path = parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath
    return ["protocol": scheme.lowercased() + ":", "hostname": host.lowercased(), "port": port, "pathname": path,
            "search": query.isEmpty ? "" : "?" + query, "hash": hash.isEmpty ? "" : "#" + hash]
  }

  private static let script = """
  this.atob = function(s) {
    var out = __saizenDecode(String(s));
    if (out === null || out === undefined) throw new Error('Invalid base64');
    return out;
  };
  this.btoa = function(s) {
    var out = __saizenEncode(String(s));
    if (out === null || out === undefined) throw new Error('Invalid character');
    return out;
  };
  this.TextEncoder = function() {};
  TextEncoder.prototype.encode = function(s) { return new Uint8Array(__saizenUTF8(s === undefined ? '' : String(s))); };
  this.TextDecoder = function() {};
  TextDecoder.prototype.decode = function(b) {
    if (!b) return '';
    var bytes = b instanceof ArrayBuffer ? new Uint8Array(b) : new Uint8Array(b.buffer, b.byteOffset, b.byteLength);
    return __saizenText(Array.from(bytes)).replace(/^\\uFEFF/, '');
  };
  this.crypto = { getRandomValues: function(a) {
    var r = __saizenRandom(a.length);
    for (var i = 0; i < a.length; i++) a[i] = r[i];
    return a;
  } };
  this.URLSearchParams = function(init) {
    var list = this._list = [];
    if (init && typeof init === 'object') {
      (Array.isArray(init) ? init : Object.entries(init)).forEach(function(p) { list.push([String(p[0]), String(p[1])]); });
    } else {
      var read = function(s) { try { return decodeURIComponent(s.replace(/\\+/g, ' ')); } catch (e) { return s; } };
      String(init || '').replace(/^\\?/, '').split('&').forEach(function(p) {
        if (!p) return;
        var at = p.indexOf('=');
        list.push(at < 0 ? [read(p), ''] : [read(p.slice(0, at)), read(p.slice(at + 1))]);
      });
    }
  };
  URLSearchParams.prototype = {
    get: function(k) { var f = this._list.find(function(p) { return p[0] === k; }); return f ? f[1] : null; },
    getAll: function(k) { return this._list.filter(function(p) { return p[0] === k; }).map(function(p) { return p[1]; }); },
    has: function(k) { return this.get(k) !== null; },
    append: function(k, v) { this._list.push([String(k), String(v)]); },
    set: function(k, v) {
      var f = this._list.find(function(p) { return p[0] === k; });
      if (!f) return this.append(k, v);
      f[1] = String(v);
      this._list = this._list.filter(function(p) { return p === f || p[0] !== k; });
    },
    'delete': function(k) { this._list = this._list.filter(function(p) { return p[0] !== k; }); },
    forEach: function(fn) { this._list.forEach(function(p) { fn(p[1], p[0]); }); },
    entries: function() { return this._list.slice()[Symbol.iterator](); },
    toString: function() {
      return this._list.map(function(p) { return encodeURIComponent(p[0]) + '=' + encodeURIComponent(p[1]); }).join('&');
    }
  };
  URLSearchParams.prototype[Symbol.iterator] = URLSearchParams.prototype.entries;
  this.URL = function(raw, base) {
    var p = __saizenURL(String(raw), base === undefined ? '' : String(base));
    if (!p) throw new TypeError('Invalid URL');
    this.protocol = p.protocol; this.hostname = p.hostname; this.port = p.port;
    this.pathname = p.pathname; this.hash = p.hash; this._search = p.search;
    this.searchParams = new URLSearchParams(p.search);
    this._query = this.searchParams.toString();
  };
  URL.prototype = {
    get host() { return this.hostname + (this.port ? ':' + this.port : ''); },
    get origin() { return this.protocol + '//' + this.host; },
    get search() {
      // Keep the original spelling, because signed links break when it changes.
      var now = this.searchParams.toString();
      return now === this._query ? this._search : now ? '?' + now : '';
    },
    set search(value) {
      value = String(value);
      this._search = value && value !== '?' ? (value[0] === '?' ? value : '?' + value) : '';
      this.searchParams = new URLSearchParams(this._search);
      this._query = this.searchParams.toString();
    },
    get href() { return this.origin + this.pathname + this.search + this.hash; },
    set href(value) { URL.call(this, value); },
    toString: function() { return this.href; },
    toJSON: function() { return this.href; }
  };
  """
}
