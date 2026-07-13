/// Minimal, resilient models over the Ory Kratos public API JSON.
///
/// We keep these intentionally loose (Map-backed with typed getters) so schema
/// tweaks on the Kratos side — extra traits, new methods — don't break parsing.
library;

/// A self-service flow (login / registration / settings / recovery /
/// verification). The important part for a native client is [ui], which
/// describes the form to render and where to submit it.
class KratosFlow {
  KratosFlow(this.raw);

  final Map<String, dynamic> raw;

  String get id => raw['id'] as String? ?? '';

  KratosUi get ui => KratosUi(raw['ui'] as Map<String, dynamic>? ?? const {});

  /// The "init" half of the native social-sign-in exchange code. Present only
  /// when the flow was created with `return_session_token_exchange_code=true`.
  /// Combined with the `code` from the deep-link callback, it's redeemed at
  /// `/sessions/token-exchange` for a session token.
  String get sessionTokenExchangeCode =>
      raw['session_token_exchange_code'] as String? ?? '';
}

/// The `ui` block: the submit action URL, HTTP method, the list of form nodes,
/// and any flow-level messages (e.g. "The provided credentials are invalid").
class KratosUi {
  KratosUi(this.raw);

  final Map<String, dynamic> raw;

  /// Absolute URL to POST the completed form to.
  String get action => raw['action'] as String? ?? '';

  String get method => raw['method'] as String? ?? 'POST';

  List<KratosNode> get nodes => (raw['nodes'] as List<dynamic>? ?? const [])
      .whereType<Map<String, dynamic>>()
      .map(KratosNode.new)
      .toList();

  List<KratosMessage> get messages =>
      (raw['messages'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(KratosMessage.new)
          .toList();
}

/// One form node. For native flows the ones we care about are `input` nodes
/// (text fields, hidden values, submit buttons). Nodes carry their own
/// validation [messages] (e.g. "is required").
class KratosNode {
  KratosNode(this.raw);

  final Map<String, dynamic> raw;

  String get type => raw['type'] as String? ?? '';

  /// Kratos groups: `default`, `password`, `oidc`, `code`, `totp`, `link`, ...
  String get group => raw['group'] as String? ?? 'default';

  Map<String, dynamic> get attributes =>
      raw['attributes'] as Map<String, dynamic>? ?? const {};

  Map<String, dynamic> get meta =>
      raw['meta'] as Map<String, dynamic>? ?? const {};

  String get name => attributes['name'] as String? ?? '';

  /// HTML input type: text, email, password, hidden, submit, button, ...
  String get inputType => attributes['type'] as String? ?? 'text';

  dynamic get value => attributes['value'];

  bool get required => attributes['required'] as bool? ?? false;

  bool get disabled => attributes['disabled'] as bool? ?? false;

  bool get isInput => type == 'input';
  bool get isHidden => inputType == 'hidden';
  bool get isSubmit => inputType == 'submit' || inputType == 'button';
  bool get isPassword => inputType == 'password';

  /// Human label — Kratos puts it either on `meta.label.text` (buttons) or
  /// `attributes.label.text` (fields).
  String? get label {
    final metaLabel = (meta['label'] as Map<String, dynamic>?)?['text'];
    if (metaLabel is String && metaLabel.isNotEmpty) return metaLabel;
    final attrLabel = (attributes['label'] as Map<String, dynamic>?)?['text'];
    if (attrLabel is String && attrLabel.isNotEmpty) return attrLabel;
    return null;
  }

  List<KratosMessage> get messages =>
      (raw['messages'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(KratosMessage.new)
          .toList();
}

/// A UI message. `type` is `info`, `error`, or `success`.
class KratosMessage {
  KratosMessage(this.raw);

  final Map<String, dynamic> raw;

  int get id => raw['id'] as int? ?? 0;
  String get text => raw['text'] as String? ?? '';
  String get type => raw['type'] as String? ?? 'info';
  bool get isError => type == 'error';
}

/// The successful auth payload from a native login/registration submit.
class KratosLoginSuccess {
  KratosLoginSuccess({required this.sessionToken, required this.session});

  final String sessionToken;
  final Map<String, dynamic> session;

  factory KratosLoginSuccess.fromJson(Map<String, dynamic> json) {
    return KratosLoginSuccess(
      sessionToken: json['session_token'] as String? ?? '',
      session: json['session'] as Map<String, dynamic>? ?? const {},
    );
  }
}

/// A Kratos session (from `/sessions/whoami` or a successful login).
class KratosSession {
  KratosSession(this.raw);

  final Map<String, dynamic> raw;

  bool get active => raw['active'] as bool? ?? false;

  Map<String, dynamic> get identity =>
      raw['identity'] as Map<String, dynamic>? ?? const {};

  String get identityId => identity['id'] as String? ?? '';

  Map<String, dynamic> get traits =>
      identity['traits'] as Map<String, dynamic>? ?? const {};

  String? get email => traits['email'] as String?;
  String? get name => traits['name'] as String?;
  String? get username => traits['username'] as String?;
  String? get avatar => traits['avatar'] as String?;
}
