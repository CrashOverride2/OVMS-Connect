#!/usr/bin/env bash
#
# Re-applies the deployment-target patch to Flutter's generated Swift packages.
#
# Flutter writes FlutterGeneratedPluginSwiftPackage/Package.swift with the
# engine's minimum platform (iOS 13.0, macOS 10.15) instead of the project's, so
# plugins that need more fail package resolution:
#
#   The package product 'firebase-core' requires minimum platform version 15.0
#   for the iOS platform, but this target supports 13.0
#
# `flutter build ios` repairs this itself; `flutter pub get` and building from
# Xcode regenerate the manifest without it, so run this afterwards. Idempotent.
#
# Usage:
#   tool/patch_spm_deployment_target.sh            # patch ios + macos
#   tool/patch_spm_deployment_target.sh --check    # report only, exit 1 if stale

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
check_only=false
[[ "${1:-}" == "--check" ]] && check_only=true
stale=false

# True when $1 <= $2 as version numbers.
version_le() {
  [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1)" == "$1" ]]
}

patch_platform() {
  local platform_dir="$1" setting="$2" spm_key="$3"

  local pbxproj="$repo_root/$platform_dir/Runner.xcodeproj/project.pbxproj"
  local manifest="$repo_root/$platform_dir/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift"

  # Nothing generated yet (no `flutter pub get` since a clean).
  [[ -f "$manifest" && -f "$pbxproj" ]] || return 0

  # The lowest deployment target in the project: the generated package must
  # support everything that links it.
  local project_target
  project_target="$(grep -o "$setting = [0-9][0-9.]*" "$pbxproj" |
    awk '{print $3}' | sort -Vu | head -n1)"
  if [[ -z "$project_target" ]]; then
    echo "  $platform_dir: no $setting in project.pbxproj — skipped" >&2
    return 0
  fi

  local manifest_target
  manifest_target="$(sed -n "s/.*\.${spm_key}(\"\([0-9][0-9.]*\)\").*/\1/p" "$manifest" | head -n1)"
  if [[ -z "$manifest_target" ]]; then
    echo "  $platform_dir: no .$spm_key(\"…\") in Package.swift — skipped" >&2
    return 0
  fi

  if version_le "$project_target" "$manifest_target"; then
    echo "  $platform_dir: .$spm_key(\"$manifest_target\") already >= project's $project_target"
    return 0
  fi

  if $check_only; then
    echo "  $platform_dir: STALE — .$spm_key(\"$manifest_target\") < project's $project_target"
    stale=true
    return 0
  fi

  # Only the top-level `platforms:` entry; plugin manifests are left alone.
  sed -i '' "s/\.${spm_key}(\"${manifest_target}\")/.${spm_key}(\"${project_target}\")/" "$manifest"
  echo "  $platform_dir: .$spm_key(\"$manifest_target\") -> .$spm_key(\"$project_target\")"
}

echo "Patching FlutterGeneratedPluginSwiftPackage deployment targets:"
patch_platform ios IPHONEOS_DEPLOYMENT_TARGET iOS
patch_platform macos MACOSX_DEPLOYMENT_TARGET macOS

$stale && exit 1
exit 0
