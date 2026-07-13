#!/bin/sh
set -e

next_tag() {
  image="$1"
  last=""

  # 1) regctl (recomendado: https://github.com/regclient/regclient)
  if command -v regctl >/dev/null 2>&1; then
    last=$(regctl tag list "$image" 2>/dev/null \
      | grep "^v[0-9]" | sed "s/v//" | sort -n | tail -1)
  fi

  # 2) skopeo (alternativa)
  if [ -z "$last" ] && command -v skopeo >/dev/null 2>&1; then
    last=$(skopeo list-tags "docker://${image}" 2>/dev/null \
      | grep -o '"v[0-9]*"' | sed 's/"//g; s/v//' | sort -n | tail -1)
  fi

  # 3) fallback: imágenes locales de Docker
  if [ -z "$last" ]; then
    last=$(docker images "$image" --format "{{.Tag}}" 2>/dev/null \
      | grep "^v[0-9]" | sed "s/v//" | sort -n | tail -1)
  fi

  echo $((last + 1))
}

case "${1:-dev}" in
  dev)
    export MY_APP_TAG=$(next_tag "harbor.playground.net/test/dev/provisioner-ui")
    exec skaffold dev
    ;;
  run|prod)
    export MY_APP_TAG=$(next_tag "harbor.playground.net/test/prod/provisioner-ui")
    exec skaffold run
    ;;
  *)
    echo "Uso: ./run.sh [dev|prod]"
    exit 1
    ;;
esac
