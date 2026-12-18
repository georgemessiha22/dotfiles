#!/usr/bin/env bash

sid="${1:-}"
if [ -z "$sid" ] && [[ "$NAME" == space.* ]]; then
  sid="${NAME#space.}"
fi
if [ -z "$sid" ]; then
  exit 0
fi

focused="${FOCUSED_WORKSPACE:-}"
if [ -z "$focused" ]; then
  focused="$(aerospace list-workspaces --focused 2>/dev/null || true)"
fi

if [ "$sid" = "$focused" ]; then
  sketchybar --set "$NAME" background.drawing=on
else
  sketchybar --set "$NAME" background.drawing=off
fi

icon_strip=""
apps="$(aerospace list-windows --workspace "$sid" --format '%{app-name}' 2>/dev/null || true)"
if [ -n "$apps" ]; then
  while IFS= read -r app; do
    [ -z "$app" ] && continue
    icon_strip+=" $( "$CONFIG_DIR/plugins/icon_map_fn.sh" "$app" )"
  done <<< "$apps"
fi

sketchybar --set "$NAME" label="$icon_strip"
