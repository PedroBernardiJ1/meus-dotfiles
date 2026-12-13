#!/usr/bin/env bash
# install.sh — prepara uma máquina (container OU host): zsh + oh-my-zsh + powerlevel10k, os dotfiles
# e, onde houver ROS, as ferramentas de ROS e o .vscode do workspace.
# Pode rodar quantas vezes quiser (idempotente): o que já está pronto é pulado.
#
# Variáveis opcionais:
#   ROS_WS_DIR=/caminho/do/ws   workspace onde o .vscode será copiado (padrão: ~/ros_ws)
#   SET_DEFAULT_SHELL=1         também troca o shell padrão do usuário para zsh (chsh)
#   DOTFILES_SO_PACOTES=1       só instala os pacotes de sistema e sai (o dotfiles-no-container.sh
#                               usa isso para rodar essa parte como root, sem depender de sudo)
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROS_WS_DIR="${ROS_WS_DIR:-$HOME/ros_ws}"
TEM_ROS=0; [ -d /opt/ros ] && TEM_ROS=1

# sudo só quando for preciso: containers que rodam como root costumam nem ter o sudo instalado
SUDO=""
precisa_root() {
  [ "$(id -u)" -eq 0 ] && return 0
  command -v sudo >/dev/null 2>&1 || { echo "[install] precisa rodar como root ou ter sudo instalado" >&2; exit 1; }
  SUDO="sudo"
}

# ── 1. Pacotes de sistema ───────────────────────────────────────────────────────────────────────
# Confere ferramenta por ferramenta e instala só o que falta. As de ROS só entram onde há ROS:
# assim o mesmo script roda no host sem tentar instalar rosdep/colcon nele.
declare -A NEED=(
  [zsh]=zsh
  [curl]=curl
  [git]=git
)
if [ "$TEM_ROS" = 1 ]; then
  NEED+=(
    [gdb]=gdb
    [jq]=jq
    [rosdep]=python3-rosdep
    [colcon]=python3-colcon-common-extensions
    [register-python-argcomplete]=python3-argcomplete
  )
fi
missing=()
for cmd in "${!NEED[@]}"; do
  command -v "$cmd" >/dev/null 2>&1 || missing+=("${NEED[$cmd]}")
done

# Roda um comando sem despejar a saída no terminal (apt e git falam MUITO); se falhar, mostra tudo.
quieto() {
  local log; log="$(mktemp)"
  if "$@" >"$log" 2>&1; then rm -f "$log"; return 0; fi
  cat "$log" >&2; rm -f "$log"; return 1
}

if [ "${#missing[@]}" -gt 0 ]; then
  echo "[install] instalando: ${missing[*]}"
  precisa_root
  quieto $SUDO apt-get update || echo "[install] AVISO: apt-get update falhou; tentando instalar mesmo assim"
  APT=($SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends)
  # tudo de uma vez (bem mais rápido); se algum pacote não existir, tenta um por um para salvar o resto
  if ! quieto "${APT[@]}" "${missing[@]}"; then
    for pkg in "${missing[@]}"; do
      quieto "${APT[@]}" "$pkg" || echo "[install] AVISO: não consegui instalar '$pkg' (instale depois, se precisar)"
    done
  fi
fi

for essencial in zsh git curl; do
  command -v "$essencial" >/dev/null 2>&1 || { echo "[install] ERRO: '$essencial' é indispensável e não está instalado" >&2; exit 1; }
done

if [ "${DOTFILES_SO_PACOTES:-0}" = "1" ]; then
  echo "[install] pacotes ok (DOTFILES_SO_PACOTES=1: parando aqui)"
  exit 0
fi

# ── 2. Oh My Zsh ────────────────────────────────────────────────────────────────────────────────
clone_se_faltar() {   # clone_se_faltar <url> <destino>
  [ -d "$2" ] && return 0
  echo "[install] baixando $(basename "$2")"
  quieto git clone --depth=1 "$1" "$2"
}
# O instalador oficial do oh-my-zsh baixa o histórico inteiro do repositório e cria um ~/.zshrc
# que seria trocado logo abaixo. Um clone raso dá o mesmo resultado em uma fração do tempo.
clone_se_faltar https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"

ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

# ── 3. Plugins e tema ───────────────────────────────────────────────────────────────────────────
clone_se_faltar https://github.com/zsh-users/zsh-autosuggestions        "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
clone_se_faltar https://github.com/zsh-users/zsh-syntax-highlighting.git "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
clone_se_faltar https://github.com/romkatv/powerlevel10k.git            "$ZSH_CUSTOM/themes/powerlevel10k"

# ── 4. ~/.zshrc: um arquivo curto que faz source do zshrc deste repositório ──────────────────────
# Por que não um link simbólico: instaladores (conda init, way2go...) editam o ~/.zshrc com
# "sed -i" ou acrescentando linhas. Num link, o "sed -i" troca o link por um arquivo comum (e você
# perde o vínculo com o repositório sem perceber); os acréscimos cairiam dentro do repositório.
# Com o arquivo curto, essas ferramentas mexem só nele, e o repositório continua limpo.
ZSHRC="$HOME/.zshrc"
LINHA_SOURCE="source \"$DOTFILES_DIR/zshrc\""
OMZ_TEMPLATE="$HOME/.oh-my-zsh/templates/zshrc.zsh-template"

ULTIMO_BACKUP=""
backup() {   # backup <arquivo>
  local bak; bak="$1.bak.$(date +%s)"
  mv "$1" "$bak"
  ULTIMO_BACKUP="$bak"
  echo "[install] backup: $1 -> $bak"
}

# Ambiente que já existia na máquina (ex.: o laboratório configurou o container no ~/.bashrc).
# O zsh NÃO lê o ~/.bashrc: sem isto, ROS_DOMAIN_ID, RMW_IMPLEMENTATION, o source do workspace
# deles etc. sumiriam em silêncio ao trocar de shell. Pega só as linhas "export ..." e "source ...":
#   - ignora as que são iguais às do arquivo-padrão (/etc/skel/.bashrc, modelo do oh-my-zsh);
#   - ignora o que o zshrc do repositório já faz (ROS base, oh-my-zsh, p10k, argcomplete...);
#   - "source .../setup.bash" vira "setup.zsh" (o ROS gera os dois); outro .bash fica comentado,
#     porque script de bash nem sempre funciona no zsh.
RE_EXPORT='^export[[:space:]]+[A-Za-z_][A-Za-z0-9_]*='
RE_SOURCE='^(source|\.)[[:space:]]+([^[:space:];&|]+)[[:space:]]*$'
RE_SOURCE_COMPLEXO='^(source|\.)[[:space:]]'
importar_ambiente() {   # importar_ambiente <arquivo> [arquivo_padrao]
  local arq="$1" ref="${2:-}" linha alvo
  [ -f "$arq" ] || return 0
  { if [ -n "$ref" ] && [ -f "$ref" ]; then grep -vxF -f "$ref" "$arq" || true; else cat "$arq"; fi; } |
  while IFS= read -r linha; do
    linha="${linha#"${linha%%[![:space:]]*}"}"   # tira a indentação
    case "$linha" in
      ''|'#'*|*oh-my-zsh*|*p10k*|*powerlevel*|*/opt/ros/*|*argcomplete*|*bash_completion*|*bash_aliases*|*meus-dotfiles*|*.vscode/ros.zsh*) continue ;;
      # Prompt do bash (\u@\h:\w...): no zsh, PS1 é o mesmo que PROMPT e apagaria o p10k.
      # Se o prompt deles mostrava o ROS_DOMAIN_ID, o p10k já mostra (segmento ros_domain).
      export\ PS1=*|export\ PS2=*|export\ PROMPT=*|export\ PROMPT_COMMAND=*|PS1=*|PROMPT_COMMAND=*) continue ;;
      # o zshrc já faz source do install/ do $ROS_WS_DIR (escrito como /home/..., ~/... ou $HOME/...)
      *"$ROS_WS_DIR/install/"*|*"~${ROS_WS_DIR#"$HOME"}/install/"*|*'$HOME'"${ROS_WS_DIR#"$HOME"}/install/"*) continue ;;
    esac
    if [[ "$linha" =~ $RE_EXPORT ]]; then
      echo "$linha"
    elif [[ "$linha" =~ $RE_SOURCE ]]; then
      alvo="${BASH_REMATCH[2]}"
      case "$alvo" in
        *setup.bash) echo "[[ -f ${alvo%.bash}.zsh ]] && source ${alvo%.bash}.zsh" ;;
        *.bash)      echo "# (script de bash: confira se funciona no zsh) source $alvo" ;;
        *)           echo "[[ -f $alvo ]] && source $alvo" ;;
      esac
    elif [[ "$linha" =~ $RE_SOURCE_COMPLEXO ]]; then
      echo "# (confira) $linha"
    fi
  done
}

if [ -f "$ZSHRC" ] && [ ! -L "$ZSHRC" ] && grep -qxF "$LINHA_SOURCE" "$ZSHRC"; then
  echo "[install] ~/.zshrc já carrega $DOTFILES_DIR/zshrc"
else
  if [ -L "$ZSHRC" ]; then
    # link da versão antiga deste install.sh: se apontava pra cá, só troca; senão guarda
    if [ "$(readlink -f "$ZSHRC")" = "$DOTFILES_DIR/zshrc" ]; then rm "$ZSHRC"; else backup "$ZSHRC"; fi
  elif [ -e "$ZSHRC" ] && ! cmp -s "$ZSHRC" "$OMZ_TEMPLATE"; then
    backup "$ZSHRC"   # arquivo seu de verdade (o modelo do oh-my-zsh não conta)
  fi

  IMPORTADO="$(
    importar_ambiente "$HOME/.bashrc" /etc/skel/.bashrc
    if [ -n "$ULTIMO_BACKUP" ]; then importar_ambiente "$ULTIMO_BACKUP" "$OMZ_TEMPLATE"; fi
  )"
  IMPORTADO="$(printf '%s\n' "$IMPORTADO" | awk 'NF && !visto[$0]++')"   # sem linhas repetidas

  {
    cat <<EOF
# ~/.zshrc — criado por $DOTFILES_DIR/install.sh
# A configuração de verdade (tema, plugins, histórico, conda, ROS...) mora no repositório de dotfiles:
$LINHA_SOURCE

# ── Específico desta máquina (não vai para o repositório) ─────────────────────────────────────────
EOF
    if [ -n "$IMPORTADO" ]; then
      cat <<EOF

# Importado do ambiente que já existia aqui (~/.bashrc${ULTIMO_BACKUP:+ e $ULTIMO_BACKUP}),
# porque o zsh não lê o ~/.bashrc. Normalmente são configurações do laboratório/imagem: revise.
$IMPORTADO
EOF
    fi
  } > "$ZSHRC"
  echo "[install] ~/.zshrc criado (faz source de $DOTFILES_DIR/zshrc)"
  if [ -n "$IMPORTADO" ]; then
    echo "[install] ATENÇÃO: trouxe estas linhas do ambiente original para o ~/.zshrc (revise):"
    printf '%s\n' "$IMPORTADO" | sed 's/^/[install]   /'
  fi
fi

# ── 5. ~/.p10k.zsh: link (só o p10k configure escreve nele, e aí a mudança já cai no repositório) ─
P10K="$HOME/.p10k.zsh"
if [ "$(readlink -f "$P10K" 2>/dev/null || true)" != "$DOTFILES_DIR/p10k.zsh" ]; then
  if [ -e "$P10K" ] || [ -L "$P10K" ]; then
    if cmp -s "$P10K" "$DOTFILES_DIR/p10k.zsh"; then rm -f "$P10K"; else backup "$P10K"; fi
  fi
  ln -s "$DOTFILES_DIR/p10k.zsh" "$P10K"
  echo "[install] link: $P10K -> $DOTFILES_DIR/p10k.zsh"
fi

# ── 6. .vscode no workspace ROS (cópia, nunca sobrescreve) ─────────────────────────────────────
if [ "$TEM_ROS" = 1 ]; then
  if [ -d "$ROS_WS_DIR/.vscode" ] && [ ! -f "$ROS_WS_DIR/.vscode/ros.sh" ]; then
    # .vscode de outra pessoa (ex.: veio pronto do laboratório): acrescentar os meus arquivos ao lado
    # dos deles misturaria duas configurações. Os aliases funcionam mesmo assim (colcon direto).
    echo "[install] $ROS_WS_DIR/.vscode já existe e não é meu: não copiei nada (se quiser mesmo: inject_vscode)"
  elif [ -d "$ROS_WS_DIR" ]; then
    bash "$DOTFILES_DIR/inject-vscode.sh" "$ROS_WS_DIR"
  else
    echo "[install] $ROS_WS_DIR não existe; pulei o .vscode (depois: inject_vscode /caminho/do/ws)"
  fi
fi

# ── 7. Shell padrão (opcional) ──────────────────────────────────────────────────────────────────
if [ "${SET_DEFAULT_SHELL:-0}" = "1" ]; then
  precisa_root
  $SUDO chsh -s "$(command -v zsh)" "$(id -un)" || echo "[install] AVISO: chsh falhou; abra o zsh manualmente com: exec zsh"
fi

echo
echo "[install] pronto. Abra um terminal novo, ou rode: exec zsh"
