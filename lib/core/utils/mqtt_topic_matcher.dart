bool isTopicMatched(String pattern, String topic) {
  final patternParts = pattern.split('/');
  final topicParts = topic.split('/');

  if (pattern.endsWith('/#')) {
    if (topicParts.length < patternParts.length - 1) {
      return false;
    }
    for (int i = 0; i < patternParts.length - 1; i++) {
      final patternPart = patternParts[i];
      if (patternPart != '+' && patternPart != topicParts[i]) {
        return false;
      }
    }
    return true;
  }

  if (patternParts.length != topicParts.length) {
    return false;
  }

  for (int i = 0; i < patternParts.length; i++) {
    final patternPart = patternParts[i];
    if (patternPart != '+' && patternPart != topicParts[i]) {
      return false;
    }
  }
  return true;
}