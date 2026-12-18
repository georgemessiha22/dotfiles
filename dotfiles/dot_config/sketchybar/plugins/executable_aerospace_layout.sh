#!/usr/bin/env bash

layout="$(aerospace list-windows --focused --format '%{window-layout}' 2>/dev/null | head -n 1 || true)"
if [ -z "$layout" ]; then
  layout="$(aerospace list-workspaces --focused --format '%{workspace-root-container-layout}' 2>/dev/null | head -n 1 || true)"
fi

case "$layout" in
  *accordion*)
    label="﯅"
    ;;
  floating)
    label=""
    ;;
  *)
    label=""
    ;;
esac

sketchybar --set aerospace_layout label="$label"
