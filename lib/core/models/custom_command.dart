class CustomCommand {
  final String id;
  final String name;
  final String commandString;
  final bool needsPin;
  final String? iconCodepointHex;
  final String? colorHex;

  CustomCommand({
    required this.id,
    required this.name,
    required this.commandString,
    this.needsPin = false,
    this.iconCodepointHex,
    this.colorHex,
  });

  /// Whether [commandString] seems to contain the vehicle PIN: a standalone run
  /// of four to eight digits, as in `lock 1234`. The editor then points at
  /// "Requires PIN", since the command text is kept in plain preferences and in
  /// every backup. A heuristic: `homelink 1` and `charge current 16` do not
  /// match, a four-digit charge limit does.
  static bool looksLikeEmbeddedPin(String commandString) =>
      RegExp(r'(^|\s)\d{4,8}(?=\s|$)').hasMatch(commandString.trim());

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'commandString': commandString,
        'needsPin': needsPin,
        'iconCodepointHex': iconCodepointHex,
        'colorHex': colorHex,
      };

  factory CustomCommand.fromJson(Map<String, dynamic> json) => CustomCommand(
        id: json['id'] as String,
        name: json['name'] as String,
        commandString: json['commandString'] as String,
        needsPin: json['needsPin'] as bool? ?? false,
        iconCodepointHex: json['iconCodepointHex'] as String?,
        colorHex: json['colorHex'] as String?,
      );
}
