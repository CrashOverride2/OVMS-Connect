class PredefinedCommandCustomization {
  final String actionId;
  final String? nameOverride;
  final String? iconCodepointHex;
  final String? colorHex;

  PredefinedCommandCustomization({
    required this.actionId,
    this.nameOverride,
    this.iconCodepointHex,
    this.colorHex,
  });

  Map<String, dynamic> toJson() => {
        'actionId': actionId,
        'nameOverride': nameOverride,
        'iconCodepointHex': iconCodepointHex,
        'colorHex': colorHex,
      };

  factory PredefinedCommandCustomization.fromJson(Map<String, dynamic> json) =>
      PredefinedCommandCustomization(
        actionId: json['actionId'] as String,
        nameOverride: json['nameOverride'] as String?,
        iconCodepointHex: json['iconCodepointHex'] as String?,
        colorHex: json['colorHex'] as String?,
      );
}
