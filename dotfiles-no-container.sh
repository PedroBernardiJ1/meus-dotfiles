#!/usr/bin/env bash
# dotfiles-no-container.sh — leva estes dotfiles para um container QUE JÁ ESTÁ RODANDO, sem mexer em
# nada do projeto (Dockerfile, run.sh, .vscode do laboratório continuam intocados).
#
# Uso (no host):  dotfiles_no_container <nome_ou_id_do_container> [usuario]
#   usuario: padrão é o usuário com que o container roda (o mesmo que o VS Code usa no Attach).
#
# O que faz:
#   1. copia esta pasta (sem o .git) para ~/meus-dotfiles dentro do container;
#   2. instala os pacotes que faltam (zsh, git...) como root — não depende de sudo no container;
#   3. roda o install.sh como o usuário (oh-my-zsh, p10k, ~/.zshrc, importa o ~/.bashrc do laboratório);
#   4. deixa o zsh como shell padrão do usuário, para os terminais do VS Code já abrirem em zsh.
#
# É uma CÓPIA, não um mount: mudanças feitas aqui no host só chegam rodando de novo. Container com
# --rm volta ao estado da imagem quando é recriado: rode de novo a cada container novo.
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
C="${1:-}"

if [ -z "$C" ]; then
  echo "uso: dotfiles_no_container <container> [usuario]" >&2
  echo "containers rodando:" >&2
  docker ps --format '  {{.Names}}  ({{.Image}})' >&2
  exit 1
fi

if [ "$(docker inspect -f '{{.State.Running}}' "$C" 2>/dev/null || true)" != "true" ]; then
  echo "[dotfiles] container '$C' não está rodando. Containers rodando:" >&2
  docker ps --format '  {{.Names}}  ({{.Image}})' >&2
  exit 1
fi

U="${2:-$(docker exec "$C" id -un)}"
HOME_C="$(docker exec -u "$U" "$C" sh -c 'echo "$HOME"')"
DEST="$HOME_C/meus-dotfiles"
echo "[dotfiles] container: $C | usuário: $U | destino: $DEST"

# 1. Cópia. Se a pasta já estiver MONTADA do host (ex.: run.sh do robotics_ros), não copia nada:
#    escrever por cima seria escrever no próprio repositório do host.
if docker exec "$C" sh -c "grep -qF ' $DEST ' /proc/self/mountinfo"; then
  echo "[dotfiles] $DEST já está montado do host: usando direto"
else
  # tar via docker exec -u: os arquivos ficam com o dono certo (o docker cp deixaria como root)
  tar -C "$DOTFILES_DIR" --exclude=.git -cf - . \
    | docker exec -i -u "$U" "$C" sh -c "mkdir -p '$DEST' && tar -C '$DEST' -xf -"
  echo "[dotfiles] copiado para $DEST"
fi

# 2. Pacotes de sistema, como root
docker exec -u 0 -e DOTFILES_SO_PACOTES=1 "$C" bash "$DEST/install.sh"

# 3. O resto, como o usuário
docker exec -u "$U" "$C" bash "$DEST/install.sh"

# 4. zsh como shell padrão (o Attach do VS Code abre o terminal com o shell do usuário)
docker exec -u 0 "$C" sh -c 'z="$(command -v zsh)" && { chsh -s "$z" "$1" 2>/dev/null || usermod -s "$z" "$1"; }' sh "$U" \
  && echo "[dotfiles] shell padrão de $U: zsh" \
  || echo "[dotfiles] AVISO: não consegui trocar o shell padrão; no terminal, rode: exec zsh"

echo
echo "[dotfiles] pronto. Terminal no container:  docker exec -it -u $U $C zsh"
echo "[dotfiles] (no VS Code com Attach, um terminal novo já abre em zsh)"
